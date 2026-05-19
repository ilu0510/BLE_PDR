// IIRLowPassFilter.swift — Layer 2, Stage 2 (§5)
// IIR low-pass feedback filter.
// y = alpha * x_hat + (1 - alpha) * y_previous   (samples 2+)
// y = x_hat                                        (first sample)

import Foundation

enum IIRLowPassFilter {
    /// Process Stage 2. Mutates `state.y`.
    /// Returns the new y value.
    static func process(x_hat: Double, state: BeaconFilterState, config: Layer2Config) -> Double {
        let alpha = config.alpha   // read fresh (§5.2)
        if state.sampleCount <= 1 {
            // First sample initialisation (§5.3): y = x_hat.
            state.y = x_hat
        } else {
            state.y = alpha * x_hat + (1.0 - alpha) * state.y
        }
        return state.y
    }
}
