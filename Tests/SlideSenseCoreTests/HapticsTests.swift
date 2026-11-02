import AppKit
import XCTest
@testable import SlideSenseCore

final class HapticsTests: XCTestCase {
    private final class FakeMotor: HapticMotor {
        var works = true
        var fired: [Int32] = []

        func actuate(_ waveform: Int32) -> Bool {
            fired.append(waveform)
            return works
        }
    }

    func testTicksFireTheMotorWaveformForEachStrength() {
        let motor = FakeMotor()
        var patterns: [NSHapticFeedbackManager.FeedbackPattern] = []
        let haptics = Haptics(motor: motor) { patterns.append($0) }

        haptics.tick(.light)
        haptics.tick(.medium)
        haptics.tick(.strong)

        XCTAssertEqual(motor.fired, [3, 4, 6])
        XCTAssertTrue(patterns.isEmpty)
        XCTAssertTrue(haptics.usesTrackpadMotor)
    }

    func testFailedMotorFallsBackToAppKit() {
        let motor = FakeMotor()
        motor.works = false
        var patterns: [NSHapticFeedbackManager.FeedbackPattern] = []
        let haptics = Haptics(motor: motor) { patterns.append($0) }

        haptics.tick(.medium)

        XCTAssertEqual(motor.fired, [4])
        XCTAssertEqual(patterns, [.generic])
    }

    func testMissingMotorUsesAppKit() {
        var patterns: [NSHapticFeedbackManager.FeedbackPattern] = []
        let haptics = Haptics(motor: nil) { patterns.append($0) }

        haptics.tick(.light)
        haptics.tick(.strong)

        XCTAssertEqual(patterns, [.alignment, .levelChange])
        XCTAssertFalse(haptics.usesTrackpadMotor)
    }

    func testMuteBuzzIsOneStrongTickOrTwoOnStrong() {
        let motor = FakeMotor()
        let haptics = Haptics(motor: motor) { _ in }

        haptics.buzz(.light)
        XCTAssertEqual(motor.fired, [6])

        haptics.buzz(.strong)
        let second = expectation(description: "second strong tick")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { second.fulfill() }
        wait(for: [second], timeout: 1)
        XCTAssertEqual(motor.fired, [6, 6, 6])
    }
}
