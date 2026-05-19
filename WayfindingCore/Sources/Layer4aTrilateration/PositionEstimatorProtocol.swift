// PositionEstimatorProtocol.swift — Layer 4a
// Protocol for position estimation from a set of Layer 3 ranging outputs.
// The v0 implementation is InverseVarianceCentroid.
// The correct Layer 4a implementation is nonlinear least-squares multilateration,
// which is then subsumed by Layer 5 EKF/particle-filter fusion.

import Foundation
import Layer3Ranging
import VenueBundle

/// Input to the position estimator: a ranging result paired with the known
/// beacon position from the venue bundle.
public struct BeaconRanging: Sendable {
    public let ranging: Layer3Output
    public let beaconX_m: Double
    public let beaconY_m: Double

    public init(ranging: Layer3Output, beaconX_m: Double, beaconY_m: Double) {
        self.ranging = ranging
        self.beaconX_m = beaconX_m
        self.beaconY_m = beaconY_m
    }
}

/// 2D position estimate with approximate 2×2 covariance.
public struct PositionEstimate: Sendable {
    public let x_m: Double
    public let y_m: Double
    /// 2×2 covariance matrix stored as (xx, xy, yy). yx == xy.
    public let covarianceXX: Double
    public let covarianceXY: Double
    public let covarianceYY: Double
    public let timestamp_ns: UInt64
    public let contributingBeaconCount: Int

    public init(x_m: Double, y_m: Double,
                covarianceXX: Double, covarianceXY: Double, covarianceYY: Double,
                timestamp_ns: UInt64, contributingBeaconCount: Int) {
        self.x_m = x_m; self.y_m = y_m
        self.covarianceXX = covarianceXX; self.covarianceXY = covarianceXY
        self.covarianceYY = covarianceYY
        self.timestamp_ns = timestamp_ns
        self.contributingBeaconCount = contributingBeaconCount
    }
}

/// Protocol for Layer 4a position estimators.
public protocol PositionEstimator: AnyObject {
    /// Compute a position estimate from a set of current ranging outputs.
    /// Returns nil if no usable ranging data is available.
    func estimate(from rangings: [BeaconRanging]) -> PositionEstimate?
}
