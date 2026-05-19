// DistanceInversion.swift — Layer 3, Stage 1 (§6)
// MLE inversion of log-distance path-loss model, with optional bias correction.

import Foundation

enum DistanceInversion {
    struct Result {
        let d_MLE: Double       // raw MLE estimate (always used for σ_d, even when bias correction on)
        let K_bias: Double      // bias correction factor (1.0 if disabled)
        let d_hat: Double       // final distance estimate = K_bias * d_MLE
    }

    /// Compute distance from RSSI using log-distance path-loss model (§6.2, §6.3).
    /// R = C₀ - 10·n·log₁₀(d) + X
    /// d̂_MLE = 10^((C₀ - R) / (10·n))
    static func compute(
        R: Double,            // kalmanRssi_dBm
        n: Double,            // path-loss exponent
        C0: Double,           // reference RSSI at 1 m (dBm)
        sigma2_shadow: Double, // shadowing variance (dBm²)
        biasCorrectionEnabled: Bool
    ) -> Result {
        let d_MLE = pow(10.0, (C0 - R) / (10.0 * n))

        if biasCorrectionEnabled {
            // Chitte et al. (2009) Eq. 16 unbiased estimator.
            let sigma2_natural = sigma2_shadow / 18.857864376269850   // divide by (10/ln10)²
            let K_bias = exp(-(1.0 / n) * (1.0 / n) * sigma2_natural / 2.0)
            return Result(d_MLE: d_MLE, K_bias: K_bias, d_hat: K_bias * d_MLE)
        } else {
            return Result(d_MLE: d_MLE, K_bias: 1.0, d_hat: d_MLE)
        }
    }
}

// Constant: (10 / ln(10))² = 18.857864376269850
// Used in bias correction: σ²_natural = σ²_shadow / 18.857864...
