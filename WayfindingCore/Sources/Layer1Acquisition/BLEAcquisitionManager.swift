// BLEAcquisitionManager.swift — Layer 1
// CoreLocation iBeacon ranging. Converts CLBeacon wall-clock timestamps
// to monotonic ns at this boundary (resolution of L2.5 §4.2 / L3 §3.2.1).
//
// iOS-only: requires NSBluetoothAlwaysUsageDescription + NSLocationAlwaysAndWhenInUseUsageDescription
// in Info.plist, and "bluetooth-central" background mode.

#if canImport(CoreLocation)
import Foundation
import CoreLocation

public protocol BLEAcquisitionDelegate: AnyObject {
    func bleAcquisition(_ manager: BLEAcquisitionManager, didReceive sample: Layer1BLESample)
}

public final class BLEAcquisitionManager: NSObject {
    private let locationManager = CLLocationManager()
    private let receiverDeviceId: String
    private var clockAnchor: ClockAnchor = .capture()
    private let monitoredUUIDs: [UUID]

    public weak var delegate: BLEAcquisitionDelegate?

    /// Queue on which delegate callbacks are delivered.
    public let queue: DispatchQueue

    public init(beaconUUIDs: [UUID],
                receiverDeviceId: String,
                queue: DispatchQueue = DispatchQueue(label: "com.wayfinding.ble")) {
        self.monitoredUUIDs = beaconUUIDs
        self.receiverDeviceId = receiverDeviceId
        self.queue = queue
        super.init()
        locationManager.delegate = self
    }

    public func start() {
        clockAnchor = .capture()  // Refresh anchor on (re)start.
        locationManager.requestAlwaysAuthorization()
        for uuid in monitoredUUIDs {
            let region = CLBeaconRegion(uuid: uuid, identifier: uuid.uuidString)
            region.notifyOnEntry = true
            region.notifyOnExit = true
            locationManager.startRangingBeacons(satisfying: region.beaconIdentityConstraint)
            locationManager.startMonitoring(for: region)
        }
    }

    public func stop() {
        for uuid in monitoredUUIDs {
            let region = CLBeaconRegion(uuid: uuid, identifier: uuid.uuidString)
            locationManager.stopRangingBeacons(satisfying: region.beaconIdentityConstraint)
            locationManager.stopMonitoring(for: region)
        }
    }

    /// Refresh the clock anchor after a suspend/resume cycle.
    public func refreshClockAnchor() {
        clockAnchor = .capture()
    }
}

extension BLEAcquisitionManager: CLLocationManagerDelegate {
    public func locationManager(_ manager: CLLocationManager,
                                 didRange beacons: [CLBeacon],
                                 satisfying constraint: CLBeaconIdentityConstraint) {
        let anchor = clockAnchor
        let rxId = receiverDeviceId
        let del = delegate

        queue.async {
            for beacon in beacons {
                guard beacon.rssi != 0 else { continue }  // 0 = no signal
                let beaconId = "\(beacon.uuid.uuidString)-\(beacon.major)-\(beacon.minor)"
                let monoNs = anchor.toMonotonicNs(wallClockDate: beacon.timestamp)
                let sample = Layer1BLESample(
                    beaconId: beaconId,
                    receiverDeviceId: rxId,
                    rssi_dBm: Double(beacon.rssi),
                    timestamp_ns: monoNs
                )
                del?.bleAcquisition(self, didReceive: sample)
            }
        }
    }

    public func locationManager(_ manager: CLLocationManager,
                                 didFailWithError error: Error) {
        // In production: emit a telemetry alarm. For v1 debug builds, print.
        print("[Layer1] CLLocationManager error: \(error)")
    }

    public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            start()
        default:
            break
        }
    }
}
#endif
