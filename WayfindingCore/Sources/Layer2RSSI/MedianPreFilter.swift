// MedianPreFilter.swift — Layer 2, Stage 0 (§3)
// Median-of-3 pre-filter, feature-flagged (default OFF).

import Foundation

enum MedianPreFilter {
    /// Process one raw RSSI sample through the median pre-filter.
    /// Mutates `buffer` (the per-beacon medianBuffer, max size 3).
    /// Returns (z_k, medianPreFilterApplied).
    static func process(
        z_raw: Double,
        buffer: inout [Double],
        enabled: Bool
    ) -> (z_k: Double, applied: Bool) {
        guard enabled else {
            return (z_raw, false)
        }
        // Push onto FIFO ring buffer, max 3.
        if buffer.count >= 3 {
            buffer.removeFirst()
        }
        buffer.append(z_raw)

        if buffer.count == 3 {
            let sorted = buffer.sorted()
            return (sorted[1], true)     // middle of 3 sorted values
        } else {
            // Warm-up: pass through for samples 1 and 2.
            return (z_raw, false)
        }
    }
}
