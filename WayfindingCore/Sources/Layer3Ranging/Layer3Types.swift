// Layer3Types.swift — Layer 3 public output schema.
// Schema permanently append-only per L3 §11.2.

import Foundation

/// Quality bitmask bit positions (L3 §11.1). Locked.
public struct Layer3Quality: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let coldStart       = Layer3Quality(rawValue: 1 << 0)  // bit 0
    public static let nlosSuspected   = Layer3Quality(rawValue: 1 << 1)  // bit 1
    public static let nearFieldClamped = Layer3Quality(rawValue: 1 << 2) // bit 2
    public static let suppress        = Layer3Quality(rawValue: 1 << 3)  // bit 3
}

/// Output payload emitted by Layer 3 for every input sample (L3 §11).
public struct Layer3Output: Sendable {
    public let beaconId: String
    public let receiverDeviceId: String
    public let timestamp_ns: UInt64

    public let distance_m: Double         // d̂_final after all gates
    public let distanceSigma_m: Double    // σ_d_final after all gates

    public let quality: Layer3Quality     // bitmask

    // Stage 0 path-loss parameters used
    public let pathLossExponent: Double
    public let referenceRssi_dBm: Double
    public let shadowingVariance_dBm2: Double
    public let paramSource: UInt8         // encoding per §5.2.1

    // Pass-through from Layer 2
    public let rssiSourceUsed_dBm: Double
    public let rssiVariance_dBm2: Double
    public let biasCorrectionFactor: Double
    public let lastInnovation_dBm: Double
    public let filterConverged: Bool
    public let rMeas_dBm2: Double
    public let medianPreFilterApplied: Bool

    // Carry-mode [IMPROVEMENT 1]
    public let carryMode: UInt8           // CarryMode raw value; UNKNOWN=5 per L2.5 §12.1
    public let poseInflationApplied: Double  // 1.0 when feature disabled

    // Forward-compat stub for v2 per-channel separation (always false at v1)
    public let channelSeparationApplied: Bool

    public init(
        beaconId: String, receiverDeviceId: String, timestamp_ns: UInt64,
        distance_m: Double, distanceSigma_m: Double, quality: Layer3Quality,
        pathLossExponent: Double, referenceRssi_dBm: Double, shadowingVariance_dBm2: Double,
        paramSource: UInt8, rssiSourceUsed_dBm: Double, rssiVariance_dBm2: Double,
        biasCorrectionFactor: Double, lastInnovation_dBm: Double, filterConverged: Bool,
        rMeas_dBm2: Double, medianPreFilterApplied: Bool,
        carryMode: UInt8, poseInflationApplied: Double,
        channelSeparationApplied: Bool
    ) {
        self.beaconId = beaconId; self.receiverDeviceId = receiverDeviceId
        self.timestamp_ns = timestamp_ns; self.distance_m = distance_m
        self.distanceSigma_m = distanceSigma_m; self.quality = quality
        self.pathLossExponent = pathLossExponent; self.referenceRssi_dBm = referenceRssi_dBm
        self.shadowingVariance_dBm2 = shadowingVariance_dBm2; self.paramSource = paramSource
        self.rssiSourceUsed_dBm = rssiSourceUsed_dBm; self.rssiVariance_dBm2 = rssiVariance_dBm2
        self.biasCorrectionFactor = biasCorrectionFactor; self.lastInnovation_dBm = lastInnovation_dBm
        self.filterConverged = filterConverged; self.rMeas_dBm2 = rMeas_dBm2
        self.medianPreFilterApplied = medianPreFilterApplied
        self.carryMode = carryMode; self.poseInflationApplied = poseInflationApplied
        self.channelSeparationApplied = channelSeparationApplied
    }
}
