// Layer3Tests.swift
// Verbatim test vectors from Layer-3-ranging-pipeline.md §14.
// If any vector fails, the implementation is wrong — not the vector.

import XCTest
import Layer1Acquisition
import Layer2RSSI
import VenueBundle
@testable import Layer3Ranging

final class Layer3Tests: XCTestCase {

    // ── Constants matching blueprint engine defaults ───────────────────────────
    private let N: Double = 1.885       // n_default
    private let C0: Double = -79.35     // C0_default
    private let S2: Double = 36.0       // σ²_shadow_default

    // ── Test helpers ──────────────────────────────────────────────────────────

    /// Minimal VenueBundleLoader with only engine defaults (no per-beacon entries).
    private func makeLoader() -> VenueBundleLoader {
        let b = VenueBundle(
            venueDefaults: PathLossParams(n: N, C0_dBm: C0, sigma2_shadow: S2),
            zones: nil, beacons: [])
        return VenueBundleLoader(bundle: b)
    }

    private func makeProcessor(biasOn: Bool = false,
                                poseOn: Bool = false) -> (Layer3Processor, Layer3Config) {
        let cfg = Layer3Config()
        cfg.biasCorrectionEnabled = biasOn
        cfg.poseInflationEnabled = poseOn
        let p = Layer3Processor(config: cfg, venueBundle: makeLoader())
        return (p, cfg)
    }

    /// Construct a minimal Layer2Output (all defaults, just varying the specified fields).
    private func l2sample(
        beaconId: String = "B1",
        rssi: Double = -79.35,         // default: R = C0 → d̂_MLE = 1.0
        covariance: Double = 0.183,
        innovation: Double = 0.0,
        rMeas: Double = 4.0,
        converged: Bool = true,
        timestamp: UInt64 = 1_000_000_000
    ) -> Layer2Output {
        Layer2Output(
            beaconId: beaconId, receiverDeviceId: "R1",
            timestamp_ns: timestamp,
            filteredRssi_dBm: rssi,
            kalmanRssi_dBm: rssi,
            kalmanCovariance: covariance,
            lastInnovation_dBm: innovation,
            rMeas_dBm2: rMeas,
            medianPreFilterApplied: false,
            filterConverged: converged,
            rawSampleCount: 20,
            innovationSkewness_30s: 0.0
        )
    }

    /// Run one sample through the processor and return the output synchronously.
    private func process(_ sample: Layer2Output,
                          processor: Layer3Processor) -> Layer3Output {
        final class CB: Layer3Delegate {
            var out: Layer3Output?
            func layer3(_ p: Layer3Processor, didProduce o: Layer3Output) { out = o }
        }
        let cb = CB()
        processor.delegate = cb
        processor.process(sample: sample)
        return cb.out!
    }

    // ── §14.1 Distance inversion identity ─────────────────────────────────────

    func test_14_1a_AtOneMetre() {
        // R = C0 → (C0 - R) / (10·n) = 0 → 10^0 = 1.0
        let r = DistanceInversion.compute(R: C0, n: N, C0: C0, sigma2_shadow: S2,
                                           biasCorrectionEnabled: false)
        XCTAssertEqual(r.d_MLE, 1.0, accuracy: 1e-9)
    }

    func test_14_1b_AtTenMetres() {
        // R = C0 - 10·n → d̂_MLE = 10.0
        let R = C0 - 10.0 * N
        let r = DistanceInversion.compute(R: R, n: N, C0: C0, sigma2_shadow: S2,
                                           biasCorrectionEnabled: false)
        XCTAssertEqual(r.d_MLE, 10.0, accuracy: 1e-9)
    }

    // ── §14.2 Bias correction off ──────────────────────────────────────────────

    func test_14_2_BiasCorrectionOff() {
        let r = DistanceInversion.compute(R: C0, n: N, C0: C0, sigma2_shadow: S2,
                                           biasCorrectionEnabled: false)
        XCTAssertEqual(r.K_bias, 1.0)
        XCTAssertEqual(r.d_hat, r.d_MLE)
    }

    // ── §14.3 Bias correction on ───────────────────────────────────────────────

    func test_14_3_BiasCorrectionOn() {
        let r = DistanceInversion.compute(R: C0, n: N, C0: C0, sigma2_shadow: S2,
                                           biasCorrectionEnabled: true)
        // σ²_natural = 36 / (10/ln10)² = 36 / 18.857864... ≈ 1.909
        let sigma2_natural = S2 / 18.857864376269850
        let K_expected = exp(-(1.0/N)*(1.0/N) * sigma2_natural / 2.0)
        XCTAssertEqual(r.K_bias, K_expected, accuracy: 1e-9)
        XCTAssertEqual(r.d_hat, K_expected * r.d_MLE, accuracy: 1e-9)
    }

    // ── §14.4 σ_d propagation at d=5m ─────────────────────────────────────────

    func test_14_4_SigmaAtFiveMetres() {
        let cfg = Layer3Config()
        let r = UncertaintyPropagation.compute(
            d_MLE: 5.0, n: N, kalmanCovariance: 0.183, sigma2_shadow: S2,
            carryModeRaw: 5, config: cfg)
        let sigma2_RSSI = 0.183 + S2
        let expected = 0.23025850929940457 * (5.0 / N) * sigma2_RSSI.squareRoot()
        XCTAssertEqual(r.sigma_d_base, expected, accuracy: 1e-6)
    }

    // ── §14.5 σ_d uses d̂_MLE under bias correction [IMPROVEMENT 2] ───────────

    func test_14_5_SigmaUsesMLE_NotBiasCorrected() {
        // d̂_MLE = 5 m; K_bias ≈ 0.764; d̂_corrected ≈ 3.822 m.
        // σ_d must be computed from 5.0 m, NOT from 3.822 m.
        let cfg = Layer3Config()
        let sigma2_RSSI = 0.183 + S2
        let sigma_from_MLE    = 0.23025850929940457 * (5.0   / N) * sigma2_RSSI.squareRoot()
        let sigma_from_biased = 0.23025850929940457 * (3.822 / N) * sigma2_RSSI.squareRoot()

        let r = UncertaintyPropagation.compute(
            d_MLE: 5.0, n: N, kalmanCovariance: 0.183, sigma2_shadow: S2,
            carryModeRaw: 5, config: cfg)

        XCTAssertEqual(r.sigma_d_base, sigma_from_MLE, accuracy: 1e-6,
                        "σ_d must be computed from d̂_MLE, not bias-corrected d̂")
        // Verify the buggy value is measurably different (would be ~31% lower).
        XCTAssertNotEqual(r.sigma_d_base, sigma_from_biased, accuracy: 0.05)
    }

    // ── §14.6 Range gate ───────────────────────────────────────────────────────

    func test_14_6_RangeGate() {
        let cfg = Layer3Config()
        let r = QualityGates.apply(d_hat: 20.0, sigma_d_after_pose: 5.0,
                                    filterConverged: true, lastInnovation_dBm: 0.0,
                                    kalmanCovariance: 0.183, rMeas_dBm2: 4.0, config: cfg)
        XCTAssertTrue(r.quality.contains(.suppress))
        XCTAssertTrue(r.sigma_d_final.isInfinite)
    }

    // ── §14.7 Cold-start gate ──────────────────────────────────────────────────

    func test_14_7_ColdStartGate() {
        let cfg = Layer3Config()
        let baseS = 3.673
        let r = QualityGates.apply(d_hat: 5.0, sigma_d_after_pose: baseS,
                                    filterConverged: false, lastInnovation_dBm: 0.0,
                                    kalmanCovariance: 0.183, rMeas_dBm2: 4.0, config: cfg)
        XCTAssertTrue(r.quality.contains(.coldStart))
        XCTAssertEqual(r.sigma_d_final, baseS * 2.0, accuracy: 1e-9,
                        "Cold-start inflation = 2× base σ_d")
    }

    // ── §14.8 NLOS gate fires ──────────────────────────────────────────────────

    func test_14_8_NLOSGateFires() {
        let cfg = Layer3Config()
        // threshold = 3.0 × sqrt(0.183 + 4.0) ≈ 6.135 dBm; |10.0| > 6.135 → fires
        let r = QualityGates.apply(d_hat: 5.0, sigma_d_after_pose: 3.673,
                                    filterConverged: true, lastInnovation_dBm: 10.0,
                                    kalmanCovariance: 0.183, rMeas_dBm2: 4.0, config: cfg)
        XCTAssertTrue(r.quality.contains(.nlosSuspected))
        XCTAssertEqual(r.sigma_d_final, 3.673 * 3.0, accuracy: 1e-6,
                        "NLOS inflation = 3× input σ_d")
    }

    // ── §14.9 NLOS gate reads rMeas_dBm2 from the sample, not a constant ──────

    func test_14_9_NLOSReadsRMeasFromSample() {
        let cfg = Layer3Config()
        // rMeas = 9.0: threshold = 3.0 × sqrt(0.5 + 9.0) ≈ 9.247; |8.0| < threshold → NO fire
        let rNoFire = QualityGates.apply(d_hat: 5.0, sigma_d_after_pose: 3.0,
                                          filterConverged: true, lastInnovation_dBm: 8.0,
                                          kalmanCovariance: 0.5, rMeas_dBm2: 9.0, config: cfg)
        XCTAssertFalse(rNoFire.quality.contains(.nlosSuspected),
                        "With rMeas=9: threshold ≈ 9.25 > 8.0 → gate should NOT fire")

        // rMeas = 4.0: threshold = 3.0 × sqrt(0.5 + 4.0) ≈ 6.36; |8.0| > threshold → fires
        let rFire = QualityGates.apply(d_hat: 5.0, sigma_d_after_pose: 3.0,
                                        filterConverged: true, lastInnovation_dBm: 8.0,
                                        kalmanCovariance: 0.5, rMeas_dBm2: 4.0, config: cfg)
        XCTAssertTrue(rFire.quality.contains(.nlosSuspected),
                       "With rMeas=4: threshold ≈ 6.36 < 8.0 → gate should fire")
    }

    // ── §14.10 Negative innovation uses abs() ─────────────────────────────────

    func test_14_10_NegativeInnovation() {
        let cfg = Layer3Config()
        let r = QualityGates.apply(d_hat: 5.0, sigma_d_after_pose: 3.0,
                                    filterConverged: true, lastInnovation_dBm: -15.0,
                                    kalmanCovariance: 0.183, rMeas_dBm2: 4.0, config: cfg)
        XCTAssertTrue(r.quality.contains(.nlosSuspected), "abs() must be used for NLOS check")
    }

    // ── §14.11 Near-field clamp ────────────────────────────────────────────────

    func test_14_11_NearFieldClamp() {
        let cfg = Layer3Config()
        let r = QualityGates.apply(d_hat: 0.3, sigma_d_after_pose: 1.0,
                                    filterConverged: true, lastInnovation_dBm: 0.0,
                                    kalmanCovariance: 0.183, rMeas_dBm2: 4.0, config: cfg)
        XCTAssertTrue(r.quality.contains(.nearFieldClamped))
        XCTAssertEqual(r.d_final, 0.5, "Near-field clamp: d̂ = d_min = 0.5 m")
    }

    // ── §14.12 Multi-gate composition ─────────────────────────────────────────

    func test_14_12_MultiGateComposition() {
        let cfg = Layer3Config()
        // d = 12 m (below d_max 15), not converged, large innovation.
        let r = QualityGates.apply(d_hat: 12.0, sigma_d_after_pose: 2.0,
                                    filterConverged: false, lastInnovation_dBm: 20.0,
                                    kalmanCovariance: 0.183, rMeas_dBm2: 4.0, config: cfg)
        XCTAssertTrue(r.quality.contains(.coldStart))
        XCTAssertTrue(r.quality.contains(.nlosSuspected))
        XCTAssertFalse(r.quality.contains(.suppress))
        // cold_start × nlos = 2.0 × 3.0 = 6× base
        XCTAssertEqual(r.sigma_d_final, 2.0 * 2.0 * 3.0, accuracy: 1e-9)
    }

    // ── §14.13 Fallback hierarchy ──────────────────────────────────────────────

    func test_14_13_FallbackHierarchy() {
        let bundle = VenueBundle(
            venueDefaults: PathLossParams(n: 1.885, C0_dBm: -79.35, sigma2_shadow: 36),
            zones: ["z1": PathLossParams(n: 2.0, C0_dBm: -78.0, sigma2_shadow: 40)],
            beacons: [
                BeaconEntry(beaconId: "B_PER",   x_m: 0, y_m: 0, zone: nil,
                            n: 1.5, C0_dBm: -75.0, sigma2_shadow: 28.0, advertisingIntervalNominal_ns: nil),
                BeaconEntry(beaconId: "B_ZONE",  x_m: 1, y_m: 0, zone: "z1",
                            n: nil, C0_dBm: nil, sigma2_shadow: nil, advertisingIntervalNominal_ns: nil),
                BeaconEntry(beaconId: "B_VENUE", x_m: 2, y_m: 0, zone: nil,
                            n: nil, C0_dBm: nil, sigma2_shadow: nil, advertisingIntervalNominal_ns: nil),
            ]
        )
        let loader = VenueBundleLoader(bundle: bundle)
        XCTAssertEqual(loader.resolveParams(for: "B_PER").paramSource,   ResolvedParams.PER_BEACON)
        XCTAssertEqual(loader.resolveParams(for: "B_ZONE").paramSource,  ResolvedParams.ZONE_DEFAULT)
        XCTAssertEqual(loader.resolveParams(for: "B_VENUE").paramSource, ResolvedParams.VENUE_DEFAULT)
        let eng = loader.resolveParams(for: "MISSING")
        XCTAssertEqual(eng.paramSource, ResolvedParams.ENGINE_DEFAULT)
        XCTAssertEqual(eng.n, 1.885); XCTAssertEqual(eng.C0_dBm, -79.35); XCTAssertEqual(eng.sigma2_shadow, 36.0)
    }

    // ── §14.14 Schema pass-through fields ─────────────────────────────────────

    func test_14_14_SchemaPassThrough() {
        let (p, _) = makeProcessor()
        let s = l2sample(rssi: -79.35, covariance: 0.5, innovation: 1.5, rMeas: 6.0, converged: true)
        let o = process(s, processor: p)
        XCTAssertEqual(o.rMeas_dBm2, 6.0)
        XCTAssertFalse(o.medianPreFilterApplied)
        XCTAssertEqual(o.lastInnovation_dBm, 1.5)
        XCTAssertTrue(o.filterConverged)
    }

    // ── §14.15a Carry-mode telemetry: feature OFF, no state ───────────────────

    func test_14_15a_CarryModeTelemetryOffNoState() {
        let (p, _) = makeProcessor(poseOn: false)
        let o = process(l2sample(), processor: p)
        XCTAssertEqual(o.carryMode, 5)          // UNKNOWN
        XCTAssertEqual(o.poseInflationApplied, 1.0)
    }

    // ── §14.15b Carry-mode telemetry: feature OFF, fresh POCKET state ─────────

    func test_14_15b_CarryModeTelemetryOffFreshState() {
        let (p, _) = makeProcessor(poseOn: false)
        p.updateCarryMode(CarryModeStateSnapshot(
            carryModeRaw: 1, confidence: 0.9, timestamp_ns: 1_000_000_000))
        let o = process(l2sample(timestamp: 1_000_000_000), processor: p)
        XCTAssertEqual(o.carryMode, 1,            "POCKET reported for telemetry")
        XCTAssertEqual(o.poseInflationApplied, 1.0, "No inflation when feature is OFF")
    }

    // ── §14.16 Pose inflation applied [IMPROVEMENT 1] ─────────────────────────

    func test_14_16_PoseInflationPocket() {
        let cfg = Layer3Config(); cfg.poseInflationEnabled = true
        cfg.poseInflationTable[1] = 4.0   // POCKET

        // σ²_shadow_eff = 36 × 4 = 144; σ²_RSSI_eff = 0.183 + 144 = 144.183
        // σ_d = LN10_OVER_10 × (5 / 1.885) × sqrt(144.183)
        let sigma2_eff = 0.183 + S2 * 4.0
        let expected = 0.23025850929940457 * (5.0 / N) * sigma2_eff.squareRoot()

        let r = UncertaintyPropagation.compute(
            d_MLE: 5.0, n: N, kalmanCovariance: 0.183, sigma2_shadow: S2,
            carryModeRaw: 1, config: cfg)
        XCTAssertEqual(r.sigma_d_after_pose, expected, accuracy: 1e-6)
        XCTAssertEqual(r.poseInflationApplied, 4.0)
    }

    // ── §14.17 Stale carry-mode state treated as UNKNOWN ─────────────────────

    func test_14_17_StaleCarryModeIsUnknown() {
        let (p, cfg) = makeProcessor(poseOn: true)
        // Carry-mode state is 6 seconds old relative to the BLE sample.
        p.updateCarryMode(CarryModeStateSnapshot(carryModeRaw: 1, confidence: 0.9,
                                                  timestamp_ns: 0))
        let o = process(l2sample(timestamp: 6_000_000_000), processor: p)
        XCTAssertEqual(o.carryMode, 5, "Stale state: carryMode must be UNKNOWN")
        XCTAssertEqual(o.poseInflationApplied, cfg.poseInflationTable[5],
                        "Stale state: inflation = poseInflation[UNKNOWN] = 2.5")
    }

    // ── §14.18 Pose inflation + cold-start composition ────────────────────────

    func test_14_18_PoseInflationPlusColdStart() {
        let cfg = Layer3Config(); cfg.poseInflationEnabled = true
        cfg.poseInflationTable[1] = 4.0   // POCKET

        // σ_d_after_pose (from §14.16 logic)
        let sigma2_eff = 0.183 + S2 * 4.0
        let sigma_pose = 0.23025850929940457 * (5.0 / N) * sigma2_eff.squareRoot()

        // Cold-start doubles it
        let r = QualityGates.apply(d_hat: 5.0, sigma_d_after_pose: sigma_pose,
                                    filterConverged: false, lastInnovation_dBm: 0.0,
                                    kalmanCovariance: 0.183, rMeas_dBm2: 4.0, config: cfg)
        XCTAssertTrue(r.quality.contains(.coldStart))
        XCTAssertEqual(r.sigma_d_final, sigma_pose * 2.0, accuracy: 1e-6)
    }

    // ── §14.19 NaN-suppression field substitution ──────────────────────────────

    func test_14_19_NaNSuppression() {
        let (p, _) = makeProcessor()
        let nanSample = Layer2Output(
            beaconId: "B1", receiverDeviceId: "R1", timestamp_ns: 1_000_000_000,
            filteredRssi_dBm: .nan, kalmanRssi_dBm: .nan, kalmanCovariance: 0.183,
            lastInnovation_dBm: 0.0, rMeas_dBm2: 4.0, medianPreFilterApplied: false,
            filterConverged: true, rawSampleCount: 10, innovationSkewness_30s: 0.0)
        let o = process(nanSample, processor: p)

        XCTAssertTrue(o.quality.contains(.suppress))
        XCTAssertTrue(o.distance_m.isNaN,        "NaN input → distance_m = NaN")
        XCTAssertTrue(o.distanceSigma_m.isInfinite, "NaN input → distanceSigma_m = +∞")
        XCTAssertEqual(o.biasCorrectionFactor, 1.0)
        XCTAssertEqual(o.carryMode, 5)             // UNKNOWN
        XCTAssertEqual(o.poseInflationApplied, 1.0)
        // Stage 0 lookup still ran (beaconId is not NaN)
        XCTAssertEqual(o.pathLossExponent, N)
    }

    // ── §14.20 Remote-config retuning of pose inflation ───────────────────────

    func test_14_20_PoseInflationRetune() {
        let cfg = Layer3Config(); cfg.poseInflationEnabled = true
        cfg.poseInflationTable[1] = 4.0
        let p = Layer3Processor(config: cfg, venueBundle: makeLoader())

        p.updateCarryMode(CarryModeStateSnapshot(carryModeRaw: 1, confidence: 0.9,
                                                  timestamp_ns: 1_000_000_000))
        let o1 = process(l2sample(timestamp: 1_000_000_000), processor: p)
        XCTAssertEqual(o1.poseInflationApplied, 4.0)

        cfg.poseInflationTable[1] = 6.0   // retune mid-stream
        let o2 = process(l2sample(timestamp: 1_000_000_000), processor: p)
        XCTAssertEqual(o2.poseInflationApplied, 6.0,
                        "New inflation value must take effect on the very next sample")
    }
}
