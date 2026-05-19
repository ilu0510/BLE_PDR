// Layer3Config.swift — Layer 3 remote-config parameters.
// All tunable values read fresh per sample (L3 §12).

import Foundation

public final class Layer3Config {
    public static let shared = Layer3Config()

    // Distance gates
    public var d_max: Double = 15.0     // m; pilot-tunable
    public let d_min: Double = 0.5      // m; locked

    // Quality gate inflations
    public var conv_inflation: Double = 2.0   // cold-start; pilot-tunable
    public var nlos_inflation: Double = 3.0   // NLOS; pilot-tunable
    public var nlos_threshold_sigma: Double = 3.0   // NLOS sigma multiplier

    // Bias correction (§6.3). Default OFF.
    public var biasCorrectionEnabled: Bool = false

    // Pose inflation (§7.4). Default OFF per v1 launch posture.
    public var poseInflationEnabled: Bool = false

    // Pose inflation table (§7.3). Pilot-tunable per entry.
    // Index matches CarryMode raw values: HAND=0, POCKET=1, EAR=2, SWING=3, TABLE=4, UNKNOWN=5
    public var poseInflationTable: [Double] = [
        1.0,   // HAND
        4.0,   // POCKET
        6.0,   // EAR
        1.5,   // SWING
        1.0,   // TABLE
        2.5,   // UNKNOWN
    ]

    // Staleness threshold for carry-mode state (§3.2, locked)
    public let carryModeStalenessThreshold_ns: UInt64 = 5_000_000_000

    // Locked math constant (§12)
    public let LN10_OVER_10: Double = 0.23025850929940457

    public init() {}
}
