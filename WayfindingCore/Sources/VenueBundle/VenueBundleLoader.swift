// VenueBundleLoader.swift — Layer 0 stand-in.
// Loads the JSON venue bundle and provides parameter lookup per L3 §5.2.

import Foundation

/// Engine defaults (§5.3, §12). Used as the final fallback.
private let ENGINE_N:           Double = 1.885
private let ENGINE_C0:          Double = -79.35
private let ENGINE_SIGMA2:      Double = 36.0

public final class VenueBundleLoader {
    public let bundle: VenueBundle
    private let beaconMap: [String: BeaconEntry]     // keyed on beaconId

    public init(bundle: VenueBundle) {
        self.bundle = bundle
        var map: [String: BeaconEntry] = [:]
        for b in bundle.beacons { map[b.beaconId] = b }
        self.beaconMap = map
    }

    /// Load from a JSON file URL.
    public convenience init(jsonURL url: URL) throws {
        let data = try Data(contentsOf: url)
        let bundle = try JSONDecoder().decode(VenueBundle.self, from: data)
        self.init(bundle: bundle)
    }

    /// Resolve path-loss parameters for `beaconId` using the 4-level fallback hierarchy
    /// (PER_BEACON → ZONE_DEFAULT → VENUE_DEFAULT → ENGINE_DEFAULT) per L3 §5.2.
    public func resolveParams(for beaconId: String) -> ResolvedParams {
        // Level 0: PER_BEACON
        if let entry = beaconMap[beaconId],
           let n = entry.n, let c0 = entry.C0_dBm, let s2 = entry.sigma2_shadow {
            return validated(n: n, c0: c0, s2: s2, source: ResolvedParams.PER_BEACON)
        }

        // Level 1: ZONE_DEFAULT (look up entry's zone, then zones dict)
        if let entry = beaconMap[beaconId],
           let zoneId = entry.zone,
           let zoneParams = bundle.zones?[zoneId] {
            if let n = zoneParams.n, let c0 = zoneParams.C0_dBm, let s2 = zoneParams.sigma2_shadow {
                return validated(n: n, c0: c0, s2: s2, source: ResolvedParams.ZONE_DEFAULT)
            }
        }

        // Level 2: VENUE_DEFAULT
        let vd = bundle.venueDefaults
        if let n = vd.n, let c0 = vd.C0_dBm, let s2 = vd.sigma2_shadow {
            return validated(n: n, c0: c0, s2: s2, source: ResolvedParams.VENUE_DEFAULT)
        }

        // Level 3: ENGINE_DEFAULT
        return ResolvedParams(n: ENGINE_N, C0_dBm: ENGINE_C0,
                              sigma2_shadow: ENGINE_SIGMA2, paramSource: ResolvedParams.ENGINE_DEFAULT)
    }

    /// Return beacon (x, y) coordinates, or nil if beacon not in registry.
    public func beaconPosition(for beaconId: String) -> (x: Double, y: Double)? {
        guard let e = beaconMap[beaconId] else { return nil }
        return (e.x_m, e.y_m)
    }

    /// Return per-beacon advertising interval (Tier 1 metadata), or nil.
    public func advertisingIntervalNominal_ns(for beaconId: String) -> UInt64? {
        return beaconMap[beaconId]?.advertisingIntervalNominal_ns
    }

    // Validate params, flooring bad values to engine defaults (§5.4).
    private func validated(n: Double, c0: Double, s2: Double, source: UInt8) -> ResolvedParams {
        var nV = n; var c0V = c0; var s2V = s2
        if nV < 1.0 || nV > 4.0 { nV = ENGINE_N }
        if s2V <= 0.0            { s2V = ENGINE_SIGMA2 }
        return ResolvedParams(n: nV, C0_dBm: c0V, sigma2_shadow: s2V, paramSource: source)
    }
}
