// Layer3Processor.swift — Layer 3
// Orchestrates the per-sample pipeline: §9 execution sequence.
// Stateless beyond venue-bundle lookups (L3 §15).

import Foundation
import VenueBundle

// CarryMode UNKNOWN raw value (L2.5 §12.1)
private let CARRY_MODE_UNKNOWN: UInt8 = 5

public protocol Layer3Delegate: AnyObject {
    func layer3(_ processor: Layer3Processor, didProduce output: Layer3Output)
}

public final class Layer3Processor {
    private let config: Layer3Config
    private let venueBundle: VenueBundleLoader

    public weak var delegate: Layer3Delegate?

    // Latest carry-mode state, updated at ~1 Hz by Layer 2.5.
    // Protected by `carryModeLock` for cross-thread access.
    private var _latestCarryMode: CarryModeStateSnapshot = .unknown
    private let carryModeLock = NSLock()

    public init(config: Layer3Config = .shared, venueBundle: VenueBundleLoader) {
        self.config = config
        self.venueBundle = venueBundle
    }

    /// Update the latest carry-mode state (called by Layer 2.5 at ~1 Hz).
    public func updateCarryMode(_ state: CarryModeStateSnapshot) {
        carryModeLock.lock()
        _latestCarryMode = state
        carryModeLock.unlock()
    }

    /// Process one Layer 2 output sample. May be called on any thread.
    public func process(sample: Layer2Output) {
        carryModeLock.lock()
        let carrySnapshot = _latestCarryMode
        carryModeLock.unlock()

        let output = processSample(sample: sample, carryModeSnapshot: carrySnapshot)
        delegate?.layer3(self, didProduce: output)
    }

    // ── Per-sample execution sequence (§9) ───────────────────────────────────

    private func processSample(
        sample: Layer2Output,
        carryModeSnapshot: CarryModeStateSnapshot
    ) -> Layer3Output {
        let cfg = config

        // Step 1 — Stage 0: path-loss parameter lookup
        let params = venueBundle.resolveParams(for: sample.beaconId)

        // Step 1.5 — NaN check (§10): if any consumed field is NaN, suppress.
        let nanFields: [Double] = [sample.kalmanRssi_dBm, sample.kalmanCovariance,
                                    sample.lastInnovation_dBm, sample.rMeas_dBm2]
        if nanFields.contains(where: { $0.isNaN }) {
            return suppressedOutput(sample: sample, params: params)
        }

        // Step 2 — Stage 1: distance inversion
        let invResult = DistanceInversion.compute(
            R: sample.kalmanRssi_dBm,
            n: params.n,
            C0: params.C0_dBm,
            sigma2_shadow: params.sigma2_shadow,
            biasCorrectionEnabled: cfg.biasCorrectionEnabled
        )

        // Determine carry-mode raw value for this sample.
        let carryModeRaw = resolveCarryMode(
            snapshot: carryModeSnapshot,
            sampleTimestamp_ns: sample.timestamp_ns,
            config: cfg
        )

        // Step 3 — Stage 2: σ propagation [IMPROVEMENT 2: uses d_MLE]
        // Step 4 — Stage 2.1: pose inflation [IMPROVEMENT 1]
        let uncertResult = UncertaintyPropagation.compute(
            d_MLE: invResult.d_MLE,
            n: params.n,
            kalmanCovariance: sample.kalmanCovariance,
            sigma2_shadow: params.sigma2_shadow,
            carryModeRaw: carryModeRaw,
            config: cfg
        )

        // Step 5 — Stage 3: quality gates
        let gateResult = QualityGates.apply(
            d_hat: invResult.d_hat,
            sigma_d_after_pose: uncertResult.sigma_d_after_pose,
            filterConverged: sample.filterConverged,
            lastInnovation_dBm: sample.lastInnovation_dBm,
            kalmanCovariance: sample.kalmanCovariance,
            rMeas_dBm2: sample.rMeas_dBm2,
            config: cfg
        )

        // Step 6 — Emit payload
        return Layer3Output(
            beaconId: sample.beaconId,
            receiverDeviceId: sample.receiverDeviceId,
            timestamp_ns: sample.timestamp_ns,
            distance_m: gateResult.d_final,
            distanceSigma_m: gateResult.sigma_d_final,
            quality: gateResult.quality,
            pathLossExponent: params.n,
            referenceRssi_dBm: params.C0_dBm,
            shadowingVariance_dBm2: params.sigma2_shadow,
            paramSource: params.paramSource,
            rssiSourceUsed_dBm: sample.kalmanRssi_dBm,
            rssiVariance_dBm2: sample.kalmanCovariance,
            biasCorrectionFactor: invResult.K_bias,
            lastInnovation_dBm: sample.lastInnovation_dBm,
            filterConverged: sample.filterConverged,
            rMeas_dBm2: sample.rMeas_dBm2,
            medianPreFilterApplied: sample.medianPreFilterApplied,
            carryMode: carryModeRaw,
            poseInflationApplied: cfg.poseInflationEnabled ? uncertResult.poseInflationApplied : 1.0,
            channelSeparationApplied: false
        )
    }

    /// Resolve the carry-mode raw value, applying staleness check (§3.2, §7.3).
    private func resolveCarryMode(
        snapshot: CarryModeStateSnapshot,
        sampleTimestamp_ns: UInt64,
        config: Layer3Config
    ) -> UInt8 {
        let gap: UInt64 = sampleTimestamp_ns > snapshot.timestamp_ns
            ? sampleTimestamp_ns - snapshot.timestamp_ns
            : snapshot.timestamp_ns - sampleTimestamp_ns
        if gap > config.carryModeStalenessThreshold_ns {
            return CARRY_MODE_UNKNOWN
        }
        return snapshot.carryModeRaw
    }

    /// Build suppressed output for NaN input (§11.3).
    private func suppressedOutput(sample: Layer2Output, params: ResolvedParams) -> Layer3Output {
        Layer3Output(
            beaconId: sample.beaconId,
            receiverDeviceId: sample.receiverDeviceId,
            timestamp_ns: sample.timestamp_ns,
            distance_m: Double.nan,
            distanceSigma_m: Double.infinity,
            quality: .suppress,
            pathLossExponent: params.n,
            referenceRssi_dBm: params.C0_dBm,
            shadowingVariance_dBm2: params.sigma2_shadow,
            paramSource: params.paramSource,
            rssiSourceUsed_dBm: sample.kalmanRssi_dBm,
            rssiVariance_dBm2: sample.kalmanCovariance,
            biasCorrectionFactor: 1.0,
            lastInnovation_dBm: sample.lastInnovation_dBm,
            filterConverged: sample.filterConverged,
            rMeas_dBm2: sample.rMeas_dBm2,
            medianPreFilterApplied: sample.medianPreFilterApplied,
            carryMode: CARRY_MODE_UNKNOWN,
            poseInflationApplied: 1.0,
            channelSeparationApplied: false
        )
    }
}

/// Lightweight snapshot of CarryModeState for cross-thread sharing.
public struct CarryModeStateSnapshot: Sendable {
    public let carryModeRaw: UInt8
    public let confidence: Double
    public let timestamp_ns: UInt64

    public static let unknown = CarryModeStateSnapshot(
        carryModeRaw: CARRY_MODE_UNKNOWN, confidence: 0.0, timestamp_ns: 0)

    public init(carryModeRaw: UInt8, confidence: Double, timestamp_ns: UInt64) {
        self.carryModeRaw = carryModeRaw
        self.confidence = confidence
        self.timestamp_ns = timestamp_ns
    }
}
