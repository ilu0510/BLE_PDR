// UncertaintyPropagation.swift — Layer 3, Stage 2 (§7)
// Delta-method σ_d propagation + optional pose inflation [IMPROVEMENT 1, 2].
//
// IMPROVEMENT 2: σ_d uses d̂_MLE (not bias-corrected d̂). See §7.2 and L3 §17.

import Foundation

enum UncertaintyPropagation {
    struct Result {
        let sigma_d_base: Double         // before pose inflation
        let sigma_d_after_pose: Double   // after pose inflation (= base when feature off)
        let poseInflationApplied: Double // factor applied (1.0 when off)
    }

    /// Compute σ_d.
    /// - Parameters:
    ///   - d_MLE:            Uncorrected MLE distance [IMPROVEMENT 2: always use this, not d̂]
    ///   - n:                Path-loss exponent
    ///   - kalmanCovariance: P_k from Layer 2 (not pose-aware)
    ///   - sigma2_shadow:    σ²_shadow from venue bundle
    ///   - carryModeRaw:     CarryMode enum raw value (5 = UNKNOWN)
    ///   - config:           Layer 3 config (poseInflationEnabled, table)
    static func compute(
        d_MLE: Double,
        n: Double,
        kalmanCovariance: Double,
        sigma2_shadow: Double,
        carryModeRaw: UInt8,
        config: Layer3Config
    ) -> Result {
        let LN10_OVER_10 = config.LN10_OVER_10

        // σ²_RSSI = P_k + σ²_shadow (§7.1)
        let sigma2_RSSI = kalmanCovariance + sigma2_shadow

        // σ_d_base = (ln10/10) · (d̂_MLE / n) · sqrt(σ²_RSSI)  [IMPROVEMENT 2: uses d̂_MLE]
        let sigma_d_base = LN10_OVER_10 * (d_MLE / n) * sigma2_RSSI.squareRoot()

        guard config.poseInflationEnabled else {
            return Result(sigma_d_base: sigma_d_base,
                          sigma_d_after_pose: sigma_d_base,
                          poseInflationApplied: 1.0)
        }

        // Pose inflation [IMPROVEMENT 1, §7.3]:
        // σ²_shadow_eff = σ²_shadow · poseInflation[carryMode]
        // σ²_RSSI_eff   = P_k + σ²_shadow_eff
        // σ_d_after_pose = LN10_OVER_10 · (d̂_MLE / n) · sqrt(σ²_RSSI_eff)
        let idx = Int(carryModeRaw)
        let inflation = (idx < config.poseInflationTable.count) ? config.poseInflationTable[idx] : 2.5
        let sigma2_shadow_eff = sigma2_shadow * inflation
        let sigma2_RSSI_eff = kalmanCovariance + sigma2_shadow_eff
        let sigma_d_after_pose = LN10_OVER_10 * (d_MLE / n) * sigma2_RSSI_eff.squareRoot()

        return Result(sigma_d_base: sigma_d_base,
                      sigma_d_after_pose: sigma_d_after_pose,
                      poseInflationApplied: inflation)
    }
}
