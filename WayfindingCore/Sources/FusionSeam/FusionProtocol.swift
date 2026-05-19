// FusionProtocol.swift — FusionSeam
// Future Layer 5 EKF/particle-filter fusion interface.
//
// Layer 5 is responsible for:
//   - PREDICTION STEP: consuming MotionModel step displacements.
//   - MEASUREMENT UPDATE STEP: consuming Layer 4a PositionEstimate (or individual
//     Layer 3 outputs directly) as ranging measurements.
//   - LEVEL-2 χ² INNOVATION GATE: per Hou et al. (2016) Eq. 29, as the second
//     level of the two-level outlier rejection scheme. Layer 3's NLOS gate is
//     level-1 (per-beacon); Layer 5's χ² gate is level-2 (joint multi-beacon
//     innovation vector). The two are complementary.
//     Reference: Hou, Yang, Li, Qi & El-Sheimy (2016) —
//     layer-3/papers/Hou, Yang, Li, Qi & El-Sheimy (2016).pdf
//   - Publishing a fused (x, y, heading, covariance) estimate.
//
// TODO: implement when Layer 5 is scoped (v3 candidate).

import Foundation
import Layer4aTrilateration

/// Fused position + heading output from Layer 5 (future).
public struct FusedState: Sendable {
    public let x_m: Double
    public let y_m: Double
    public let heading_rad: Double
    public let covariance_3x3: [Double]   // 3×3 flattened (x, y, heading)
    public let timestamp_ns: UInt64
}

/// Protocol for future Layer 5 sensor fusion.
public protocol Fusion: AnyObject {
    /// Receive a ranging measurement update from Layer 4a.
    func measurementUpdate(position: PositionEstimate)

    /// Receive a prediction step from the MotionModel (PDR branch).
    func predictionStep(displacement: StepDisplacement)

    /// Most recent fused state.
    var fusedState: FusedState? { get }
}
