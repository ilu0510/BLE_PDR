// KalmanFilter1D.swift — Layer 2, Stage 1 (§4)
// 1D scalar Kalman filter for RSSI smoothing.
// All arithmetic in double precision (§9).

import Foundation

enum KalmanFilter1D {
    struct UpdateResult {
        let x_hat: Double        // posterior estimate
        let P: Double            // posterior covariance
        let innovation: Double   // ν = z_k - x_hat_minus (0 on first sample)
        let n_intervals: Int     // used in predict step (0 on first sample)
    }

    /// Process the FIRST sample for a beacon: initialise state, skip predict/update.
    /// Returns UpdateResult with innovation = 0, n_intervals = 0.
    static func initialise(z_k: Double, timestamp_ns: UInt64,
                           state: BeaconFilterState, config: Layer2Config) -> UpdateResult {
        state.x_hat = z_k
        state.P = config.P_0
        state.lastObservationTime_ns = timestamp_ns
        state.sampleCount = 1
        state.lastInnovation = 0.0
        state.isInitialised = true
        return UpdateResult(x_hat: z_k, P: config.P_0, innovation: 0.0, n_intervals: 0)
    }

    /// Process a subsequent sample (sample 2 onward): predict + update.
    static func update(z_k: Double, timestamp_ns: UInt64,
                       state: BeaconFilterState, config: Layer2Config) -> UpdateResult {
        // ── Predict ──────────────────────────────────────────────────────────
        let elapsed_ns = timestamp_ns > state.lastObservationTime_ns
            ? timestamp_ns - state.lastObservationTime_ns
            : 0

        let rawIntervals = Double(elapsed_ns) / Double(state.advertisingIntervalNominal_ns)
        let roundedIntervals = Int(rawIntervals.rounded())             // round half to even per §9
        let n_intervals = max(1, min(roundedIntervals, config.maxIntervalsCap))

        let Q = config.Q_proc   // read fresh (§4.2)
        let R = config.R_meas   // read fresh (§4.2)

        let x_hat_minus = state.x_hat
        let P_minus = state.P + Q * Double(n_intervals)

        // ── Update ───────────────────────────────────────────────────────────
        let nu = z_k - x_hat_minus
        let K  = P_minus / (P_minus + R)
        let x_hat_new = x_hat_minus + K * nu
        let P_new = (1.0 - K) * P_minus

        // ── Bookkeeping ──────────────────────────────────────────────────────
        state.x_hat = x_hat_new
        state.P = P_new
        state.lastObservationTime_ns = timestamp_ns
        state.sampleCount += 1
        state.lastInnovation = nu

        // ── Tier 2 advertising interval inference ────────────────────────────
        if elapsed_ns > 0 {
            if state.interArrivalBuffer.count >= 20 {
                state.interArrivalBuffer.removeFirst()
            }
            state.interArrivalBuffer.append(elapsed_ns)
            if state.interArrivalBuffer.count >= 20 {
                let sorted = state.interArrivalBuffer.sorted()
                let median: UInt64
                let mid = sorted.count / 2
                if sorted.count % 2 == 0 {
                    median = (sorted[mid - 1] + sorted[mid]) / 2
                } else {
                    median = sorted[mid]
                }
                if median > 0 {
                    state.advertisingIntervalNominal_ns = median
                }
            }
        }

        return UpdateResult(x_hat: x_hat_new, P: P_new, innovation: nu, n_intervals: n_intervals)
    }
}
