import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/ble/ftms_control.dart';

void main() {
  group('FtmsControl (0x2AD9)', () {
    test('encodes Request Control, Start/Resume, and Reset opcodes', () {
      expect(FtmsControl.requestControl(), [0x00]);
      expect(FtmsControl.reset(), [0x01]);
      expect(FtmsControl.startOrResume(), [0x07]);
    });

    test('encodes Set Target Power (0x05) as sint16 little-endian', () {
      // 180 W = 0x00B4 -> [0x05, 0xB4, 0x00]
      expect(FtmsControl.setTargetPower(180), [0x05, 0xB4, 0x00]);
      // 300 W = 0x012C -> [0x05, 0x2C, 0x01]
      expect(FtmsControl.setTargetPower(300), [0x05, 0x2C, 0x01]);
      // Clamps below minimum (40 W)
      expect(FtmsControl.setTargetPower(10), [0x05, 40, 0x00]);
    });

    test('parses FTMS Control Point response indications (0x80)', () {
      final ok = FtmsControl.parseResponse([0x80, 0x05, 0x01]);
      expect(ok, isNotNull);
      expect(ok!.requestOpCode, FtmsControl.opSetTargetPower);
      expect(ok.isSuccess, isTrue);
      expect(ok.result, FtmsControlResult.success);

      final denied = FtmsControl.parseResponse([0x80, 0x05, 0x05]);
      expect(denied, isNotNull);
      expect(denied!.isSuccess, isFalse);
      expect(denied.result, FtmsControlResult.controlNotPermitted);

      expect(FtmsControl.parseResponse([0x80, 0x05]), isNull);
      expect(FtmsControl.parseResponse([0x01, 0x05, 0x01]), isNull);
    });
  });

  group('BleManager optional ERG mode with simulator', () {
    test('is disabled by default and locks simulated power when enabled',
        () async {
      final ble = BleManager();
      addTearDown(ble.dispose);

      expect(ble.ergEnabled, isFalse);
      expect(ble.ergTargetPowerW, 150);

      ble.startSimulator(basePowerW: 175);
      expect(ble.supportsErgControl, isTrue);

      await ble.setErgEnabled(true);
      expect(ble.ergEnabled, isTrue);

      await ble.setErgTargetPower(220);
      expect(ble.ergTargetPowerW, 220);

      await ble.adjustErgTargetPower(10);
      expect(ble.ergTargetPowerW, 230);

      await ble.setErgEnabled(false);
      expect(ble.ergEnabled, isFalse);
      ble.stopSimulator();
    });
  });
}
