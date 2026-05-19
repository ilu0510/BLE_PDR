// ClockDomain.swift — Layer 1
// Resolution of L2.5 §4.2 and L3 §3.2.1 open item.
// The canonical clock for the entire app is MONOTONIC, boot-relative,
// nanoseconds, derived from mach_absolute_time().
//
// BLE (CLBeacon) provides wall-clock timestamps; IMU (CMDeviceMotion)
// provides seconds-since-boot. This module converts BLE timestamps into
// the same monotonic ns domain as IMU timestamps so all layers downstream
// see a single consistent time base.

import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// A once-captured anchor that allows conversion from wall-clock to monotonic ns.
/// Captured at app start and refreshed on process suspend/resume.
public struct ClockAnchor: Sendable {
    /// Wall-clock seconds since 1970-01-01T00:00:00Z, captured at anchor time.
    public let wallClockSeconds: Double
    /// Monotonic nanoseconds (mach_absolute_time converted via mach_timebase_info),
    /// captured at the same instant as wallClockSeconds.
    public let monotonicNs: UInt64

    /// Capture a new anchor right now.
    public static func capture() -> ClockAnchor {
        // Read both clocks back-to-back to minimise skew between them.
        let wall = Date().timeIntervalSince1970
        let mono = monotonicNanoseconds()
        return ClockAnchor(wallClockSeconds: wall, monotonicNs: mono)
    }

    /// Convert a wall-clock Date to monotonic nanoseconds using this anchor.
    /// Used at the Layer 1 BLE ingestion boundary for CLBeacon timestamps.
    public func toMonotonicNs(wallClockDate date: Date) -> UInt64 {
        let wallOffsetSeconds = date.timeIntervalSince1970 - wallClockSeconds
        let wallOffsetNs = Int64(wallOffsetSeconds * 1_000_000_000.0)
        // Clamp to zero to avoid underflow if date is slightly before anchor.
        let result = Int64(bitPattern: monotonicNs) + wallOffsetNs
        return result >= 0 ? UInt64(result) : 0
    }

    /// Convert CoreMotion's device-boot-relative timestamp (seconds) to monotonic ns.
    /// CMDeviceMotion.timestamp is already in the same domain as mach_absolute_time.
    public static func coreMotionTimestampToMonotonicNs(_ t: TimeInterval) -> UInt64 {
        return UInt64(max(0, t * 1_000_000_000.0))
    }
}

/// Read the current value of the monotonic clock in nanoseconds.
public func monotonicNanoseconds() -> UInt64 {
#if canImport(Darwin)
    var info = mach_timebase_info_data_t()
    mach_timebase_info(&info)
    let machTime = mach_absolute_time()
    // Convert mach ticks to nanoseconds.
    return machTime * UInt64(info.numer) / UInt64(info.denom)
#else
    // Fallback for non-Darwin platforms (used in tests on Linux CI).
    return UInt64(Date().timeIntervalSince1970 * 1_000_000_000.0)
#endif
}
