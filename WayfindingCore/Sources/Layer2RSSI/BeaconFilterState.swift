// BeaconFilterState.swift — Layer 2
// Per-beacon mutable state, keyed on (beaconId, receiverDeviceId).
// Initialised on first observation; persists across samples.
// State memory: ~330 bytes per beacon (L2 §8).

import Foundation

/// All mutable state for one (beaconId, receiverDeviceId) pipeline instance.
/// NOT thread-safe on its own; Layer2Processor serialises access via a per-beacon
/// serial queue / lock (L2 §15).
final class BeaconFilterState {
    // ── Stage 0: Median pre-filter ───────────────────────────────────────────
    var medianBuffer: [Double] = []    // FIFO, max 3 entries

    // ── Stage 1: Kalman filter ───────────────────────────────────────────────
    var x_hat: Double = 0.0            // Kalman posterior estimate (dBm)
    var P: Double = 1.0                // Posterior covariance (dBm²)
    var lastObservationTime_ns: UInt64 = 0
    var sampleCount: Int = 0
    var lastInnovation: Double = 0.0

    // Innovation history ring buffer for skewness (§4.9): max 30 entries, FIFO.
    var innovationHistory: [Double] = []

    // Per-beacon advertising interval, 3-tier source (§4.3.1).
    var advertisingIntervalNominal_ns: UInt64 = 275_000_000  // Tier 3 fallback

    // Tier 2 inference: inter-arrival times of last 20 successful samples.
    var interArrivalBuffer: [UInt64] = []    // raw inter-arrival ns values, max 20

    // ── Stage 2: IIR low-pass ────────────────────────────────────────────────
    var y: Double = 0.0                // IIR output (dBm)

    // ── Initialisation flag ──────────────────────────────────────────────────
    var isInitialised: Bool = false

    init() {}
}
