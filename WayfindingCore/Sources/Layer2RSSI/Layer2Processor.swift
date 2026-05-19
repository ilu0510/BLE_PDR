// Layer2Processor.swift — Layer 2
// Orchestrates the per-beacon pipeline: Stage 0 → Stage 1 → Stage 2 → §6 → §4.9.
// Per-beacon state keyed on (beaconId, receiverDeviceId) per §8 / §15.
// Thread model: all mutations serialised on `queue` (one serial queue per processor).

import Foundation
import Layer1Acquisition

public protocol Layer2Delegate: AnyObject {
    func layer2(_ processor: Layer2Processor, didProduce output: Layer2Output)
}

public final class Layer2Processor {
    private let config: Layer2Config
    private var states: [String: BeaconFilterState] = [:]
    private let lock = NSLock()

    public weak var delegate: Layer2Delegate?
    public let queue: DispatchQueue

    public init(config: Layer2Config = .shared,
                queue: DispatchQueue = DispatchQueue(label: "com.wayfinding.layer2", qos: .userInteractive)) {
        self.config = config
        self.queue = queue
    }

    /// Process one raw RSSI sample. Must be called on `queue` or any thread
    /// (internal lock protects state). Delegate is called synchronously.
    public func process(sample: Layer1BLESample) {
        let key = "\(sample.beaconId)|\(sample.receiverDeviceId)"
        lock.lock()
        let state: BeaconFilterState
        if let existing = states[key] {
            state = existing
        } else {
            let s = BeaconFilterState()
            states[key] = s
            state = s
        }
        // Process without holding lock on long work — state is only accessed here.
        lock.unlock()

        // Single-beacon processing is serialised by the caller's queue; if
        // multi-threaded access per beacon is needed, add per-state lock here.
        let output = processSample(
            beaconId: sample.beaconId,
            receiverDeviceId: sample.receiverDeviceId,
            rssi_dBm: sample.rssi_dBm,
            timestamp_ns: sample.timestamp_ns,
            state: state
        )
        delegate?.layer2(self, didProduce: output)
    }

    // ── Per-sample execution (§10) ────────────────────────────────────────────

    private func processSample(
        beaconId: String, receiverDeviceId: String,
        rssi_dBm: Double, timestamp_ns: UInt64,
        state: BeaconFilterState
    ) -> Layer2Output {
        let cfg = config  // reference (reads fresh on each property access)

        // Step 1 — Stage 0: median pre-filter
        let (z_k, medianApplied) = MedianPreFilter.process(
            z_raw: rssi_dBm,
            buffer: &state.medianBuffer,
            enabled: cfg.medianPreFilterEnabled
        )

        // Steps 2/3 — Stage 1: Kalman filter
        let kalmanResult: KalmanFilter1D.UpdateResult
        if !state.isInitialised {
            kalmanResult = KalmanFilter1D.initialise(
                z_k: z_k, timestamp_ns: timestamp_ns, state: state, config: cfg
            )
        } else {
            kalmanResult = KalmanFilter1D.update(
                z_k: z_k, timestamp_ns: timestamp_ns, state: state, config: cfg
            )
        }

        // Steps 4/5 — Stage 2: IIR low-pass
        let y = IIRLowPassFilter.process(x_hat: kalmanResult.x_hat, state: state, config: cfg)

        // Step 5a — Innovation skewness (§4.9); push AFTER Stage 1 update
        let skewness = InnovationSkewness.update(nu: kalmanResult.innovation, state: state, config: cfg)

        // Step 6 — Convergence flag (§6)
        let converged = ConvergenceFlag.compute(P: kalmanResult.P, sampleCount: state.sampleCount, config: cfg)

        // Step 7 — Emit payload (§7)
        return Layer2Output(
            beaconId: beaconId,
            receiverDeviceId: receiverDeviceId,
            timestamp_ns: timestamp_ns,
            filteredRssi_dBm: y,
            kalmanRssi_dBm: kalmanResult.x_hat,
            kalmanCovariance: kalmanResult.P,
            lastInnovation_dBm: kalmanResult.innovation,
            rMeas_dBm2: cfg.R_meas,
            medianPreFilterApplied: medianApplied,
            filterConverged: converged,
            rawSampleCount: state.sampleCount,
            innovationSkewness_30s: skewness
        )
    }

    /// Reset all per-beacon state (e.g. on venue change).
    public func reset() {
        lock.lock()
        defer { lock.unlock() }
        states.removeAll()
    }
}
