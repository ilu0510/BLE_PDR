// InverseVarianceCentroid.swift — Layer 4a v0 PLACEHOLDER
//
// v0 placeholder — to be replaced by nonlinear least-squares multilateration
// and then subsumed by Layer 5 fusion.
//
// Algorithm: inverse-variance weighted centroid.
// For each beacon with non-suppressed, finite σ_d:
//   weight w_i = 1 / σ_d_i²
//   position = Σ(w_i · beacon_xy_i) / Σ w_i
//   covariance ≈ weighted sample covariance of beacon positions
//
// This honours L3's inverse-variance philosophy (§8.6).
// DO NOT add a σ_d cap or auto-reject — §8.6 explicitly forbids it.
//
// TODO: replace with nonlinear least-squares (Gauss-Newton or Levenberg-Marquardt)
//       multilateration over the distance constraints.
// TODO: that implementation will be subsumed by Layer 5 EKF, which uses
//       position as measurement update and IMU/PDR as prediction model.

import Foundation

public final class InverseVarianceCentroid: PositionEstimator {
    public init() {}

    public func estimate(from rangings: [BeaconRanging]) -> PositionEstimate? {
        // Filter to usable measurements: SUPPRESS bit clear, σ_d finite.
        let usable = rangings.filter {
            !$0.ranging.quality.contains(.suppress) &&
            $0.ranging.distanceSigma_m.isFinite &&
            $0.ranging.distanceSigma_m > 0
        }
        guard !usable.isEmpty else { return nil }

        let latestTimestamp = usable.map(\.ranging.timestamp_ns).max() ?? 0

        // Compute weights w_i = 1 / σ_d_i²
        let weights = usable.map { 1.0 / ($0.ranging.distanceSigma_m * $0.ranging.distanceSigma_m) }
        let totalWeight = weights.reduce(0.0, +)
        guard totalWeight > 0 else { return nil }

        // Weighted centroid.
        var xBar = 0.0; var yBar = 0.0
        for (r, w) in zip(usable, weights) {
            xBar += w * r.beaconX_m
            yBar += w * r.beaconY_m
        }
        xBar /= totalWeight; yBar /= totalWeight

        // Approximate covariance from weighted spread of beacon positions.
        var cxx = 0.0; var cxy = 0.0; var cyy = 0.0
        for (r, w) in zip(usable, weights) {
            let dx = r.beaconX_m - xBar
            let dy = r.beaconY_m - yBar
            cxx += w * dx * dx
            cxy += w * dx * dy
            cyy += w * dy * dy
        }
        cxx /= totalWeight; cxy /= totalWeight; cyy /= totalWeight

        return PositionEstimate(
            x_m: xBar, y_m: yBar,
            covarianceXX: cxx, covarianceXY: cxy, covarianceYY: cyy,
            timestamp_ns: latestTimestamp,
            contributingBeaconCount: usable.count
        )
    }
}
