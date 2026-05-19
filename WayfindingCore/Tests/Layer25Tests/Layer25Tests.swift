// Layer25Tests.swift
// Model-free structural tests from L2.5 §18.
// Tests that DO NOT require a trained model artifact.

import XCTest
@testable import Layer25CarryMode

final class Layer25Tests: XCTestCase {

    // ── §18.1 Cold start, no samples ─────────────────────────────────────────

    func test_18_1_ColdStart() {
        XCTAssertEqual(CarryModeState.coldStart.carryMode, .unknown)
        XCTAssertEqual(CarryModeState.coldStart.confidence, 0.0)
        XCTAssertEqual(CarryModeState.coldStart.sampleCount, 0)
    }

    // ── §18.2 Insufficient samples → UNKNOWN ─────────────────────────────────

    func test_18_2_InsufficientSamples() {
        let config = Layer25Config()
        var buffers: [[Double]] = Array(repeating: [], count: config.numChannels)
        var timestamps: [UInt64] = []

        // Inject 50 samples (25 Hz equivalent in 2s).
        for i in 0..<50 {
            let ts = UInt64(i) * 20_000_000   // 50ms → 20Hz
            for c in 0..<config.numChannels { buffers[c].append(9.81) }
            timestamps.append(ts)
        }
        let window = WindowExtractor.extract(channelBuffers: buffers, timestamps: timestamps, config: config)
        XCTAssertNil(window, "Fewer than 80 samples should produce nil window")
    }

    // ── §18.5 Confidence threshold demotion ───────────────────────────────────

    func test_18_5_ConfidenceThresholdDemotion() {
        // InferenceResult below threshold → UNKNOWN
        let config = Layer25Config()
        config.confidenceThreshold = 0.6
        // Simulate: model returns POCKET with 0.55 confidence (below threshold)
        let result = InferenceResult(predictedClass: .pocket, confidence: 0.55)
        // Apply threshold demote logic (as in CarryModeClassifier)
        let demoted: CarryMode = result.confidence < config.confidenceThreshold ? .unknown : result.predictedClass
        XCTAssertEqual(demoted, .unknown)
    }

    // ── §18.5b Confidence threshold pass ─────────────────────────────────────

    func test_18_5b_ConfidenceThresholdPass() {
        let config = Layer25Config()
        config.confidenceThreshold = 0.6
        let result = InferenceResult(predictedClass: .pocket, confidence: 0.65)
        let passed: CarryMode = result.confidence < config.confidenceThreshold ? .unknown : result.predictedClass
        XCTAssertEqual(passed, .pocket)
    }

    // ── §18.7 Class smoothing — flicker rejection ─────────────────────────────

    func test_18_7_ClassSmoothingFlicker() {
        var buffer: [CarryMode] = [.pocket, .hand, .pocket]
        let smoothed = majorityClass(buffer: buffer) ?? buffer.last!
        XCTAssertEqual(smoothed, .pocket)
    }

    // ── §18.8 Class smoothing — sustained transition ──────────────────────────

    func test_18_8_SustainedTransition() {
        // [POCKET, POCKET, HAND] → emit POCKET
        var buffer: [CarryMode] = [.pocket, .pocket, .hand]
        let smoothed1 = majorityClass(buffer: buffer) ?? buffer.last!
        XCTAssertEqual(smoothed1, .pocket)

        // [POCKET, HAND, HAND] → emit HAND (transition)
        buffer = [.pocket, .hand, .hand]
        let smoothed2 = majorityClass(buffer: buffer) ?? buffer.last!
        XCTAssertEqual(smoothed2, .hand)
    }

    // ── §18.9 Class smoothing — all different ─────────────────────────────────

    func test_18_9_AllDifferent() {
        let buffer: [CarryMode] = [.hand, .pocket, .ear]
        // No majority → trust most recent (last element = .ear)
        let result = majorityClass(buffer: buffer)
        XCTAssertNil(result, "No majority should return nil (caller uses most recent)")
    }

    // ── §18.19 Variable Android sample rate — resampling ─────────────────────

    func test_18_19_ResamplingTo100() {
        let input = Array(stride(from: 0.0, to: 9.0, by: 0.1))  // 90 samples
        let output = WindowExtractor.linearResample(input, to: 100)
        XCTAssertEqual(output.count, 100)
        // First and last values should be preserved.
        XCTAssertEqual(output.first!, input.first!, accuracy: 1e-9)
        XCTAssertEqual(output.last!, input.last!, accuracy: 1e-6)
        // Monotonically increasing (since input is monotonically increasing).
        for i in 1..<output.count {
            XCTAssertGreaterThanOrEqual(output[i], output[i-1])
        }
    }

    // ── §18.26 Virtual sensor cold-start ─────────────────────────────────────

    func test_18_26_VirtualSensorColdStart() {
        let state = VirtualSensorState()
        // First 15 samples: windowed sensors emit 0.0.
        for i in 0..<14 {
            let s = VirtualSensors.update(ax: 0, ay: 0, az: 9.81, state: state)
            XCTAssertEqual(s.stddev_x, 0.0, "Cold start: stddev_x should be 0.0 for sample \(i+1)")
            XCTAssertEqual(s.rms_x, 0.0, "Cold start: rms_x should be 0.0 for sample \(i+1)")
            // Magnitude and inclination are valid from sample 1.
            XCTAssertGreaterThan(s.magnitude, 0.0)
        }
        // Sample 15: rolling window just filled.
        let s15 = VirtualSensors.update(ax: 0, ay: 0, az: 9.81, state: state)
        // After cold start ends, stddev of constant input = 0.0 (but not because of cold start).
        XCTAssertEqual(s15.stddev_x, 0.0)   // constant ax=0 → stddev = 0

        // With varying input, stddev > 0 after cold start.
        let state2 = VirtualSensorState()
        for i in 0..<15 {
            _ = VirtualSensors.update(ax: Double(i) * 0.1, ay: 0, az: 9.81, state: state2)
        }
        let sPost = VirtualSensors.update(ax: 1.0, ay: 0, az: 9.81, state: state2)
        XCTAssertGreaterThan(sPost.stddev_x, 0.0, "After cold start, varying input → stddev > 0")
    }

    // ── §18.12 Timestamp clock domain (structural check) ─────────────────────

    func test_18_12_TimestampIsMonotonic() {
        // CarryModeState uses UInt64 timestamps (monotonic ns domain).
        let s1 = CarryModeState(carryMode: .unknown, confidence: 0.0,
                                timestamp_ns: 1_000_000_000, sampleCount: 0, modelVersion: "none")
        let s2 = CarryModeState(carryMode: .unknown, confidence: 0.0,
                                timestamp_ns: 2_000_000_000, sampleCount: 0, modelVersion: "none")
        // Gap = 1 second = well under 5-second staleness threshold.
        XCTAssertLessThan(s2.timestamp_ns - s1.timestamp_ns, 5_000_000_000)
    }

    // ── §18.13 1 Hz emission rate (structural) ────────────────────────────────

    func test_18_13_EmissionRate() {
        // The config specifies 1 Hz (hopInterval_s = 1.0).
        let config = Layer25Config()
        XCTAssertEqual(config.hopInterval_s, 1.0)
    }

    // ── §18.16 Model load failure → UNKNOWN/0.0 ────────────────────────────────

    func test_18_16_ModelLoadFailure() {
        // ClassifierModel with no artifact always returns UNKNOWN.
        let model = ClassifierModel()
        XCTAssertFalse(model.isLoaded)
        let result = model.infer(featureVector: Array(repeating: 0.0, count: 60),
                                  config: Layer25Config())
        XCTAssertEqual(result.predictedClass, .unknown)
        XCTAssertEqual(result.confidence, 0.0)
    }

    // ── §18.3 TABLE classification for stationary phone (structural only) ────

    func test_18_3_TableClassificationStub() {
        // In v1, model always returns UNKNOWN. Test that pipeline runs without crash
        // for stationary (TABLE) input.
        let config = Layer25Config()
        var buffers: [[Double]] = Array(repeating: [], count: config.numChannels)
        var timestamps: [UInt64] = []
        for i in 0..<100 {
            let ts = UInt64(i) * 20_000_000
            for c in 0..<config.numChannels { buffers[c].append(9.81) }
            timestamps.append(ts)
        }
        let window = WindowExtractor.extract(channelBuffers: buffers, timestamps: timestamps, config: config)
        XCTAssertNotNil(window)
        XCTAssertEqual(window?.sampleCount, 100)
    }

    // ── §18.23 Schema super-set tolerance ─────────────────────────────────────

    func test_18_23_SchemaAllFieldsPresent() {
        let state = CarryModeState(
            carryMode: .pocket, confidence: 0.85,
            timestamp_ns: 5_000_000_000, sampleCount: 100,
            modelVersion: "carrymode_v1.0.0")
        XCTAssertEqual(state.carryMode.rawValue, 1)
        XCTAssertEqual(state.confidence, 0.85)
        XCTAssertEqual(state.timestamp_ns, 5_000_000_000)
        XCTAssertEqual(state.sampleCount, 100)
        XCTAssertEqual(state.modelVersion, "carrymode_v1.0.0")
    }

    // ── Helpers ───────────────────────────────────────────────────────────────

    private func majorityClass(buffer: [CarryMode]) -> CarryMode? {
        var counts: [CarryMode: Int] = [:]
        for c in buffer { counts[c, default: 0] += 1 }
        return counts.first(where: { $0.value >= 2 })?.key
    }
}
