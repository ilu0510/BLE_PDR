// Layer2Config.swift — Layer 2 remote-config parameters.
// Values are read fresh every sample (L2 §4.2, §5.2) so remote-config
// changes take effect immediately without app restart.

import Foundation

/// Remote-config-style parameters for Layer 2.
/// All values are runtime-tunable. Replace backing store with your remote-config
/// SDK (Firebase Remote Config, etc.) as needed; this implementation uses
/// plain stored properties for testability.
public final class Layer2Config {
    public static let shared = Layer2Config()

    // Stage 0 — Median pre-filter (§3.1). Default OFF per blueprint.
    public var medianPreFilterEnabled: Bool = false

    // Stage 1 — Kalman filter (§4.2)
    public var Q_proc: Double = 0.008   // dBm² per advertising interval
    public var R_meas: Double = 4.0     // dBm²

    // Stage 2 — IIR low-pass (§5.2). Range [0.75, 0.99].
    public var alpha: Double = 0.85

    // Locked constants (§4.3) — NOT remote-config, placed here for co-location.
    public let P_0: Double = 1.0
    public let maxIntervalsCap: Int = 60
    public let advertisingIntervalFallback_ns: UInt64 = 275_000_000  // 275 ms

    // Convergence (§6) — locked multiplier and sample-count guard.
    public let convergenceThresholdMultiplier: Double = 1.5
    public let convergenceSampleCountGuard: Int = 5

    // Innovation skewness (§4.9) — locked.
    public let innovationHistorySize: Int = 30
    public let skewnessMinSamples: Int = 5

    public init() {}
}
