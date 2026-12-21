import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/ant/ant_protocol.dart';
import 'package:queimai/core/ant/ant_usb_transport.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAntTransport implements AntUsbTransport {
  _FakeAntTransport({this.failOnOpen = false});

  final bool failOnOpen;
  final StreamController<Uint8List> _controller =
      StreamController<Uint8List>.broadcast();
  final List<Uint8List> writtenFrames = [];
  bool isOpen = false;

  @override
  Stream<Uint8List> get incomingBytes => _controller.stream;

  void emitBytes(Uint8List bytes) => _controller.add(bytes);

  @override
  Future<List<AntUsbDeviceInfo>> listDevices() async {
    if (failOnOpen) return const [];
    return const [
      AntUsbDeviceInfo(
        vendorId: AntUsbIds.vendorDynastream,
        productId: AntUsbIds.productAntUsb2,
        name: 'ANT USBStick2',
      ),
    ];
  }

  @override
  Future<AntUsbDeviceInfo> open() async {
    if (failOnOpen) {
      throw StateError('Dongle desconectado');
    }
    isOpen = true;
    return const AntUsbDeviceInfo(
      vendorId: AntUsbIds.vendorDynastream,
      productId: AntUsbIds.productAntUsb2,
      name: 'ANT USBStick2',
    );
  }

  @override
  Future<void> write(Uint8List frame) async {
    writtenFrames.add(frame);
  }

  @override
  Future<void> close() async {
    isOpen = false;
  }

  Future<void> dispose() async {
    await _controller.close();
  }
}

void main() {
  group('AntProtocol framing & parsers', () {
    test('encodes and deframes chunked ANT frames with junk prefix', () {
      final f1 = AntProtocol.systemReset();
      final f2 = AntProtocol.setAntPlusNetworkKey();

      final combined = Uint8List.fromList([0x00, 0xFF, ...f1, ...f2]);
      final parser = AntFrameParser();

      final out1 = parser.feed(combined.sublist(0, 4));
      final out2 = parser.feed(combined.sublist(4));
      final frames = [...out1, ...out2];

      expect(frames, hasLength(2));
      expect(frames[0].msgId, AntProtocol.msgSystemReset);
      expect(frames[1].msgId, AntProtocol.msgSetNetworkKey);
      expect(frames[1].data.sublist(1), AntProtocol.antPlusNetworkKey);
    });

    test('parses FE-C Page 0x10 (speed + HR) and Page 0x19 (power + cadence)',
        () {
      // Page 0x10: speed = 9000 (9.0 m/s = 32.4 km/h -> LE 0x28, 0x23), HR = 148
      final p10 = AntProtocol.parseFecPayload([
        0x10,
        0x19,
        0x00,
        0x10,
        0x28,
        0x23,
        148,
        0x34,
      ]);
      expect(p10, isNotNull);
      expect(p10!.speedKmh, closeTo(32.4, 0.01));
      expect(p10.heartRateBpm, 148);
      expect(p10.distanceMetersRollover, 0x10);

      // Page 0x19: cadence = 91 rpm, 12-bit power = 265 W (0x109 -> low 0x09, high nibble 0x01)
      final p19 = AntProtocol.parseFecPayload([
        0x19,
        0x01,
        91,
        0x00,
        0x00,
        0x09,
        0x21, // status high nibble 0x2, power upper nibble 0x1 -> 0x109 = 265 W
        0x30,
      ]);
      expect(p19, isNotNull);
      expect(p19!.cadenceRpm, closeTo(91.0, 0.01));
      expect(p19.powerW, 265);
    });

    test('parses ANT+ HRM (0x78) and Bicycle Power Page 0x10', () {
      final hr = AntProtocol.parseHrmPayload([0, 0, 0, 0, 0, 0, 12, 155]);
      expect(hr, isNotNull);
      expect(hr!.bpm, 155);

      // Power = 312 W = 0x0138 (LE: 0x38, 0x01), cadence = 86 rpm
      final bp = AntProtocol.parseBikePowerPayload([
        0x10,
        0x01,
        0xFF,
        86,
        0x00,
        0x00,
        0x38,
        0x01,
      ]);
      expect(bp, isNotNull);
      expect(bp!.powerW, 312);
      expect(bp.cadenceRpm, closeTo(86.0, 0.01));
    });

    test('encodes FE-C ERG Target Power (Page 0x31) in 0.25 W units', () {
      // 180 W * 4 = 720 = 0x02D0 (LE: 0xD0, 0x02)
      final frame = AntProtocol.buildFecTargetPower(targetWatts: 180);
      final parsed = AntFrameParser().feed(frame);

      expect(parsed, hasLength(1));
      expect(parsed.first.msgId, AntProtocol.msgAcknowledgedData);
      expect(parsed.first.data[0], AntProtocol.channelFec);
      expect(parsed.first.data[1], 0x31);
      expect(parsed.first.data[7], 0xD0);
      expect(parsed.first.data[8], 0x02);
    });
  });

  group('BleManager + AntSession integration', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('connects ANT+ stick, receives FE-C & HRM packets, and sends ERG',
        () async {
      final transport = _FakeAntTransport();
      final manager = BleManager(antTransport: transport);
      addTearDown(() async {
        manager.dispose();
        await transport.dispose();
      });

      expect(manager.isAntDesktopSupported, isTrue);

      final connected = await manager.connectAntUsb();
      expect(connected, isTrue);
      expect(manager.isAntActive, isTrue);
      expect(manager.antStickName, 'ANT USBStick2');
      expect(manager.supportsErgControl, isTrue);

      // Emit FE-C Page 0x19 with extended device ID #4321 (0x10E1 -> LE 0xE1, 0x10)
      final fecBroadcast = AntProtocol.encodeFrame(
        AntProtocol.msgBroadcastData,
        [
          AntProtocol.channelFec,
          0x19,
          0x01,
          89, // cadence 89 rpm
          0x00,
          0x00,
          0xC8, // power 200 W (0x00C8)
          0x00,
          0x30,
          0x80, // extended flag bit 7
          0xE1,
          0x10, // device number 4321
          AntProtocol.deviceTypeFec,
          0x05,
        ],
      );
      transport.emitBytes(fecBroadcast);

      // Emit HRM broadcast (144 bpm) with extended device ID #777 (0x0309)
      final hrmBroadcast = AntProtocol.encodeFrame(
        AntProtocol.msgBroadcastData,
        [
          AntProtocol.channelHrm,
          0x00,
          0x00,
          0x00,
          0x00,
          0x00,
          0x00,
          0x05,
          144,
          0x80,
          0x09,
          0x03,
          AntProtocol.deviceTypeHrm,
          0x01,
        ],
      );
      transport.emitBytes(hrmBroadcast);

      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(manager.latestBikeData?.instantaneousPowerW, 200);
      expect(manager.latestBikeData?.instantaneousCadenceRpm, closeTo(89, 0.1));
      expect(manager.antTrainerDeviceId, 4321);
      expect(manager.latestHeartRateData?.bpm, 144);
      expect(manager.antHrDeviceId, 777);

      // Enable ERG -> should transmit FE-C Page 0x31 Target Power
      final countBeforeErg = transport.writtenFrames.length;
      await manager.setErgEnabled(true);
      expect(transport.writtenFrames.length, greaterThan(countBeforeErg));
      final ergFrame = AntFrameParser().feed(transport.writtenFrames.last).first;
      expect(ergFrame.msgId, AntProtocol.msgAcknowledgedData);
      expect(ergFrame.data[1], 0x31);

      await manager.disconnectAntUsb();
      expect(manager.isAntActive, isFalse);
    });

    test('remembers ANT+ preference and silently auto-reconnects on startup',
        () async {
      final firstTransport = _FakeAntTransport();
      final firstManager = BleManager(antTransport: firstTransport);
      addTearDown(() async {
        firstManager.dispose();
        await firstTransport.dispose();
      });

      expect(await firstManager.connectAntUsb(), isTrue);

      // Simulate app restart with dongle plugged in -> auto-reconnects!
      final secondTransport = _FakeAntTransport();
      final secondManager = BleManager(antTransport: secondTransport);
      addTearDown(() async {
        secondManager.dispose();
        await secondTransport.dispose();
      });

      await secondManager.initialize(autoReconnectLast: true);
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while ((secondManager.isAntBusy || !secondManager.isAntActive) &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      expect(secondManager.isAntActive, isTrue);
      expect(secondManager.lastError, isNull);

      // Simulate app restart with dongle unplugged -> fails silently!
      final missingTransport = _FakeAntTransport(failOnOpen: true);
      final thirdManager = BleManager(antTransport: missingTransport);
      addTearDown(() async {
        thirdManager.dispose();
        await missingTransport.dispose();
      });

      await thirdManager.initialize(autoReconnectLast: true);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(thirdManager.isAntActive, isFalse);
      expect(thirdManager.lastError, isNull);
    });
  });
}
