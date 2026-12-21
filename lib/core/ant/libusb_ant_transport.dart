import 'dart:async';
import 'dart:ffi' as ffi;
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:queimai/core/ant/ant_protocol.dart';
import 'package:queimai/core/ant/ant_usb_transport.dart';

typedef _LibusbInitNative = ffi.Int32 Function(ffi.Pointer<ffi.Pointer<ffi.Void>>);
typedef _LibusbInitDart = int Function(ffi.Pointer<ffi.Pointer<ffi.Void>>);

typedef _LibusbExitNative = ffi.Void Function(ffi.Pointer<ffi.Void>);
typedef _LibusbExitDart = void Function(ffi.Pointer<ffi.Void>);

typedef _LibusbOpenVidPidNative = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Void>,
  ffi.Uint16,
  ffi.Uint16,
);
typedef _LibusbOpenVidPidDart = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Void>,
  int,
  int,
);

typedef _LibusbCloseNative = ffi.Void Function(ffi.Pointer<ffi.Void>);
typedef _LibusbCloseDart = void Function(ffi.Pointer<ffi.Void>);

typedef _LibusbClaimInterfaceNative = ffi.Int32 Function(
  ffi.Pointer<ffi.Void>,
  ffi.Int32,
);
typedef _LibusbClaimInterfaceDart = int Function(ffi.Pointer<ffi.Void>, int);

typedef _LibusbReleaseInterfaceNative = ffi.Int32 Function(
  ffi.Pointer<ffi.Void>,
  ffi.Int32,
);
typedef _LibusbReleaseInterfaceDart = int Function(ffi.Pointer<ffi.Void>, int);

typedef _LibusbSetAutoDetachNative = ffi.Int32 Function(
  ffi.Pointer<ffi.Void>,
  ffi.Int32,
);
typedef _LibusbSetAutoDetachDart = int Function(ffi.Pointer<ffi.Void>, int);

typedef _LibusbBulkTransferNative = ffi.Int32 Function(
  ffi.Pointer<ffi.Void>,
  ffi.Uint8,
  ffi.Pointer<ffi.Uint8>,
  ffi.Int32,
  ffi.Pointer<ffi.Int32>,
  ffi.Uint32,
);
typedef _LibusbBulkTransferDart = int Function(
  ffi.Pointer<ffi.Void>,
  int,
  ffi.Pointer<ffi.Uint8>,
  int,
  ffi.Pointer<ffi.Int32>,
  int,
);

/// Cross-platform Desktop `libusb-1.0` FFI transport for Linux & Windows.
///
/// Opens standard Dynastream ANT+ USB sticks (`0x0FCF:0x1008` / `0x1009`)
/// on endpoints `0x81` (IN) / `0x01` (OUT).
class LibusbAntTransport implements AntUsbTransport {
  static const int _epIn = 0x81;
  static const int _epOut = 0x01;

  final StreamController<Uint8List> _incomingController =
      StreamController<Uint8List>.broadcast();

  ffi.DynamicLibrary? _lib;
  ffi.Pointer<ffi.Void> _ctx = ffi.nullptr;
  ffi.Pointer<ffi.Void> _handle = ffi.nullptr;
  Timer? _pollTimer;

  late _LibusbInitDart _init;
  late _LibusbExitDart _exit;
  late _LibusbOpenVidPidDart _openVidPid;
  late _LibusbCloseDart _close;
  late _LibusbClaimInterfaceDart _claimInterface;
  late _LibusbReleaseInterfaceDart _releaseInterface;
  late _LibusbSetAutoDetachDart _setAutoDetach;
  late _LibusbBulkTransferDart _bulkTransfer;

  @override
  Stream<Uint8List> get incomingBytes => _incomingController.stream;

  void _ensureLoaded() {
    if (_lib != null) return;
    final candidates = Platform.isWindows
        ? const ['libusb-1.0.dll']
        : const ['libusb-1.0.so.0', 'libusb-1.0.so', '/usr/lib/libusb-1.0.so'];

    Object? lastErr;
    for (final name in candidates) {
      try {
        _lib = ffi.DynamicLibrary.open(name);
        break;
      } catch (e) {
        lastErr = e;
      }
    }

    final lib = _lib;
    if (lib == null) {
      throw StateError(
        Platform.isWindows
            ? 'libusb-1.0.dll não encontrada. Coloque libusb-1.0.dll na pasta do app e use driver WinUSB (Zadig) no dongle ANT+. ($lastErr)'
            : 'libusb-1.0 não encontrada no sistema. Instale o pacote libusb-1.0 (ex.: sudo apt install libusb-1.0-0). ($lastErr)',
      );
    }

    _init = lib.lookupFunction<_LibusbInitNative, _LibusbInitDart>('libusb_init');
    _exit = lib.lookupFunction<_LibusbExitNative, _LibusbExitDart>('libusb_exit');
    _openVidPid = lib.lookupFunction<_LibusbOpenVidPidNative, _LibusbOpenVidPidDart>(
      'libusb_open_device_with_vid_pid',
    );
    _close = lib.lookupFunction<_LibusbCloseNative, _LibusbCloseDart>('libusb_close');
    _claimInterface = lib.lookupFunction<_LibusbClaimInterfaceNative, _LibusbClaimInterfaceDart>(
      'libusb_claim_interface',
    );
    _releaseInterface = lib.lookupFunction<_LibusbReleaseInterfaceNative, _LibusbReleaseInterfaceDart>(
      'libusb_release_interface',
    );
    _setAutoDetach = lib.lookupFunction<_LibusbSetAutoDetachNative, _LibusbSetAutoDetachDart>(
      'libusb_set_auto_detach_kernel_driver',
    );
    _bulkTransfer = lib.lookupFunction<_LibusbBulkTransferNative, _LibusbBulkTransferDart>(
      'libusb_bulk_transfer',
    );
  }

  @override
  Future<List<AntUsbDeviceInfo>> listDevices() async {
    try {
      _ensureLoaded();
    } catch (_) {
      return const [];
    }

    final ctxPtr = calloc<ffi.Pointer<ffi.Void>>();
    try {
      if (_init(ctxPtr) != 0) return const [];
      final ctx = ctxPtr.value;
      try {
        final found = <AntUsbDeviceInfo>[];
        for (final pid in AntUsbIds.supportedProductIds) {
          final handle = _openVidPid(ctx, AntUsbIds.vendorDynastream, pid);
          if (handle != ffi.nullptr) {
            _close(handle);
            found.add(
              AntUsbDeviceInfo(
                vendorId: AntUsbIds.vendorDynastream,
                productId: pid,
                name: pid == AntUsbIds.productAntUsb2
                    ? 'ANT USBStick2'
                    : 'ANTUSB-m',
              ),
            );
          }
        }
        return found;
      } finally {
        _exit(ctx);
      }
    } finally {
      calloc.free(ctxPtr);
    }
  }

  @override
  Future<AntUsbDeviceInfo> open() async {
    await close();
    _ensureLoaded();

    final ctxPtr = calloc<ffi.Pointer<ffi.Void>>();
    try {
      final rc = _init(ctxPtr);
      if (rc != 0) {
        throw StateError('Falha ao inicializar libusb (código $rc).');
      }
      _ctx = ctxPtr.value;
    } finally {
      calloc.free(ctxPtr);
    }

    int? matchedPid;
    for (final pid in AntUsbIds.supportedProductIds) {
      final handle = _openVidPid(_ctx, AntUsbIds.vendorDynastream, pid);
      if (handle != ffi.nullptr) {
        _handle = handle;
        matchedPid = pid;
        break;
      }
    }

    if (_handle == ffi.nullptr || matchedPid == null) {
      await close();
      throw StateError(
        'Nenhum dongle ANT+ USB encontrado (0x0FCF:0x1008 / 0x1009).',
      );
    }

    _setAutoDetach(_handle, 1);
    final claimRc = _claimInterface(_handle, 0);
    if (claimRc != 0) {
      await close();
      throw StateError(
        'Não foi possível reivindicar a interface USB do dongle ANT+ (código $claimRc).',
      );
    }

    // Non-blocking short-timeout bulk IN polling loop (30 ms cadence).
    _pollTimer = Timer.periodic(const Duration(milliseconds: 30), (_) {
      _pollOnce();
    });

    return AntUsbDeviceInfo(
      vendorId: AntUsbIds.vendorDynastream,
      productId: matchedPid,
      name: matchedPid == AntUsbIds.productAntUsb2 ? 'ANT USBStick2' : 'ANTUSB-m',
    );
  }

  void _pollOnce() {
    if (_handle == ffi.nullptr) return;
    final buf = calloc<ffi.Uint8>(64);
    final transferred = calloc<ffi.Int32>();
    try {
      final rc = _bulkTransfer(_handle, _epIn, buf, 64, transferred, 10);
      if (rc == 0 && transferred.value > 0) {
        final copy = Uint8List.fromList(buf.asTypedList(transferred.value));
        _incomingController.add(copy);
      }
    } finally {
      calloc.free(buf);
      calloc.free(transferred);
    }
  }

  @override
  Future<void> write(Uint8List frame) async {
    if (_handle == ffi.nullptr) {
      throw StateError('Dongle ANT+ não está aberto.');
    }
    final buf = calloc<ffi.Uint8>(frame.length);
    final transferred = calloc<ffi.Int32>();
    try {
      buf.asTypedList(frame.length).setAll(0, frame);
      final rc = _bulkTransfer(
        _handle,
        _epOut,
        buf,
        frame.length,
        transferred,
        250,
      );
      if (rc != 0) {
        throw StateError('Erro ao enviar frame ANT+ via libusb (código $rc).');
      }
    } finally {
      calloc.free(buf);
      calloc.free(transferred);
    }
  }

  @override
  Future<void> close() async {
    _pollTimer?.cancel();
    _pollTimer = null;

    if (_handle != ffi.nullptr) {
      try {
        _releaseInterface(_handle, 0);
      } catch (_) {}
      try {
        _close(_handle);
      } catch (_) {}
      _handle = ffi.nullptr;
    }

    if (_ctx != ffi.nullptr) {
      try {
        _exit(_ctx);
      } catch (_) {}
      _ctx = ffi.nullptr;
    }
  }
}

/// Factory returning the right Desktop ANT+ USB transport for the current OS.
AntUsbTransport? createDesktopAntTransport() {
  if (!AntUsbTransport.isDesktopPlatform) return null;
  if (Platform.isMacOS) return MethodChannelAntUsbTransport();
  if (Platform.isLinux || Platform.isWindows) return LibusbAntTransport();
  return null;
}
