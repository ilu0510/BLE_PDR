// VirtualSensors.swift — Layer 2.5, Stage 1 (§5)
// Per-sample virtual sensor calculation.
// 12 total channels: 3 raw + 9 virtual (magnitude, per-axis stddev, per-axis RMS,
// inclination TD, inclination LR).

import Foundation

/// Mutable state for the virtual sensor rolling windows.
final class VirtualSensorState {
    // Rolling windows for stddev and RMS (15 samples per axis per §5.2)
    var stddevWindowX: [Double] = []
    var stddevWindowY: [Double] = []
    var stddevWindowZ: [Double] = []

    var rmsWindowX: [Double] = []
    var rmsWindowY: [Double] = []
    var rmsWindowZ: [Double] = []

    var coldStartSamplesRemaining: Int = 15   // §5.6

    init() {}
}

/// One computed virtual-sensor sample across all 12 channels.
struct VirtualSensorSample {
    // Raw accelerometer (channels 0–2)
    let ax: Double; let ay: Double; let az: Double
    // Magnitude (channel 3)
    let magnitude: Double
    // Per-axis stddev (channels 4–6)
    let stddev_x: Double; let stddev_y: Double; let stddev_z: Double
    // Per-axis RMS (channels 7–9)
    let rms_x: Double; let rms_y: Double; let rms_z: Double
    // Inclination (channels 10–11)
    let incl_TD: Double   // atan2(ay, az)
    let incl_LR: Double   // atan2(ax, az)

    /// All 12 channels as a flat array, in order.
    var allChannels: [Double] {
        [ax, ay, az, magnitude,
         stddev_x, stddev_y, stddev_z,
         rms_x, rms_y, rms_z,
         incl_TD, incl_LR]
    }
}

enum VirtualSensors {
    static let windowSize = 15

    /// Process one IMU sample. Mutates `state`. Returns the 12-channel sample.
    static func update(ax: Double, ay: Double, az: Double,
                       state: VirtualSensorState) -> VirtualSensorSample {
        // Magnitude and inclination require no rolling window.
        let magnitude = (ax*ax + ay*ay + az*az).squareRoot()
        let incl_TD = atan2(ay, az)
        let incl_LR = atan2(ax, az)

        // Push into rolling windows.
        push(value: ax, into: &state.stddevWindowX, maxSize: windowSize)
        push(value: ay, into: &state.stddevWindowY, maxSize: windowSize)
        push(value: az, into: &state.stddevWindowZ, maxSize: windowSize)
        push(value: ax, into: &state.rmsWindowX, maxSize: windowSize)
        push(value: ay, into: &state.rmsWindowY, maxSize: windowSize)
        push(value: az, into: &state.rmsWindowZ, maxSize: windowSize)

        // Cold-start: first 15 samples emit 0.0 for windowed sensors (§5.6).
        let stddev_x: Double; let stddev_y: Double; let stddev_z: Double
        let rms_x: Double; let rms_y: Double; let rms_z: Double

        if state.coldStartSamplesRemaining > 0 {
            state.coldStartSamplesRemaining -= 1
            stddev_x = 0.0; stddev_y = 0.0; stddev_z = 0.0
            rms_x = 0.0; rms_y = 0.0; rms_z = 0.0
        } else {
            stddev_x = stddev(state.stddevWindowX)
            stddev_y = stddev(state.stddevWindowY)
            stddev_z = stddev(state.stddevWindowZ)
            rms_x = rms(state.rmsWindowX)
            rms_y = rms(state.rmsWindowY)
            rms_z = rms(state.rmsWindowZ)
        }

        return VirtualSensorSample(
            ax: ax, ay: ay, az: az, magnitude: magnitude,
            stddev_x: stddev_x, stddev_y: stddev_y, stddev_z: stddev_z,
            rms_x: rms_x, rms_y: rms_y, rms_z: rms_z,
            incl_TD: incl_TD, incl_LR: incl_LR
        )
    }

    // ── Helpers ───────────────────────────────────────────────────────────────

    private static func push(value: Double, into buffer: inout [Double], maxSize: Int) {
        if buffer.count >= maxSize { buffer.removeFirst() }
        buffer.append(value)
    }

    private static func stddev(_ values: [Double]) -> Double {
        guard values.count > 1 else { return 0.0 }
        let mean = values.reduce(0.0, +) / Double(values.count)
        let variance = values.reduce(0.0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
        return variance.squareRoot()
    }

    private static func rms(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0.0 }
        let sumSq = values.reduce(0.0) { $0 + $1 * $1 }
        return (sumSq / Double(values.count)).squareRoot()
    }
}
