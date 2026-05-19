// ConvergenceFlag.swift — Layer 2, §6
// Convergence flag computation using live Q_proc and R_meas values.
// Recomputed on every sample so remote-config retunes are reflected immediately.

import Foundation

enum ConvergenceFlag {
    /// Compute filterConverged from post-update P and sampleCount.
    /// Uses the CURRENT Q_proc and R_meas from config (live parameter read).
    static func compute(P: Double, sampleCount: Int, config: Layer2Config) -> Bool {
        let Q = config.Q_proc   // read fresh
        let R = config.R_meas   // read fresh
        let mult = config.convergenceThresholdMultiplier
        let guard_ = config.convergenceSampleCountGuard

        // P_infinity = (Q + sqrt(Q² + 4·Q·R)) / 2
        let P_infinity = (Q + (Q * Q + 4.0 * Q * R).squareRoot()) / 2.0
        let threshold = P_infinity * mult

        return P <= threshold && sampleCount >= guard_
    }
}
