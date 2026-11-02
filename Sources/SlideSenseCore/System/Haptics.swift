import AppKit
import Foundation

/// A haptic motor that fires numbered waveforms; `TrackpadActuator` on real hardware.
protocol HapticMotor: AnyObject {
    /// Returns false if the waveform could not be fired.
    func actuate(_ waveform: Int32) -> Bool
}

extension TrackpadActuator: HapticMotor {}

/// Trackpad haptics.
///
/// Ticks go straight to the trackpad's motor (`TrackpadActuator`), which feels like a
/// real click. If the motor cannot be driven, the public AppKit feedback API is used,
/// which macOS keeps soft.
public final class Haptics {
    public static let shared = Haptics(motor: TrackpadActuator()) { pattern in
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    private let motor: HapticMotor?
    private let fallback: (NSHapticFeedbackManager.FeedbackPattern) -> Void

    init(motor: HapticMotor?, fallback: @escaping (NSHapticFeedbackManager.FeedbackPattern) -> Void) {
        self.motor = motor
        self.fallback = fallback
    }

    /// Whether ticks use the trackpad motor rather than the soft AppKit patterns.
    public var usesTrackpadMotor: Bool { motor != nil }

    /// A single step tick, used while a slide crosses a level boundary.
    public func tick(_ strength: HapticStrength) {
        if let motor, motor.actuate(strength.waveform) { return }
        fallback(strength.feedbackPattern)
    }

    /// A heavier buzz, used for mute.
    public func buzz(_ strength: HapticStrength) {
        tick(.strong)
        if strength == .strong {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
                self?.tick(.strong)
            }
        }
    }

    /// `SlideSense --test-haptics`: fires every known motor waveform three times,
    /// numbered, so the strengths can be compared by feel.
    public static func demo(waveforms: [Int32] = [1, 2, 3, 4, 5, 6, 15, 16]) {
        guard let actuator = TrackpadActuator() else {
            print("The trackpad motor is not available; SlideSense uses the soft AppKit haptics.")
            return
        }
        print("Rest a finger lightly on the trackpad.")
        Thread.sleep(forTimeInterval: 2)
        for waveform in waveforms {
            print("Waveform \(waveform)")
            for _ in 0..<3 {
                if !actuator.actuate(waveform) { print("  (failed)") }
                Thread.sleep(forTimeInterval: 0.3)
            }
            Thread.sleep(forTimeInterval: 1.2)
        }
        print("Done. Current mapping: light \(HapticStrength.light.waveform), medium \(HapticStrength.medium.waveform), strong \(HapticStrength.strong.waveform).")
    }
}

extension HapticStrength {
    /// The trackpad motor waveform for this strength.
    var waveform: Int32 {
        switch self {
        case .light: return 3
        case .medium: return 4
        case .strong: return 6
        }
    }

    /// The AppKit pattern used when the motor is not available.
    var feedbackPattern: NSHapticFeedbackManager.FeedbackPattern {
        switch self {
        case .light: return .alignment
        case .medium: return .generic
        case .strong: return .levelChange
        }
    }
}
