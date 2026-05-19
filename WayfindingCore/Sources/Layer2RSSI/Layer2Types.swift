// Layer2Types.swift — Layer 2 public output schema.
// Schema is permanently append-only per L2 §7.1.

import Foundation

/// Output payload emitted by Layer 2 for every input sample.
/// Field names, types, and semantics are locked (L2 §7).
public struct Layer2Output: Sendable {
    // Pass-through identifiers
    public let beaconId: String
    public let receiverDeviceId: String
    public let timestamp_ns: UInt64

    // Stage 2 IIR output (display-friendly smoother; Layer 3 does NOT use this for inversion)
    public let filteredRssi_dBm: Double

    // Stage 1 Kalman posterior (used by Layer 3 for distance inversion)
    public let kalmanRssi_dBm: Double
    public let kalmanCovariance: Double

    // Stage 1 bookkeeping
    public let lastInnovation_dBm: Double
    public let rMeas_dBm2: Double

    // Stage 0 flag
    public let medianPreFilterApplied: Bool

    // Convergence flag (§6)
    public let filterConverged: Bool

    // Sample counter
    public let rawSampleCount: Int

    // Innovation skewness telemetry (§4.9)
    public let innovationSkewness_30s: Double

    public init(
        beaconId: String, receiverDeviceId: String, timestamp_ns: UInt64,
        filteredRssi_dBm: Double, kalmanRssi_dBm: Double,
        kalmanCovariance: Double, lastInnovation_dBm: Double,
        rMeas_dBm2: Double, medianPreFilterApplied: Bool,
        filterConverged: Bool, rawSampleCount: Int,
        innovationSkewness_30s: Double
    ) {
        self.beaconId = beaconId
        self.receiverDeviceId = receiverDeviceId
        self.timestamp_ns = timestamp_ns
        self.filteredRssi_dBm = filteredRssi_dBm
        self.kalmanRssi_dBm = kalmanRssi_dBm
        self.kalmanCovariance = kalmanCovariance
        self.lastInnovation_dBm = lastInnovation_dBm
        self.rMeas_dBm2 = rMeas_dBm2
        self.medianPreFilterApplied = medianPreFilterApplied
        self.filterConverged = filterConverged
        self.rawSampleCount = rawSampleCount
        self.innovationSkewness_30s = innovationSkewness_30s
    }
}
