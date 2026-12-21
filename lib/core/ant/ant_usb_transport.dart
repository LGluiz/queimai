import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Describes a detected USB ANT+ stick.
class AntUsbDeviceInfo {
  const AntUsbDeviceInfo({
    required this.vendorId,
    required this.productId,
    required this.name,
  });

  final int vendorId;
  final int productId;
  final String name;
}

/// Abstract USB bulk transport for ANT+ sticks on Desktop platforms.
abstract class AntUsbTransport {
  /// Returns true on desktop platforms where USB ANT+ sticks can be used.
  static bool get isDesktopPlatform =>
      !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

  /// Stream of raw byte chunks read from the ANT+ USB bulk IN endpoint.
  Stream<Uint8List> get incomingBytes;

  /// Lists connected ANT+ USB sticks (0x0FCF:0x1008 / 0x1009).
  Future<List<AntUsbDeviceInfo>> listDevices();

  /// Opens the first detected ANT+ USB stick and starts the bulk IN read loop.
  Future<AntUsbDeviceInfo> open();

  /// Writes an encoded ANT serial frame to the bulk OUT endpoint.
  Future<void> write(Uint8List frame);

  /// Closes the USB handle and stops reading.
  Future<void> close();
}

/// Native macOS IOKit USB transport backed by `AntUsbPlugin` over MethodChannel
/// and EventChannel (zero external libusb dependency, works inside App Sandbox).
class MethodChannelAntUsbTransport implements AntUsbTransport {
  static const MethodChannel _methodChannel = MethodChannel(
    'com.guilla.queimai/ant_usb',
  );
  static const EventChannel _eventChannel = EventChannel(
    'com.guilla.queimai/ant_usb/events',
  );

  Stream<Uint8List>? _cachedStream;

  @override
  Stream<Uint8List> get incomingBytes {
    _cachedStream ??= _eventChannel.receiveBroadcastStream().map((event) {
      if (event is Uint8List) return event;
      if (event is List) return Uint8List.fromList(event.cast<int>());
      return Uint8List(0);
    }).where((bytes) => bytes.isNotEmpty);
    return _cachedStream!;
  }

  @override
  Future<List<AntUsbDeviceInfo>> listDevices() async {
    final result = await _methodChannel.invokeListMethod<dynamic>(
      'listDevices',
    );
    if (result == null) return const [];
    return result.whereType<Map<dynamic, dynamic>>().map(_parseDevice).toList();
  }

  @override
  Future<AntUsbDeviceInfo> open() async {
    final result = await _methodChannel.invokeMapMethod<dynamic, dynamic>(
      'open',
    );
    if (result == null) {
      throw StateError('Nenhum dongle ANT+ USB encontrado.');
    }
    return _parseDevice(result);
  }

  @override
  Future<void> write(Uint8List frame) async {
    await _methodChannel.invokeMethod<void>('write', frame);
  }

  @override
  Future<void> close() async {
    await _methodChannel.invokeMethod<void>('close');
  }

  AntUsbDeviceInfo _parseDevice(Map<dynamic, dynamic> map) {
    return AntUsbDeviceInfo(
      vendorId: (map['vendorId'] as num?)?.toInt() ?? 0x0FCF,
      productId: (map['productId'] as num?)?.toInt() ?? 0x1008,
      name: (map['name'] as String?) ?? 'ANT+ USB Stick',
    );
  }
}
