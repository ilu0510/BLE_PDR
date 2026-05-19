// MotionModelProtocol.swift — FusionSeam
// Future PDR (Pedestrian Dead Reckoning) branch interface.
//
// This is the SIBLING of the BLE arm (Layers 1–4a), NOT an extension of Layer 3.
// It receives the same Layer 1 IMU stream and independently produces a
// relative displacement prediction for Layer 5 fusion.
//
// When implemented (v3 candidate per L2.5 §22):
//   - Consume Layer 1 IMUSample stream at 50 Hz.
//   - Produce step events using Weinberg step-length model.
//   - Derive heading from CMAttitude / CoreMotion attitude.
//   - Emit (Δx, Δy, heading, covariance) per step.
//   - This is where the existing yaw/pitch/roll CoreMotion attitude work
//     (the throwaway prototype in index.html) and step detection will live.
//
// Layer 5 consumes this as the PREDICTION STEP of an EKF/particle filter,
// and uses Layer 4a ranging as the MEASUREMENT UPDATE STEP.
//
// TODO: implement when PDR branch is scoped (v3).

import Foundation

/// Relative displacement prediction from one step (future PDR output).
public struct StepDisplacement: Sendable {
    public let delta_x_m: Double
    public let delta_y_m: Double
    public let heading_rad: Double        // compass-relative heading
    public let covariance_2x2: (Double, Double, Double)  // (xx, xy, yy)
    public let timestamp_ns: UInt64
}

/// Protocol for the future PDR motion model (Layer 5 prediction input).
public protocol MotionModel: AnyObject {
    /// Called at 50 Hz with each IMU sample.
    func ingestIMU(ax: Double, ay: Double, az: Double, timestamp_ns: UInt64)

    /// Delegate receives step events when detected.
    var delegate: MotionModelDelegate? { get set }
}

public protocol MotionModelDelegate: AnyObject {
    func motionModel(_ model: any MotionModel, didDetectStep displacement: StepDisplacement)
}
