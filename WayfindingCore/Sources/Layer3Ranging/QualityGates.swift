// QualityGates.swift — Layer 3, Stage 3 (§8)
// Four quality gates applied in order: range → cold-start → NLOS → near-field.
// Gate order rationale documented in §8.5.

import Foundation

enum QualityGates {
    struct GateResult {
        let d_final: Double
        let sigma_d_final: Double
        let quality: Layer3Quality
    }

    /// Apply all four quality gates in sequence.
    /// - Parameters:
    ///   - d_hat:                Bias-corrected distance estimate
    ///   - sigma_d_after_pose:   σ_d after pose inflation (or base if inflation off)
    ///   - filterConverged:      From Layer 2
    ///   - lastInnovation_dBm:   From Layer 2
    ///   - kalmanCovariance:     P_k from Layer 2
    ///   - rMeas_dBm2:           R_meas from Layer 2 sample (§8.3 reads this, not a constant)
    ///   - config:               Layer 3 config
    static func apply(
        d_hat: Double,
        sigma_d_after_pose: Double,
        filterConverged: Bool,
        lastInnovation_dBm: Double,
        kalmanCovariance: Double,
        rMeas_dBm2: Double,
        config: Layer3Config
    ) -> GateResult {
        var quality = Layer3Quality()
        var d_final = d_hat
        var sigma_d = sigma_d_after_pose

        // ── Gate 1: Range gate (early exit) ──────────────────────────────────
        if d_final > config.d_max {
            quality.insert(.suppress)
            return GateResult(d_final: d_final, sigma_d_final: .infinity, quality: quality)
        }

        // ── Gate 2: Cold-start ───────────────────────────────────────────────
        if !filterConverged {
            sigma_d *= config.conv_inflation
            quality.insert(.coldStart)
        }

        // ── Gate 3: NLOS (innovation-driven) ─────────────────────────────────
        // Threshold reads rMeas_dBm2 from the sample, not a hardcoded constant (§8.3).
        let nlos_threshold = config.nlos_threshold_sigma * (kalmanCovariance + rMeas_dBm2).squareRoot()
        if abs(lastInnovation_dBm) > nlos_threshold {
            sigma_d *= config.nlos_inflation
            quality.insert(.nlosSuspected)
        }

        // ── Gate 4: Near-field clamp ─────────────────────────────────────────
        if d_final < config.d_min {
            d_final = config.d_min
            quality.insert(.nearFieldClamped)
        }

        return GateResult(d_final: d_final, sigma_d_final: sigma_d, quality: quality)
    }
}
