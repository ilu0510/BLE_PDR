// VenueBundleModel.swift — Layer 0 stand-in.
// JSON-decodable venue bundle. Schema documented in README.

import Foundation

/// Top-level venue bundle (loaded once from JSON).
public struct VenueBundle: Codable, Sendable {
    public let venueDefaults: PathLossParams
    public let zones: [String: PathLossParams]?
    public let beacons: [BeaconEntry]

    public init(venueDefaults: PathLossParams,
                zones: [String: PathLossParams]?,
                beacons: [BeaconEntry]) {
        self.venueDefaults = venueDefaults
        self.zones = zones
        self.beacons = beacons
    }
}

/// Path-loss parameter triple. All fields optional for partial overrides.
public struct PathLossParams: Codable, Sendable {
    public let n: Double?
    public let C0_dBm: Double?
    public let sigma2_shadow: Double?

    public init(n: Double?, C0_dBm: Double?, sigma2_shadow: Double?) {
        self.n = n; self.C0_dBm = C0_dBm; self.sigma2_shadow = sigma2_shadow
    }
}

/// One entry in the beacons array.
public struct BeaconEntry: Codable, Sendable {
    public let beaconId: String
    public let x_m: Double
    public let y_m: Double
    public let zone: String?
    public let n: Double?
    public let C0_dBm: Double?
    public let sigma2_shadow: Double?
    public let advertisingIntervalNominal_ns: UInt64?

    public init(beaconId: String, x_m: Double, y_m: Double, zone: String?,
                n: Double?, C0_dBm: Double?, sigma2_shadow: Double?,
                advertisingIntervalNominal_ns: UInt64?) {
        self.beaconId = beaconId; self.x_m = x_m; self.y_m = y_m
        self.zone = zone; self.n = n; self.C0_dBm = C0_dBm
        self.sigma2_shadow = sigma2_shadow
        self.advertisingIntervalNominal_ns = advertisingIntervalNominal_ns
    }
}

/// Resolved parameter triple after fallback hierarchy, with source level.
public struct ResolvedParams: Sendable {
    public let n: Double
    public let C0_dBm: Double
    public let sigma2_shadow: Double
    public let paramSource: UInt8   // encoding per L3 §5.2.1

    // paramSource encoding (locked per L3 §5.2.1):
    public static let PER_BEACON:   UInt8 = 0
    public static let ZONE_DEFAULT: UInt8 = 1
    public static let VENUE_DEFAULT: UInt8 = 2
    public static let ENGINE_DEFAULT: UInt8 = 3

    public init(n: Double, C0_dBm: Double, sigma2_shadow: Double, paramSource: UInt8) {
        self.n = n; self.C0_dBm = C0_dBm; self.sigma2_shadow = sigma2_shadow
        self.paramSource = paramSource
    }
}
