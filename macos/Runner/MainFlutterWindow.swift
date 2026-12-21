import Cocoa
import FlutterMacOS
import IOKit
import IOKit.usb
import IOKit.usb.IOUSBLib

class MainFlutterWindow: NSWindow {
  private var antUsbPlugin: AntUsbPlugin?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let plugin = AntUsbPlugin(messenger: flutterViewController.engine.binaryMessenger)
    self.antUsbPlugin = plugin

    super.awakeFromNib()
  }
}

/// Native macOS IOKit USB bulk transport for Dynastream ANT+ USB sticks
/// (VID 0x0FCF, PID 0x1008 ANT USBStick2 / PID 0x1009 ANTUSB-m).
///
/// Zero external library dependencies; runs inside macOS App Sandbox with
/// `com.apple.security.device.usb`.
final class AntUsbPlugin: NSObject, FlutterStreamHandler {
  private static let vendorDynastream: Int = 0x0FCF
  private static let supportedProducts: Set<Int> = [0x1008, 0x1009]

  private static let kIOUSBDeviceUserClientTypeID = CFUUIDGetConstantUUIDWithBytes(
    nil,
    0x9d, 0xc7, 0xb7, 0x80, 0x9e, 0xc0, 0x11, 0xD4,
    0xa5, 0x4f, 0x00, 0x0a, 0x27, 0x05, 0x28, 0x61
  )
  private static let kIOCFPlugInInterfaceID = CFUUIDGetConstantUUIDWithBytes(
    nil,
    0xC2, 0x44, 0xE8, 0x58, 0x10, 0x9C, 0x11, 0xD4,
    0x91, 0xD4, 0x00, 0x50, 0xE4, 0xC6, 0x42, 0x6F
  )
  private static let kIOUSBDeviceInterfaceID = CFUUIDGetConstantUUIDWithBytes(
    nil,
    0x5c, 0x81, 0x87, 0xd0, 0x9e, 0xf3, 0x11, 0xD4,
    0x8b, 0x45, 0x00, 0x0a, 0x27, 0x05, 0x28, 0x61
  )
  private static let kIOUSBInterfaceUserClientTypeID = CFUUIDGetConstantUUIDWithBytes(
    nil,
    0x2d, 0x97, 0x86, 0xc6, 0x9e, 0xf3, 0x11, 0xD4,
    0xad, 0x51, 0x00, 0x0a, 0x27, 0x05, 0x28, 0x61
  )
  private static let kIOUSBInterfaceInterfaceID182 = CFUUIDGetConstantUUIDWithBytes(
    nil,
    0x49, 0x23, 0xac, 0x4c, 0x48, 0x96, 0x11, 0xD5,
    0x92, 0x08, 0x00, 0x0a, 0x27, 0x80, 0x1e, 0x86
  )

  private let methodChannel: FlutterMethodChannel
  private let eventChannel: FlutterEventChannel
  private let ioQueue = DispatchQueue(label: "com.guilla.queimai.ant_usb.io")
  private let readQueue = DispatchQueue(label: "com.guilla.queimai.ant_usb.read")

  private var eventSink: FlutterEventSink?
  private var deviceInterface: UnsafeMutablePointer<UnsafeMutablePointer<IOUSBDeviceInterface>?>?
  private var usbInterface: UnsafeMutablePointer<UnsafeMutablePointer<IOUSBInterfaceInterface182>?>?
  private var inPipeRef: UInt8 = 0
  private var outPipeRef: UInt8 = 0
  private var isReading = false

  init(messenger: FlutterBinaryMessenger) {
    self.methodChannel = FlutterMethodChannel(
      name: "com.guilla.queimai/ant_usb",
      binaryMessenger: messenger
    )
    self.eventChannel = FlutterEventChannel(
      name: "com.guilla.queimai/ant_usb/events",
      binaryMessenger: messenger
    )
    super.init()
    self.eventChannel.setStreamHandler(self)
    self.methodChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleMethodCall(call, result: result)
    }
  }

  deinit {
    closeDeviceSync()
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    self.eventSink = nil
    return nil
  }

  private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "listDevices":
      ioQueue.async {
        let devices = self.enumerateAntDevices()
        DispatchQueue.main.async { result(devices) }
      }
    case "open":
      ioQueue.async {
        do {
          let info = try self.openFirstAntDevice()
          DispatchQueue.main.async { result(info) }
        } catch {
          DispatchQueue.main.async {
            result(
              FlutterError(
                code: "ANT_USB_OPEN_FAILED",
                message: error.localizedDescription,
                details: nil
              )
            )
          }
        }
      }
    case "write":
      guard let typedData = call.arguments as? FlutterStandardTypedData else {
        result(FlutterError(code: "INVALID_ARGS", message: "Expected Uint8List", details: nil))
        return
      }
      let data = typedData.data
      ioQueue.async {
        do {
          try self.writeBytes(data)
          DispatchQueue.main.async { result(nil) }
        } catch {
          DispatchQueue.main.async {
            result(
              FlutterError(
                code: "ANT_USB_WRITE_FAILED",
                message: error.localizedDescription,
                details: nil
              )
            )
          }
        }
      }
    case "close":
      ioQueue.async {
        self.closeDeviceSync()
        DispatchQueue.main.async { result(nil) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func enumerateAntDevices() -> [[String: Any]] {
    var results: [[String: Any]] = []
    guard let matching = IOServiceMatching(kIOUSBDeviceClassName) else {
      return results
    }

    var iterator: io_iterator_t = 0
    let kr = IOServiceGetMatchingServices(mach_port_t(0), matching, &iterator)
    guard kr == KERN_SUCCESS else { return results }
    defer { IOObjectRelease(iterator) }

    var service = IOIteratorNext(iterator)
    while service != 0 {
      defer {
        IOObjectRelease(service)
        service = IOIteratorNext(iterator)
      }

      guard let vid = intProperty(service, key: "idVendor"),
            let pid = intProperty(service, key: "idProduct"),
            vid == Self.vendorDynastream,
            Self.supportedProducts.contains(pid) else {
        continue
      }

      let name = stringProperty(service, key: "USB Product Name") ?? "ANT+ USB Stick"
      results.append([
        "vendorId": vid,
        "productId": pid,
        "name": name,
      ])
    }
    return results
  }

  private func openFirstAntDevice() throws -> [String: Any] {
    closeDeviceSync()

    guard let matching = IOServiceMatching(kIOUSBDeviceClassName) else {
      throw makeError("Não foi possível consultar dispositivos USB.")
    }

    var iterator: io_iterator_t = 0
    let kr = IOServiceGetMatchingServices(mach_port_t(0), matching, &iterator)
    guard kr == KERN_SUCCESS else {
      throw makeError("Erro IOKit ao listar USB (código \(kr)).")
    }
    defer { IOObjectRelease(iterator) }

    var service = IOIteratorNext(iterator)
    while service != 0 {
      let current = service
      service = IOIteratorNext(iterator)

      guard let vid = intProperty(current, key: "idVendor"),
            let pid = intProperty(current, key: "idProduct"),
            vid == Self.vendorDynastream,
            Self.supportedProducts.contains(pid) else {
        IOObjectRelease(current)
        continue
      }

      let name = stringProperty(current, key: "USB Product Name") ?? "ANT+ USB Stick"
      defer { IOObjectRelease(current) }

      try attachToDeviceService(current)
      startReadLoop()
      return [
        "vendorId": vid,
        "productId": pid,
        "name": name,
      ]
    }

    throw makeError("Nenhum dongle ANT+ USB encontrado (0x0FCF:0x1008 / 0x1009).")
  }

  private func attachToDeviceService(_ service: io_service_t) throws {
    var plugInPtr: UnsafeMutablePointer<UnsafeMutablePointer<IOCFPlugInInterface>?>?
    var score: Int32 = 0

    let plugKr = IOCreatePlugInInterfaceForService(
      service,
      Self.kIOUSBDeviceUserClientTypeID,
      Self.kIOCFPlugInInterfaceID,
      &plugInPtr,
      &score
    )
    guard plugKr == KERN_SUCCESS, let plugIn = plugInPtr, let plugVtable = plugIn.pointee else {
      throw makeError("Falha ao criar interface USB (código \(plugKr)).")
    }
    defer { _ = plugVtable.pointee.Release(plugIn) }

    var rawDevice: UnsafeMutableRawPointer?
    let qiResult = withUnsafeMutablePointer(to: &rawDevice) { ptr in
      plugVtable.pointee.QueryInterface(
        plugIn,
        CFUUIDGetUUIDBytes(Self.kIOUSBDeviceInterfaceID),
        ptr
      )
    }
    guard qiResult == S_OK, let rawDev = rawDevice else {
      throw makeError("Falha ao obter IOUSBDeviceInterface.")
    }

    let devPtr = rawDev.assumingMemoryBound(
      to: UnsafeMutablePointer<IOUSBDeviceInterface>?.self
    )
    guard let devVtable = devPtr.pointee else {
      throw makeError("IOUSBDeviceInterface inválido.")
    }

    let openKr = devVtable.pointee.USBDeviceOpen(devPtr)
    guard openKr == kIOReturnSuccess else {
      _ = devVtable.pointee.Release(devPtr)
      throw makeError(
        "Não foi possível abrir o dongle ANT+ (código \(openKr)). Feche outros apps usando o ANT+ (Zwift, Garmin Express etc.)."
      )
    }

    self.deviceInterface = devPtr

    var configDesc: IOUSBConfigurationDescriptorPtr?
    if devVtable.pointee.GetConfigurationDescriptorPtr(devPtr, 0, &configDesc) == kIOReturnSuccess,
       let desc = configDesc {
      _ = devVtable.pointee.SetConfiguration(devPtr, desc.pointee.bConfigurationValue)
    }

    var req = IOUSBFindInterfaceRequest(
      bInterfaceClass: UInt16(kIOUSBFindInterfaceDontCare),
      bInterfaceSubClass: UInt16(kIOUSBFindInterfaceDontCare),
      bInterfaceProtocol: UInt16(kIOUSBFindInterfaceDontCare),
      bAlternateSetting: UInt16(kIOUSBFindInterfaceDontCare)
    )
    var intfIterator: io_iterator_t = 0
    let iterKr = devVtable.pointee.CreateInterfaceIterator(devPtr, &req, &intfIterator)
    guard iterKr == kIOReturnSuccess else {
      closeDeviceSync()
      throw makeError("Falha ao iterar interfaces USB do dongle ANT+.")
    }
    defer { IOObjectRelease(intfIterator) }

    let usbIntfService = IOIteratorNext(intfIterator)
    guard usbIntfService != 0 else {
      closeDeviceSync()
      throw makeError("Interface USB do dongle ANT+ não encontrada.")
    }
    defer { IOObjectRelease(usbIntfService) }

    var intfPlugInPtr: UnsafeMutablePointer<UnsafeMutablePointer<IOCFPlugInInterface>?>?
    var intfScore: Int32 = 0
    let intfPlugKr = IOCreatePlugInInterfaceForService(
      usbIntfService,
      Self.kIOUSBInterfaceUserClientTypeID,
      Self.kIOCFPlugInInterfaceID,
      &intfPlugInPtr,
      &intfScore
    )
    guard intfPlugKr == KERN_SUCCESS,
          let intfPlugIn = intfPlugInPtr,
          let intfPlugVtable = intfPlugIn.pointee else {
      closeDeviceSync()
      throw makeError("Falha ao criar plugin de interface USB.")
    }
    defer { _ = intfPlugVtable.pointee.Release(intfPlugIn) }

    var rawIntf: UnsafeMutableRawPointer?
    let intfQi = withUnsafeMutablePointer(to: &rawIntf) { ptr in
      intfPlugVtable.pointee.QueryInterface(
        intfPlugIn,
        CFUUIDGetUUIDBytes(Self.kIOUSBInterfaceInterfaceID182),
        ptr
      )
    }
    guard intfQi == S_OK, let rawI = rawIntf else {
      closeDeviceSync()
      throw makeError("Falha ao obter IOUSBInterfaceInterface182.")
    }

    let intfPtr = rawI.assumingMemoryBound(
      to: UnsafeMutablePointer<IOUSBInterfaceInterface182>?.self
    )
    guard let intfVtable = intfPtr.pointee else {
      closeDeviceSync()
      throw makeError("IOUSBInterfaceInterface182 inválido.")
    }

    let intfOpenKr = intfVtable.pointee.USBInterfaceOpen(intfPtr)
    guard intfOpenKr == kIOReturnSuccess else {
      _ = intfVtable.pointee.Release(intfPtr)
      closeDeviceSync()
      throw makeError("Não foi possível reivindicar a interface do dongle ANT+ (código \(intfOpenKr)).")
    }

    self.usbInterface = intfPtr

    // Discover Bulk IN and Bulk OUT pipe references dynamically.
    var numEndpoints: UInt8 = 0
    _ = intfVtable.pointee.GetNumEndpoints(intfPtr, &numEndpoints)

    var foundIn: UInt8 = 0
    var foundOut: UInt8 = 0
    if numEndpoints > 0 {
      for pipeRef in 1...numEndpoints {
        var direction: UInt8 = 0
        var number: UInt8 = 0
        var transferType: UInt8 = 0
        var maxPacketSize: UInt16 = 0
        var interval: UInt8 = 0
        let propKr = intfVtable.pointee.GetPipeProperties(
          intfPtr,
          pipeRef,
          &direction,
          &number,
          &transferType,
          &maxPacketSize,
          &interval
        )
        if propKr == kIOReturnSuccess && transferType == UInt8(kUSBBulk) {
          if direction == UInt8(kUSBIn) && foundIn == 0 {
            foundIn = pipeRef
          } else if direction == UInt8(kUSBOut) && foundOut == 0 {
            foundOut = pipeRef
          }
        }
      }
    }

    guard foundIn != 0 && foundOut != 0 else {
      closeDeviceSync()
      throw makeError("Endpoints Bulk IN/OUT do dongle ANT+ não encontrados.")
    }

    self.inPipeRef = foundIn
    self.outPipeRef = foundOut
  }

  private func startReadLoop() {
    isReading = true
    readQueue.async { [weak self] in
      var buffer = [UInt8](repeating: 0, count: 64)
      while let self = self, self.isReading {
        guard let intfPtr = self.usbInterface,
              let intfVtable = intfPtr.pointee else {
          break
        }
        var size = UInt32(buffer.count)
        let kr = intfVtable.pointee.ReadPipeTO(
          intfPtr,
          self.inPipeRef,
          &buffer,
          &size,
          200,
          250
        )
        if kr == kIOReturnSuccess && size > 0 {
          let payload = Data(buffer[0..<Int(size)])
          DispatchQueue.main.async {
            self.eventSink?(FlutterStandardTypedData(bytes: payload))
          }
        } else if kr == Int32(bitPattern: 0xe0004051) || kr == kIOReturnAborted {
          continue
        } else {
          usleep(25_000)
        }
      }
    }
  }

  private func writeBytes(_ data: Data) throws {
    guard let intfPtr = self.usbInterface,
          let intfVtable = intfPtr.pointee else {
      throw makeError("Dongle ANT+ não está aberto.")
    }
    var bytes = [UInt8](data)
    let kr = intfVtable.pointee.WritePipe(
      intfPtr,
      self.outPipeRef,
      &bytes,
      UInt32(bytes.count)
    )
    guard kr == kIOReturnSuccess else {
      throw makeError("Erro ao enviar frame ANT+ (código \(kr)).")
    }
  }

  private func closeDeviceSync() {
    isReading = false
    if let intfPtr = self.usbInterface, let intfVtable = intfPtr.pointee {
      _ = intfVtable.pointee.USBInterfaceClose(intfPtr)
      _ = intfVtable.pointee.Release(intfPtr)
    }
    self.usbInterface = nil
    self.inPipeRef = 0
    self.outPipeRef = 0

    if let devPtr = self.deviceInterface, let devVtable = devPtr.pointee {
      _ = devVtable.pointee.USBDeviceClose(devPtr)
      _ = devVtable.pointee.Release(devPtr)
    }
    self.deviceInterface = nil
  }

  private func intProperty(_ service: io_registry_entry_t, key: String) -> Int? {
    guard let prop = IORegistryEntryCreateCFProperty(
      service,
      key as CFString,
      kCFAllocatorDefault,
      0
    )?.takeRetainedValue() else {
      return nil
    }
    return (prop as? NSNumber)?.intValue
  }

  private func stringProperty(_ service: io_registry_entry_t, key: String) -> String? {
    guard let prop = IORegistryEntryCreateCFProperty(
      service,
      key as CFString,
      kCFAllocatorDefault,
      0
    )?.takeRetainedValue() else {
      return nil
    }
    return prop as? String
  }

  private func makeError(_ message: String) -> NSError {
    NSError(
      domain: "com.guilla.queimai.ant_usb",
      code: -1,
      userInfo: [NSLocalizedDescriptionKey: message]
    )
  }
}
