// WindowExtractor.swift — Layer 2.5, Stage 2 (§6)
// Extracts 2-second windows from the per-channel sample buffer.
// Resamples to exactly 100 samples via linear interpolation (§6.2).

import Foundation

struct ExtractedWindow {
    let sequences: [[Double]]    // [numChannels][100]
    let windowStart_ns: UInt64
    let windowEnd_ns: UInt64
    let sampleCount: Int         // actual raw count before resampling
}

enum WindowExtractor {
    /// Extract a window from the circular sample buffer.
    /// Returns nil if fewer than 80 samples are available (§6.1).
    static func extract(
        channelBuffers: [[Double]],      // [numChannels][N] — raw per-channel samples
        timestamps: [UInt64],            // timestamps corresponding to samples
        config: Layer25Config
    ) -> ExtractedWindow? {
        let actualCount = timestamps.count
        guard actualCount >= config.minSamplesPerWindow else { return nil }

        let targetCount = config.samplesPerWindow  // 100

        var sequences: [[Double]] = []
        for channelSamples in channelBuffers {
            if channelSamples.count == targetCount {
                sequences.append(channelSamples)
            } else {
                sequences.append(linearResample(channelSamples, to: targetCount))
            }
        }

        return ExtractedWindow(
            sequences: sequences,
            windowStart_ns: timestamps.first ?? 0,
            windowEnd_ns: timestamps.last ?? 0,
            sampleCount: actualCount
        )
    }

    /// Linear interpolation to resample `input` to `targetLength` samples (§6.2).
    /// Do NOT zero-pad — use interpolation to preserve statistical properties.
    static func linearResample(_ input: [Double], to targetLength: Int) -> [Double] {
        guard input.count >= 2 else {
            return Array(repeating: input.first ?? 0.0, count: targetLength)
        }
        if input.count == targetLength { return input }

        var output = [Double](repeating: 0.0, count: targetLength)
        let scale = Double(input.count - 1) / Double(targetLength - 1)

        for i in 0..<targetLength {
            let srcPos = Double(i) * scale
            let lo = Int(srcPos)
            let hi = min(lo + 1, input.count - 1)
            let frac = srcPos - Double(lo)
            output[i] = input[lo] * (1.0 - frac) + input[hi] * frac
        }
        return output
    }
}
