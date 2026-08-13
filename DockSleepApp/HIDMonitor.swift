import Foundation
import IOKit.hid

// MARK: - HID 감시

final class HIDMonitor {
    enum Event {
        case connected
        case disconnected
        case input(page: UInt32, usage: UInt32, valueByte: UInt8, bytes: [UInt8])
    }

    var onEvent: ((Event) -> Void)?

    private var manager: IOHIDManager?
    private var connectedDevices: Set<UnsafeMutableRawPointer> = []

    @discardableResult
    func start(vendorID: Int32, productID: Int32) -> IOReturn {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDVendorIDKey: vendorID,
            kIOHIDProductIDKey: productID,
        ]
        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)

        IOHIDManagerRegisterDeviceMatchingCallback(manager, hidDeviceMatched, Unmanaged.passUnretained(self).toOpaque())
        IOHIDManagerRegisterDeviceRemovalCallback(manager, hidDeviceRemoved, Unmanaged.passUnretained(self).toOpaque())
        IOHIDManagerRegisterInputValueCallback(manager, hidInputValue, Unmanaged.passUnretained(self).toOpaque())

        let openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)

        self.manager = manager
        return openResult
    }

    func stop() {
        guard let manager else { return }
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = nil
        connectedDevices.removeAll()
    }

    // MARK: - Events

    func deviceDidMatch(_ device: IOHIDDevice) {
        let token = Unmanaged.passUnretained(device).toOpaque()
        connectedDevices.insert(token)
        if connectedDevices.count == 1 {
            onEvent?(.connected)
        }
    }

    func deviceDidRemove(_ device: IOHIDDevice) {
        let token = Unmanaged.passUnretained(device).toOpaque()
        connectedDevices.remove(token)
        if connectedDevices.isEmpty {
            onEvent?(.disconnected)
        }
    }

    func receive(value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        let page = IOHIDElementGetUsagePage(element)
        let usage = IOHIDElementGetUsage(element)
        let bytes = Self.bytes(from: value)
        onEvent?(.input(page: page, usage: usage, valueByte: bytes.first ?? 0, bytes: bytes))
    }

    private static func bytes(from value: IOHIDValue) -> [UInt8] {
        let length = IOHIDValueGetLength(value)
        if length > 0 {
            let ptr = IOHIDValueGetBytePtr(value)
            return (0..<length).map { ptr.advanced(by: $0).pointee }
        }

        var raw = IOHIDValueGetIntegerValue(value)
        var result = [UInt8]()
        repeat {
            result.append(UInt8(truncatingIfNeeded: raw & 0xFF))
            raw >>= 8
        } while raw != 0
        return result
    }
}

// MARK: - HID C Callbacks

private func hidDeviceMatched(_ context: UnsafeMutableRawPointer?,
                              _ result: IOReturn,
                              _ sender: UnsafeMutableRawPointer?,
                              _ device: IOHIDDevice) {
    guard result == kIOReturnSuccess, let context else { return }
    Unmanaged<HIDMonitor>.fromOpaque(context).takeUnretainedValue().deviceDidMatch(device)
}

private func hidDeviceRemoved(_ context: UnsafeMutableRawPointer?,
                              _ result: IOReturn,
                              _ sender: UnsafeMutableRawPointer?,
                              _ device: IOHIDDevice) {
    guard result == kIOReturnSuccess, let context else { return }
    Unmanaged<HIDMonitor>.fromOpaque(context).takeUnretainedValue().deviceDidRemove(device)
}

private func hidInputValue(_ context: UnsafeMutableRawPointer?,
                           _ result: IOReturn,
                           _ sender: UnsafeMutableRawPointer?,
                           _ value: IOHIDValue) {
    guard result == kIOReturnSuccess, let context else { return }
    Unmanaged<HIDMonitor>.fromOpaque(context).takeUnretainedValue().receive(value: value)
}