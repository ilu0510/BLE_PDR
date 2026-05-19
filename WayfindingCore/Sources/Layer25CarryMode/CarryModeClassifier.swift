// CarryModeClassifier.swift — Layer 2.5
// Full 1 Hz pipeline orchestrator.
// Pipeline: IMU sample → Stage 0 (buffer) → Stage 1 (virtual sensors) →
//           Stage 2 (window) → Stage 3 (PCA, stub) → Stage 4 (concat, stub) →
//           Stage 5 (SVM, stub) → Stage 6 (class smoothing) → Stage 7 (emit).
//
// Lifecycle coupling with Layer 2 (§14.1): start/stop called by the app
// at the same time as Layer 2's lifecycle.

import Foundation
import Layer1Acquisition

public protocol CarryModeClassifierDelegate: AnyObject {
    func classifierDidUpdate(_ state: CarryModeState)
}

public final class CarryModeClassifier {
    private let config: Layer25Config
    private let model: ClassifierModel
    public weak var delegate: CarryModeClassifierDelegate?

    // ── Per-sample state ──────────────────────────────────────────────────────
    private var virtualState = VirtualSensorState()

    // Per-channel sample buffers (circular, capacity 100)
    private var channelBuffers: [[Double]]    // [12][≤100]
    private var timestampBuffer: [UInt64] = []     // [≤100]

    // Class smoothing buffer (Stage 6, §10): last 3 predictions.
    private var classSmoothingBuffer: [CarryMode] = []

    // Emission timer
    private var emissionTimer: Timer?
    private var lastEmission: CarryModeState = .coldStart

    // Queue for all classifier work.
    private let queue = DispatchQueue(label: "com.wayfinding.layer25", qos: .userInteractive)

    public init(config: Layer25Config = .shared) {
        self.config = config
        self.model = ClassifierModel()
        self.channelBuffers = Array(repeating: [], count: config.numChannels)
    }

    // ── Lifecycle ─────────────────────────────────────────────────────────────

    public func start() {
        queue.async { [weak self] in
            guard let self else { return }
            self.scheduleEmissionTimer()
        }
    }

    public func stop() {
        queue.async { [weak self] in
            self?.emissionTimer?.invalidate()
            self?.emissionTimer = nil
        }
    }

    // ── IMU sample ingestion (Stage 0 + Stage 1) ─────────────────────────────

    /// Called by Layer 1 IMU acquisition at 50 Hz.
    public func ingestIMU(sample: Layer1IMUSample) {
        queue.async { [weak self] in
            self?.processIMUSample(sample)
        }
    }

    private func processIMUSample(_ sample: Layer1IMUSample) {
        // Stage 1: compute 12-channel virtual sensor sample.
        let vs = VirtualSensors.update(
            ax: sample.ax, ay: sample.ay, az: sample.az,
            state: virtualState
        )

        // Stage 0: push into per-channel circular buffers (capacity 100).
        let channels = vs.allChannels
        for (i, val) in channels.enumerated() {
            if channelBuffers[i].count >= config.bufferCapacity {
                channelBuffers[i].removeFirst()
            }
            channelBuffers[i].append(val)
        }
        if timestampBuffer.count >= config.bufferCapacity {
            timestampBuffer.removeFirst()
        }
        timestampBuffer.append(sample.timestamp_ns)
    }

    // ── 1 Hz emission (Stage 7) ───────────────────────────────────────────────

    private func scheduleEmissionTimer() {
        emissionTimer?.invalidate()
        // Timer fires on main run loop; dispatch work to our queue.
        let timer = Timer.scheduledTimer(withTimeInterval: config.hopInterval_s,
                                          repeats: true) { [weak self] _ in
            self?.queue.async { self?.runClassificationCycle() }
        }
        RunLoop.main.add(timer, forMode: .common)
        emissionTimer = timer
    }

    private func runClassificationCycle() {
        let prediction = classifyCurrentWindow()
        let now = monotonicNanoseconds()

        // Stage 6: class smoothing (3-second majority filter, §10).
        let smoothed = smoothClass(prediction.predictedClass)

        let state = CarryModeState(
            carryMode: smoothed,
            confidence: prediction.confidence,
            timestamp_ns: now,
            sampleCount: UInt8(min(255, timestampBuffer.count)),
            modelVersion: model.isLoaded ? "carrymode_v1.0.0" : "none"
        )
        lastEmission = state
        delegate?.classifierDidUpdate(state)
    }

    /// Stages 2–5: window extraction → PCA → concatenate → SVM inference.
    private func classifyCurrentWindow() -> InferenceResult {
        // Stage 2: window check and extraction (§6).
        guard let window = WindowExtractor.extract(
            channelBuffers: channelBuffers,
            timestamps: timestampBuffer,
            config: config
        ) else {
            // Insufficient samples (§6.1) → UNKNOWN.
            return InferenceResult(predictedClass: .unknown, confidence: 0.0)
        }

        // Stage 3: PCA (stub — returns sequences unchanged as feature vector)
        // TODO (v1.1): apply 12 × (5×100) PCA matrices from model artifact.
        // For now, we flatten the sequences to a 60-dim vector using the first
        // 5 samples of each channel (placeholder; real PCA required for accuracy).
        var featureVector = [Double](repeating: 0.0, count: config.featureVectorDim)
        for (c, seq) in window.sequences.enumerated() {
            for k in 0..<config.pcaDimsPerChannel {
                let idx = c * config.pcaDimsPerChannel + k
                featureVector[idx] = k < seq.count ? seq[k] : 0.0
            }
        }

        // Stage 4: concatenation is implicit in the above.
        // Stage 5: SVM inference (model always returns UNKNOWN at v1).
        return model.infer(featureVector: featureVector, config: config)
    }

    /// Stage 6: majority filter over last 3 predictions (§10).
    private func smoothClass(_ predicted: CarryMode) -> CarryMode {
        if classSmoothingBuffer.count >= config.classSmoothingWindow {
            classSmoothingBuffer.removeFirst()
        }
        classSmoothingBuffer.append(predicted)

        // Count occurrences.
        var counts: [CarryMode: Int] = [:]
        for c in classSmoothingBuffer { counts[c, default: 0] += 1 }

        if let majority = counts.first(where: { $0.value >= 2 })?.key {
            return majority
        }
        return predicted  // all 3 different → trust most recent (§10)
    }
}

