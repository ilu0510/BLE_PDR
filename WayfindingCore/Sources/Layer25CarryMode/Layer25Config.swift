// Layer25Config.swift — Layer 2.5 runtime configuration.
// Locked and pilot-tunable parameters per L2.5 §15.

import Foundation

public final class Layer25Config {
    public static let shared = Layer25Config()

    // ── Locked constants ──────────────────────────────────────────────────────
    public let f_s: Double = 50.0                // Hz
    public let windowLength_s: Double = 2.0      // W
    public let hopInterval_s: Double = 1.0       // H
    public let samplesPerWindow: Int = 100        // N = W * f_s
    public let bufferCapacity: Int = 100
    public let minSamplesPerWindow: Int = 80
    public let virtualSensorWindow: Int = 15     // W_v
    public let numChannels: Int = 12             // 3 raw + 9 virtual
    public let pcaDimsPerChannel: Int = 5        // K
    public let featureVectorDim: Int = 60        // numChannels * K
    public let numClasses: Int = 5
    public let classSmoothingWindow: Int = 3     // seconds = 3 predictions
    public let staleThreshold_ns: UInt64 = 5_000_000_000   // 5 s

    // ── Pilot-tunable (remote-config) ─────────────────────────────────────────
    public var confidenceThreshold: Double = 0.6    // range [0.4, 0.9]
    public var outlierThreshold: Double = 0.0       // calibrated per model artifact

    // ── Model version acceptance range ───────────────────────────────────────
    public let minAcceptedModelMajor: Int = 1
    public let maxAcceptedModelMajor: Int = 1   // < 2.0.0

    public init() {}
}
