// InnovationSkewness.swift — Layer 2, §4.9
// Pure observability telemetry; does NOT affect filter behaviour.
// Pearson moment skewness of last ≤30 innovations.

import Foundation

enum InnovationSkewness {
    /// Push innovation ν onto the history buffer and compute skewness.
    /// Mutates `state.innovationHistory` (FIFO, max `config.innovationHistorySize`).
    /// Returns innovationSkewness_30s.
    static func update(nu: Double, state: BeaconFilterState, config: Layer2Config) -> Double {
        let maxSize = config.innovationHistorySize   // 30

        if state.innovationHistory.count >= maxSize {
            state.innovationHistory.removeFirst()
        }
        state.innovationHistory.append(nu)

        return compute(history: state.innovationHistory, config: config)
    }

    static func compute(history: [Double], config: Layer2Config) -> Double {
        let minSamples = config.skewnessMinSamples   // 5
        let n = history.count
        guard n >= minSamples else { return 0.0 }

        let nd = Double(n)
        let mean = history.reduce(0.0, +) / nd

        var variance = 0.0
        for v in history { variance += (v - mean) * (v - mean) }
        variance /= nd

        let stddev = variance.squareRoot()
        guard stddev >= 1e-9 else { return 0.0 }

        var skew = 0.0
        for v in history {
            let norm = (v - mean) / stddev
            skew += norm * norm * norm
        }
        return skew / nd
    }
}
