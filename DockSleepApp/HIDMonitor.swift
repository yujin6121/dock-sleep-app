import Foundation
import IOKit.hid

// MARK: - HID 감시
//
// 모든 IOHIDManager 콜백은 `CFRunLoopGetMain()`에 스케줄되어 메인 스레드에서 실행된다.
// 따라서 `onEvent`에서 UI 갱신(`dockConnected`, 메뉴 등)을 직접 해도 안전하다.
// 백그라운드 RunLoop로 변경할 경우 `Unmanaged.passUnretained(self)`가 dangling이 되고
// UI 갱신 시 메인 디스패치가 필요하므로 이 가정을 유지해야 한다.

final class HIDMonitor {
    enum Event {
        case connected
        case disconnected
        case input(page: UInt32, usage: UInt32, valueByte: UInt8, bytes: [UInt8])
    }

    var onEvent: ((Event) -> Void)?

    private var manager: IOHIDManager?
    private var connectedDevices: Set<UnsafeMutableRawPointer> = []

    deinit {
        stop()
    }

    static func checkInputMonitoringAccess() -> IOHIDAccessType {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
    }

    @discardableResult
    func start(vendorID: Int32, productID: Int32) -> IOReturn {
        // 중복 start 시 기존 매니저 정리 — IOKit 핸들/RunLoop source 누수 방지
        if manager != nil {
            stop()
        }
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
        guard openResult == kIOReturnSuccess else {
            IOHIDManagerRegisterDeviceMatchingCallback(manager, nil, nil)
            IOHIDManagerRegisterDeviceRemovalCallback(manager, nil, nil)
            IOHIDManagerRegisterInputValueCallback(manager, nil, nil)
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            return openResult
        }

        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)

        self.manager = manager
        return openResult
    }

    func stop() {
        guard let manager else { return }
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        // dangling context 방지 — 매니저가 살아있는 동안 콜백이 재진입하지 않도록 명시적 해제
        IOHIDManagerRegisterDeviceMatchingCallback(manager, nil, nil)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, nil, nil)
        IOHIDManagerRegisterInputValueCallback(manager, nil, nil)
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = nil
        connectedDevices.removeAll()
    }

    // MARK: - Events

    func deviceDidMatch(_ device: IOHIDDevice) {
        let token = Unmanaged.passUnretained(device).toOpaque()
        let wasEmpty = connectedDevices.isEmpty
        if connectedDevices.insert(token).inserted && wasEmpty {
            onEvent?(.connected)
        }
    }

    func deviceDidRemove(_ device: IOHIDDevice) {
        let token = Unmanaged.passUnretained(device).toOpaque()
        if connectedDevices.remove(token) != nil && connectedDevices.isEmpty {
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

        let raw = IOHIDValueGetIntegerValue(value)
        // raw == 0 이면 빈 바이트로 반환 — 이전 repeat-while 구현은 [0x00]을 반환해
        // AppDelegate의 `!bytes.isEmpty && valueByte == 0x01` 검사를 혼동시킬 수 있음
        guard raw != 0 else { return [] }

        var remaining = UInt(bitPattern: raw)
        var result = [UInt8]()
        repeat {
            result.append(UInt8(truncatingIfNeeded: remaining & 0xFF))
            remaining >>= 8
        } while remaining != 0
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