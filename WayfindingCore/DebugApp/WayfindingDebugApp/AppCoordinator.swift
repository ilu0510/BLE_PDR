// AppCoordinator.swift — Wires Layer 1 → 2 → 2.5 → 3 → 4a.

import Foundation
import Layer1Acquisition
import Layer2RSSI
import Layer3Ranging
import Layer25CarryMode
import Layer4aTrilateration
import VenueBundle
#if canImport(CoreLocation)
import CoreLocation
#endif
#if canImport(UIKit)
import UIKit
#endif

final class AppCoordinator {

    var onBeaconUpdate: (([BeaconRow]) -> Void)?
    var onPositionUpdate: (((x: Double, y: Double, cxx: Double, cxy: Double, cyy: Double)?) -> Void)?
    var onCarryModeUpdate: ((String, Double) -> Void)?

    private let layer2Config = Layer2Config()
    private let layer3Config = Layer3Config()
    private let layer25Config = Layer25Config()

    private lazy var layer2 = Layer2Processor(config: layer2Config)
    private lazy var venueLoader: VenueBundleLoader = {
        guard let url = Bundle.main.url(forResource: "SampleVenueBundle", withExtension: "json") else {
            // Fallback: in-memory minimal bundle.
            let b = VenueBundle(
                venueDefaults: PathLossParams(n: 1.885, C0_dBm: -79.35, sigma2_shadow: 36.0),
                zones: nil, beacons: [])
            return VenueBundleLoader(bundle: b)
        }
        return (try? VenueBundleLoader(jsonURL: url)) ?? VenueBundleLoader(bundle:
            VenueBundle(venueDefaults: PathLossParams(n: 1.885, C0_dBm: -79.35, sigma2_shadow: 36.0),
                        zones: nil, beacons: []))
    }()

    private lazy var layer3 = Layer3Processor(config: layer3Config, venueBundle: venueLoader)
    private lazy var layer25 = CarryModeClassifier(config: layer25Config)
    private lazy var layer4a = InverseVarianceCentroid()

    // BLE and IMU managers (iOS-only).
#if canImport(CoreLocation)
    private var bleManager: BLEAcquisitionManager?
#endif
#if canImport(CoreMotion)
    private var imuManager: IMUAcquisitionManager?
#endif

    private let receiverDeviceId: String = {
#if canImport(UIKit)
        return UIDevice.current.identifierForVendor?.uuidString ?? "simulator"
#else
        return "simulator"
#endif
    }()

    // Latest Layer 3 outputs per beacon for Layer 4a.
    private var latestLayer3: [String: (output: Layer3Output, x: Double, y: Double)] = [:]
    private let outputLock = NSLock()

    func start() {
        // Wire Layer 2 → Layer 3.
        layer2.delegate = self
        layer3.delegate = self
        layer25.delegate = self

        layer25.start()

#if canImport(CoreLocation)
        let beaconUUIDs = venueLoader.bundle.beacons.compactMap { b -> UUID? in
            // Extract UUID from beaconId format "<uuid>-<major>-<minor>"
            let parts = b.beaconId.split(separator: "-", maxSplits: 5)
            if parts.count >= 5 {
                let uuidStr = parts[0..<5].joined(separator: "-")
                return UUID(uuidString: uuidStr)
            }
            return nil
        }
        bleManager = BLEAcquisitionManager(
            beaconUUIDs: Array(Set(beaconUUIDs)),
            receiverDeviceId: receiverDeviceId)
        bleManager?.delegate = self
        bleManager?.start()
#endif

#if canImport(CoreMotion)
        imuManager = IMUAcquisitionManager()
        imuManager?.delegate = self
        imuManager?.start()
#endif
    }

    func stop() {
#if canImport(CoreLocation)
        bleManager?.stop()
#endif
#if canImport(CoreMotion)
        imuManager?.stop()
#endif
        layer25.stop()
    }

    private func updateLayer4a() {
        outputLock.lock()
        let snapshot = Array(latestLayer3.values)
        outputLock.unlock()

        let rangings = snapshot.map { item in
            BeaconRanging(ranging: item.output, beaconX_m: item.x, beaconY_m: item.y)
        }
        let estimate = layer4a.estimate(from: rangings)
        onPositionUpdate?(estimate.map { e in (x: e.x_m, y: e.y_m, cxx: e.covarianceXX, cxy: e.covarianceXY, cyy: e.covarianceYY) })

        let rows = snapshot.map { item -> BeaconRow in
            let o = item.output
            return BeaconRow(
                id: o.beaconId,
                rawRssi_dBm: o.rssiSourceUsed_dBm,
                kalmanRssi_dBm: o.rssiSourceUsed_dBm,
                kalmanCovariance: o.rssiVariance_dBm2,
                filterConverged: o.filterConverged,
                distance_m: o.distance_m,
                distanceSigma_m: o.distanceSigma_m,
                qualityString: decodeQuality(o.quality.rawValue),
                paramSourceString: paramSourceString(o.paramSource),
                x_m: item.x, y_m: item.y,
                timestamp: Date()
            )
        }
        onBeaconUpdate?(rows)
    }
}

// ── Layer 2 delegate ──────────────────────────────────────────────────────────

extension AppCoordinator: Layer2Delegate {
    func layer2(_ processor: Layer2Processor, didProduce output: Layer2Output) {
        layer3.process(sample: output)
    }
}

// ── Layer 3 delegate ──────────────────────────────────────────────────────────

extension AppCoordinator: Layer3Delegate {
    func layer3(_ processor: Layer3Processor, didProduce output: Layer3Output) {
        let pos = venueLoader.beaconPosition(for: output.beaconId)
        outputLock.lock()
        latestLayer3[output.beaconId] = (output: output, x: pos?.x ?? 0, y: pos?.y ?? 0)
        outputLock.unlock()
        updateLayer4a()
    }
}

// ── Layer 2.5 delegate ────────────────────────────────────────────────────────

extension AppCoordinator: CarryModeClassifierDelegate {
    func classifierDidUpdate(_ state: CarryModeState) {
        layer3.updateCarryMode(CarryModeStateSnapshot(
            carryModeRaw: state.carryMode.rawValue,
            confidence: state.confidence,
            timestamp_ns: state.timestamp_ns))
        onCarryModeUpdate?(state.carryMode.displayName, state.confidence)
    }
}

// ── BLE delegate ──────────────────────────────────────────────────────────────

#if canImport(CoreLocation)
extension AppCoordinator: BLEAcquisitionDelegate {
    func bleAcquisition(_ manager: BLEAcquisitionManager, didReceive sample: Layer1BLESample) {
        layer2.process(sample: sample)
    }
}
#endif

// ── IMU delegate ──────────────────────────────────────────────────────────────

#if canImport(CoreMotion)
extension AppCoordinator: IMUAcquisitionDelegate {
    func imuAcquisition(_ manager: IMUAcquisitionManager, didReceive sample: Layer1IMUSample) {
        layer25.ingestIMU(sample: sample)
    }
}
#endif
