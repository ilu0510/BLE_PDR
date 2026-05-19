// Layer2Tests.swift
// Verbatim test vectors from Layer-2-signal-processing.md §11.
// If any vector fails, the implementation is wrong — not the vector.

import XCTest
import Layer1Acquisition
@testable import Layer2RSSI

final class Layer2Tests: XCTestCase {

    // ── Test helpers ──────────────────────────────────────────────────────────

    private func makeConfig(medianOn: Bool = false,
                             qProc: Double = 0.008,
                             rMeas: Double = 4.0,
                             alpha: Double = 0.85) -> Layer2Config {
        let cfg = Layer2Config()
        cfg.medianPreFilterEnabled = medianOn
        cfg.Q_proc = qProc
        cfg.R_meas = rMeas
        cfg.alpha = alpha
        return cfg
    }

    private func makeProcessor(medianOn: Bool = false,
                                qProc: Double = 0.008,
                                rMeas: Double = 4.0,
                                alpha: Double = 0.85) -> (Layer2Processor, Layer2Config) {
        let cfg = makeConfig(medianOn: medianOn, qProc: qProc, rMeas: rMeas, alpha: alpha)
        return (Layer2Processor(config: cfg), cfg)
    }

    /// Synchronous delegate that collects outputs on the calling thread.
    private final class OutputCollector: Layer2Delegate {
        var outputs: [Layer2Output] = []
        func layer2(_ processor: Layer2Processor, didProduce output: Layer2Output) {
            outputs.append(output)
        }
    }

    /// Run a sequence of (rssi, timestamp_ns) samples through a processor and
    /// return the resulting outputs. Replaces the processor's delegate for this call.
    @discardableResult
    private func run(samples: [(Double, UInt64)],
                     processor: Layer2Processor,
                     beaconId: String = "B1",
                     receiverDeviceId: String = "R1") -> [Layer2Output] {
        let collector = OutputCollector()
        processor.delegate = collector
        for (rssi, ts) in samples {
            let s = Layer1BLESample(beaconId: beaconId, receiverDeviceId: receiverDeviceId,
                                    rssi_dBm: rssi, timestamp_ns: ts)
            processor.process(sample: s)
        }
        return collector.outputs
    }

    // ── §11.1 Single sample (initialisation) ──────────────────────────────────

    func test_11_1_SingleSample() {
        let (p, _) = makeProcessor()
        let outs = run(samples: [(-68.0, 1_000_000_000)], processor: p)
        XCTAssertEqual(outs.count, 1)
        let o = outs[0]
        XCTAssertEqual(o.filteredRssi_dBm, -68.0)
        XCTAssertEqual(o.kalmanRssi_dBm, -68.0)
        XCTAssertEqual(o.kalmanCovariance, 1.0)
        XCTAssertEqual(o.lastInnovation_dBm, 0.0)
        XCTAssertEqual(o.rawSampleCount, 1)
        XCTAssertFalse(o.filterConverged)          // sampleCount < 5
        XCTAssertFalse(o.medianPreFilterApplied)   // flag off by default
    }

    // ── §11.2 Two samples, identical RSSI, no median ──────────────────────────

    func test_11_2_TwoIdenticalSamples() {
        let (p, _) = makeProcessor()
        let outs = run(samples: [(-68.0, 0), (-68.0, 275_000_000)], processor: p)
        let o = outs[1]
        // P_minus = 1.0 + 0.008 * 1 = 1.008
        let P_minus = 1.008
        let K = P_minus / (P_minus + 4.0)   // ≈ 0.20128
        // innovation = 0 → x_hat unchanged
        XCTAssertEqual(o.kalmanRssi_dBm, -68.0, accuracy: 1e-9)
        XCTAssertEqual(o.kalmanCovariance, (1.0 - K) * P_minus, accuracy: 1e-9)
        XCTAssertEqual(o.lastInnovation_dBm, 0.0)
    }

    // ── §11.3 Two samples, different RSSI, no median ──────────────────────────

    func test_11_3_TwoDifferentSamples() {
        let (p, _) = makeProcessor()
        let outs = run(samples: [(-68.0, 0), (-71.3, 275_000_000)], processor: p)
        let o = outs[1]
        let P_minus = 1.008
        let K = P_minus / (P_minus + 4.0)
        let nu = -71.3 - (-68.0)   // = -3.3
        XCTAssertEqual(o.lastInnovation_dBm, nu, accuracy: 1e-9)
        XCTAssertEqual(o.kalmanRssi_dBm, -68.0 + K * nu, accuracy: 1e-6)
        XCTAssertEqual(o.kalmanCovariance, (1.0 - K) * P_minus, accuracy: 1e-9)
    }

    // ── §11.4 Long gap with cap ────────────────────────────────────────────────

    func test_11_4_LongGapWithCap() {
        let (p, _) = makeProcessor()
        let outs = run(samples: [(-68.0, 0), (-68.0, 60_000_000_000)], processor: p)
        let o = outs[1]
        // elapsed = 60e9 ns; interval = 275e6 → raw ≈ 218.18, rounded = 218, capped at 60
        let P_minus = 1.0 + 0.008 * 60.0   // = 1.48
        let K = P_minus / (P_minus + 4.0)  // ≈ 0.27007
        XCTAssertEqual(K, 1.48 / 5.48, accuracy: 1e-6)
        XCTAssertEqual(o.kalmanCovariance, (1.0 - K) * P_minus, accuracy: 1e-6)
    }

    // ── §11.5 Steady-state convergence ────────────────────────────────────────

    func test_11_5_SteadyStateConvergence() {
        let (p, _) = makeProcessor()
        var samples: [(Double, UInt64)] = []
        for i in 0..<1000 { samples.append((-68.0, UInt64(i) * 275_000_000)) }
        let outs = run(samples: samples, processor: p)
        let Q = 0.008, R = 4.0
        let P_inf = (Q + (Q*Q + 4*Q*R).squareRoot()) / 2.0   // ≈ 0.18299
        let finalP = outs.last!.kalmanCovariance
        XCTAssertEqual(finalP, P_inf, accuracy: P_inf * 0.05,
                        "P should be within ±5% of P_infinity at steady state")
        XCTAssertTrue(outs.last!.filterConverged)
    }

    // ── §11.6 Convergence flag — sample count guard ───────────────────────────

    func test_11_6_ConvergenceSampleCountGuard() {
        let (p, _) = makeProcessor()
        var samples: [(Double, UInt64)] = []
        for i in 0..<4 { samples.append((-68.0, UInt64(i) * 275_000_000)) }
        let outs = run(samples: samples, processor: p)
        XCTAssertEqual(outs.count, 4)
        for o in outs {
            XCTAssertFalse(o.filterConverged, "sampleCount < 5: filterConverged must be false")
        }
    }

    // ── §11.7 Convergence flag — recovery after gap ───────────────────────────

    func test_11_7_ConvergenceRecoveryAfterGap() {
        let (p, _) = makeProcessor()

        // 50 samples to reach steady state (warm-up — discard outputs)
        var warmUp: [(Double, UInt64)] = []
        for i in 0..<50 { warmUp.append((-68.0, UInt64(i) * 275_000_000)) }
        let warmOuts = run(samples: warmUp, processor: p)
        XCTAssertTrue(warmOuts.last!.filterConverged, "Should converge before gap")

        // One sample with a 16-second gap: n_intervals capped at 60
        // P_minus ≈ P_ss + 60·Q_proc ≈ 0.183 + 0.48 = 0.663 → above threshold → not converged
        let gapTs: UInt64 = 50 * 275_000_000 + 16_000_000_000
        let afterGap = run(samples: [(-68.0, gapTs)], processor: p)
        XCTAssertFalse(afterGap.last!.filterConverged,
                        "Immediately after gap: P inflated, must not be converged")

        // ~10 more samples to reconverge
        var recovery: [(Double, UInt64)] = []
        for i in 1...15 { recovery.append((-68.0, gapTs + UInt64(i) * 275_000_000)) }
        let recovOuts = run(samples: recovery, processor: p)
        XCTAssertTrue(recovOuts.last!.filterConverged,
                       "Should reconverge after ~10 more samples")
    }

    // ── §11.8 Median pre-filter — single spike rejection ─────────────────────

    func test_11_8_MedianSpikeRejection() {
        let (p, _) = makeProcessor(medianOn: true)
        let outs = run(samples: [(-68.0, 0), (-69.0, 275_000_000), (-50.0, 550_000_000)], processor: p)
        let o = outs[2]
        XCTAssertTrue(o.medianPreFilterApplied)
        // sorted([-68, -69, -50])[1] = -68; spike at -50 rejected
        XCTAssertLessThan(abs(o.kalmanRssi_dBm - (-68.0)), 1.5,
                           "Spike at -50 should be rejected; Kalman should stay near -68")
    }

    // ── §11.9 Median pre-filter — two-in-a-row outliers (documented limitation)

    func test_11_9_MedianTwoOutliers() {
        let (p, _) = makeProcessor(medianOn: true)
        let outs = run(samples: [(-67.0, 0), (-85.0, 275_000_000), (-84.0, 550_000_000)], processor: p)
        let o = outs[2]
        XCTAssertTrue(o.medianPreFilterApplied)
        // sorted([-67, -85, -84])[1] = -84; two outliers form fake consensus — documented behaviour
        XCTAssertLessThan(o.kalmanRssi_dBm, -75.0,
                           "Two consecutive outliers: median picks one (expected behaviour)")
    }

    // ── §11.10 Schema field correctness ──────────────────────────────────────

    func test_11_10_SchemaFieldCorrectness() {
        let cfg = Layer2Config(); cfg.R_meas = 7.5
        let p = Layer2Processor(config: cfg)
        let outs = run(samples: [(-68.0, 0), (-70.0, 275_000_000)], processor: p)
        let o = outs[1]
        XCTAssertEqual(o.rMeas_dBm2, 7.5, "rMeas_dBm2 must equal the current R_meas")
        XCTAssertFalse(o.medianPreFilterApplied)
    }

    // ── §11.11 Remote-config retuning — convergence flag tracking ─────────────

    func test_11_11_RemoteConfigRetune() {
        let cfg = Layer2Config()
        let p = Layer2Processor(config: cfg)
        var warmUp: [(Double, UInt64)] = []
        for i in 0..<50 { warmUp.append((-68.0, UInt64(i) * 275_000_000)) }
        run(samples: warmUp, processor: p)   // establish steady state

        cfg.R_meas = 9.0   // retune mid-stream
        let outs = run(samples: [(-68.0, 50 * 275_000_000)], processor: p)
        XCTAssertEqual(outs[0].rMeas_dBm2, 9.0,
                        "rMeas_dBm2 must reflect the new R_meas immediately")
    }

    // ── §11.12 Remote-config retuning — Kalman uses new values immediately ────

    func test_11_12_KalmanUsesNewValuesImmediately() {
        let cfg = Layer2Config()
        let p = Layer2Processor(config: cfg)
        run(samples: [(-68.0, 0)], processor: p)   // initialise

        cfg.Q_proc = 0.1   // change Q before second sample
        let outs = run(samples: [(-68.0, 275_000_000)], processor: p)
        // P_minus = 1.0 + 0.1 * 1 = 1.1; K = 1.1 / 5.1
        let expectedK = 1.1 / 5.1
        let expectedP = (1.0 - expectedK) * 1.1
        XCTAssertEqual(outs[0].kalmanCovariance, expectedP, accuracy: 1e-9,
                        "Kalman must use new Q_proc immediately on next sample")
    }

    // ── §11.13 Stage 2 — IIR initialisation ──────────────────────────────────

    func test_11_13_IIRInitialisation() {
        let (p, _) = makeProcessor()
        let outs = run(samples: [(-68.0, 0), (-69.0, 275_000_000)], processor: p)
        XCTAssertEqual(outs[0].filteredRssi_dBm, -68.0,
                        "First sample: y = x_hat (IIR initialisation)")
        // After sample 2: y = 0.85 * x_hat_2 + 0.15 * (-68.0)
        let K = 1.008 / 5.008
        let x_hat_2 = -68.0 + K * (-1.0)
        let y_expected = 0.85 * x_hat_2 + 0.15 * (-68.0)
        XCTAssertEqual(outs[1].filteredRssi_dBm, y_expected, accuracy: 1e-9)
    }

    // ── §11.14 Stage 2 — IIR steady tracking ─────────────────────────────────

    func test_11_14_IIRSteadyTracking() {
        let (p, _) = makeProcessor()
        var samples: [(Double, UInt64)] = []
        for i in 0..<100 { samples.append((-68.0, UInt64(i) * 275_000_000)) }
        let outs = run(samples: samples, processor: p)
        XCTAssertEqual(outs[0].filteredRssi_dBm, -68.0)
        // When x_hat is constant, y = alpha*(-68) + (1-alpha)*(-68) = -68
        for o in outs { XCTAssertEqual(o.filteredRssi_dBm, -68.0, accuracy: 1e-9) }
    }

    // ── §11.15 Per-beacon isolation ────────────────────────────────────────────

    func test_11_15_PerBeaconIsolation() {
        let (p, _) = makeProcessor()
        let collector = OutputCollector()
        p.delegate = collector

        let samples = [
            Layer1BLESample(beaconId: "A", receiverDeviceId: "R", rssi_dBm: -60, timestamp_ns: 0),
            Layer1BLESample(beaconId: "B", receiverDeviceId: "R", rssi_dBm: -80, timestamp_ns: 0),
            Layer1BLESample(beaconId: "A", receiverDeviceId: "R", rssi_dBm: -61, timestamp_ns: 275_000_000),
            Layer1BLESample(beaconId: "B", receiverDeviceId: "R", rssi_dBm: -81, timestamp_ns: 275_000_000),
        ]
        for s in samples { p.process(sample: s) }

        let aOuts = collector.outputs.filter { $0.beaconId == "A" }
        let bOuts = collector.outputs.filter { $0.beaconId == "B" }
        XCTAssertEqual(aOuts.count, 2); XCTAssertEqual(bOuts.count, 2)
        // Initialisation values must be independent.
        XCTAssertEqual(aOuts[0].kalmanRssi_dBm, -60.0)
        XCTAssertEqual(bOuts[0].kalmanRssi_dBm, -80.0)
        XCTAssertEqual(aOuts[1].rawSampleCount, 2)
        XCTAssertEqual(bOuts[1].rawSampleCount, 2)
    }

    // ── §11.16 Cold start parity (no median) ──────────────────────────────────

    func test_11_16_ColdStartParityNoMedian() {
        let (p, _) = makeProcessor(medianOn: false)
        var samples: [(Double, UInt64)] = []
        for i in 0..<1000 { samples.append((-68.0, UInt64(i) * 275_000_000)) }
        let outs = run(samples: samples, processor: p)
        XCTAssertTrue(outs.allSatisfy { !$0.medianPreFilterApplied })
    }

    // ── §11.17 Innovation skewness — warm-up ──────────────────────────────────

    func test_11_17_InnovationSkewnessWarmUp() {
        let (p, _) = makeProcessor()
        let samples: [(Double, UInt64)] = [
            (-68.0, 0), (-69.0, 275_000_000), (-70.0, 550_000_000), (-71.0, 825_000_000)
        ]
        let outs = run(samples: samples, processor: p)
        // count < 5 → skewness = 0.0 for all 4
        for o in outs { XCTAssertEqual(o.innovationSkewness_30s, 0.0) }
    }

    // ── §11.18 Innovation skewness — symmetric distribution ──────────────────

    func test_11_18_InnovationSkewnessSymmetric() {
        let (p, _) = makeProcessor()
        // Alternating RSSI produces approximately symmetric innovations.
        var samples: [(Double, UInt64)] = [(-68.0, 0)]
        for i in 0..<29 {
            let rssi: Double = (i % 2 == 0) ? -66.0 : -70.0
            samples.append((rssi, UInt64(i + 1) * 275_000_000))
        }
        let outs = run(samples: samples, processor: p)
        XCTAssertEqual(outs.last!.innovationSkewness_30s, 0.0, accuracy: 0.1)
    }

    // ── §11.19 Innovation skewness — negatively skewed ────────────────────────

    func test_11_19_InnovationSkewnessNegative() {
        // Mostly small positive, occasional large negative → negative skew.
        let (p, _) = makeProcessor()
        var samples: [(Double, UInt64)] = [(-68.0, 0)]
        for i in 0..<29 {
            // First 25 are +0.5 above baseline, last 4 are -8 (large negative)
            let rssi: Double = (i < 25) ? -67.5 : -76.0
            samples.append((rssi, UInt64(i + 1) * 275_000_000))
        }
        let outs = run(samples: samples, processor: p)
        XCTAssertLessThan(outs.last!.innovationSkewness_30s, -0.5,
                           "Mostly small positive + large negative tail → negative skewness")
    }

    // ── §11.20 Innovation skewness — degenerate stddev ────────────────────────

    func test_11_20_InnovationSkewnessDegenerate() {
        let (p, _) = makeProcessor()
        // Constant RSSI → all innovations = 0 → stddev < 1e-9 → skewness = 0.0
        var samples: [(Double, UInt64)] = []
        for i in 0..<35 { samples.append((-68.0, UInt64(i) * 275_000_000)) }
        let outs = run(samples: samples, processor: p)
        XCTAssertEqual(outs.last!.innovationSkewness_30s, 0.0,
                        "All-zero innovations: stddev ≈ 0 → skewness = 0.0 (degenerate guard)")
    }
}
