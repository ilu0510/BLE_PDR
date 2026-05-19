// CarryModeTypes.swift — Layer 2.5 public types.
// CarryMode enum values are locked per L2.5 §12.1.

import Foundation

/// Carry-mode enum. Raw values locked per L2.5 §12.1. Do NOT renumber.
public enum CarryMode: UInt8, Sendable, CaseIterable {
    case hand    = 0   // phone held in hand
    case pocket  = 1   // phone in trouser/jacket pocket
    case ear     = 2   // phone held to ear
    case swing   = 3   // phone in hand, arm swinging
    case table   = 4   // phone resting on flat surface
    case unknown = 5   // below confidence threshold, sensor unavailable, cold start

    public var displayName: String {
        switch self {
        case .hand:    return "HAND"
        case .pocket:  return "POCKET"
        case .ear:     return "EAR"
        case .swing:   return "SWING"
        case .table:   return "TABLE"
        case .unknown: return "UNKNOWN"
        }
    }
}

/// Output payload from Layer 2.5, emitted at 1 Hz. Schema append-only per §12.2.
public struct CarryModeState: Sendable {
    public let carryMode: CarryMode
    public let confidence: Double      // 0.0..1.0
    public let timestamp_ns: UInt64    // monotonic ns (clock domain per §4.2 / ARCHITECTURE_NOTES §1)
    public let sampleCount: UInt8      // IMU samples in window (0 during cold start)
    public let modelVersion: String    // e.g. "carrymode_v1.0.0_bootstrap"

    public static let coldStart = CarryModeState(
        carryMode: .unknown, confidence: 0.0,
        timestamp_ns: 0, sampleCount: 0, modelVersion: "none")

    public init(carryMode: CarryMode, confidence: Double, timestamp_ns: UInt64,
                sampleCount: UInt8, modelVersion: String) {
        self.carryMode = carryMode; self.confidence = confidence
        self.timestamp_ns = timestamp_ns; self.sampleCount = sampleCount
        self.modelVersion = modelVersion
    }

}

// CarryModeStateSnapshot (the lightweight cross-thread struct consumed by Layer 3)
// is defined in Layer3Ranging/Layer3Processor.swift to avoid a circular dependency:
// Layer25CarryMode → Layer3Ranging would form a cycle since Layer3Ranging already
// depends on Layer25CarryMode transitively. AppCoordinator bridges the two by
// constructing a CarryModeStateSnapshot from CarryModeState.carryMode.rawValue.
