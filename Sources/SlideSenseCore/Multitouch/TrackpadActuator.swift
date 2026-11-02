import CoreFoundation
import Darwin
import Foundation

/// Drives the Force Touch trackpad's haptic motor directly.
///
/// The public `NSHapticFeedbackManager` only offers soft alignment nudges. The
/// private `MTActuator` functions in `MultitouchSupport.framework` fire the same
/// waveforms as a real click, so a tick can be felt clearly. Every symbol is looked
/// up at run time; if one is missing, `init` fails and callers fall back to AppKit.
final class TrackpadActuator {
    private typealias CreateFn = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
    private typealias OpenCloseFn = @convention(c) (CFTypeRef) -> Int32
    private typealias ActuateFn = @convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32
    private typealias CreateDefaultFn = @convention(c) () -> UnsafeMutableRawPointer?
    private typealias DeviceIDFn = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UInt64>) -> Int32

    private let create: CreateFn
    private let open: OpenCloseFn
    private let close: OpenCloseFn
    private let actuateFn: ActuateFn
    private let deviceID: UInt64
    private let lock = NSLock()
    private var actuator: CFTypeRef?

    init?() {
        guard
            let handle = MultitouchLibrary.openFramework(),
            let create = dlsym(handle, "MTActuatorCreateFromDeviceID"),
            let open = dlsym(handle, "MTActuatorOpen"),
            let close = dlsym(handle, "MTActuatorClose"),
            let actuate = dlsym(handle, "MTActuatorActuate"),
            let createDefault = dlsym(handle, "MTDeviceCreateDefault"),
            let getID = dlsym(handle, "MTDeviceGetDeviceID")
        else {
            return nil
        }

        // The default multitouch device is the built-in trackpad on a MacBook.
        guard let device = unsafeBitCast(createDefault, to: CreateDefaultFn.self)() else { return nil }
        var id: UInt64 = 0
        guard unsafeBitCast(getID, to: DeviceIDFn.self)(device, &id) == 0, id != 0 else { return nil }

        self.create = unsafeBitCast(create, to: CreateFn.self)
        self.open = unsafeBitCast(open, to: OpenCloseFn.self)
        self.close = unsafeBitCast(close, to: OpenCloseFn.self)
        self.actuateFn = unsafeBitCast(actuate, to: ActuateFn.self)
        self.deviceID = id
    }

    deinit {
        if let actuator { _ = close(actuator) }
    }

    /// Fires one waveform. Returns false if the motor could not be driven, so the
    /// caller can fall back. A failed handle is reopened once, in case it went stale.
    @discardableResult
    func actuate(_ waveform: Int32) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        for _ in 0..<2 {
            guard let actuator = openedActuator() else { return false }
            if actuateFn(actuator, waveform, 0, 0, 2) == 0 { return true }
            _ = close(actuator)
            self.actuator = nil
        }
        return false
    }

    private func openedActuator() -> CFTypeRef? {
        if let actuator { return actuator }
        guard let created = create(deviceID)?.takeRetainedValue() else { return nil }
        guard open(created) == 0 else { return nil }
        actuator = created
        return created
    }
}
