// ClockTests.swift
// Monotonic clock anchor correctness (ARCHITECTURE_NOTES §1 / L2.5 §4.2 / L3 §3.2.1).

import XCTest
@testable import Layer1Acquisition

final class ClockTests: XCTestCase {

    // ── Conversion correctness ─────────────────────────────────────────────────

    func test_WallClockConversionPreservesOffset() {
        let anchor = ClockAnchor.capture()
        let wallNow = Date()
        let monoNow = anchor.toMonotonicNs(wallClockDate: wallNow)
        let monoCurrent = monotonicNanoseconds()
        // The converted value should be within 100 ms of the current monotonic clock.
        let diff = monoCurrent > monoNow
            ? monoCurrent - monoNow
            : monoNow - monoCurrent
        XCTAssertLessThan(diff, 100_000_000, "Wall-to-mono conversion should be within 100 ms")
    }

    func test_WallClockConversionIsMonotonic() {
        let anchor = ClockAnchor.capture()
        let t1 = anchor.toMonotonicNs(wallClockDate: Date())
        // Small sleep to ensure t2 > t1.
        Thread.sleep(forTimeInterval: 0.01)
        let t2 = anchor.toMonotonicNs(wallClockDate: Date())
        XCTAssertGreaterThan(t2, t1, "Successive conversions must be monotonically increasing")
    }

    // ── CoreMotion timestamp conversion ──────────────────────────────────────

    func test_CoreMotionTimestampConversion() {
        let seconds: TimeInterval = 12345.678
        let ns = ClockAnchor.coreMotionTimestampToMonotonicNs(seconds)
        let expected = UInt64(seconds * 1_000_000_000.0)
        XCTAssertEqual(ns, expected, accuracy: 1)   // within 1 ns of double imprecision
    }

    func test_CoreMotionZeroTimestamp() {
        let ns = ClockAnchor.coreMotionTimestampToMonotonicNs(0.0)
        XCTAssertEqual(ns, 0)
    }

    // ── Anchor refresh simulates suspend/resume ────────────────────────────────

    func test_AnchorRefreshMonotonicity() {
        // Simulate a refresh (as would happen on process resume).
        let anchor1 = ClockAnchor.capture()
        Thread.sleep(forTimeInterval: 0.05)
        let anchor2 = ClockAnchor.capture()
        // Both anchors represent the same underlying time; anchor2 should have
        // higher monotonicNs since it was captured later.
        XCTAssertGreaterThan(anchor2.monotonicNs, anchor1.monotonicNs)
    }

    // ── Pre-anchor date does not crash (clamps to 0) ──────────────────────────

    func test_PreAnchorDateClampsToZero() {
        let anchor = ClockAnchor.capture()
        // A date well before the anchor (e.g., year 2000) should clamp to 0, not underflow.
        let pastDate = Date(timeIntervalSince1970: 946_684_800)   // 2000-01-01
        let result = anchor.toMonotonicNs(wallClockDate: pastDate)
        XCTAssertEqual(result, 0, "Pre-anchor dates must clamp to 0, not underflow")
    }

    // ── Staleness check compatibility ─────────────────────────────────────────

    func test_StalenessFiveSecondThreshold() {
        // A Layer 2 BLE sample and a Layer 2.5 carry-mode state, both in the same
        // monotonic clock domain, with a 0.5 s gap — should be within staleness threshold.
        let anchor = ClockAnchor.capture()
        let bleTime = anchor.toMonotonicNs(wallClockDate: Date())
        let imuTime = ClockAnchor.coreMotionTimestampToMonotonicNs(
            Double(monotonicNanoseconds()) / 1e9 + 0.5  // 0.5 s later
        )
        let gap: UInt64 = imuTime > bleTime ? imuTime - bleTime : bleTime - imuTime
        let staleThreshold: UInt64 = 5_000_000_000
        XCTAssertLessThan(gap, staleThreshold, "0.5 s gap must be within 5 s staleness threshold")
    }
}
