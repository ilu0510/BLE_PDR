// Layer1Types.swift — Layer 1 public types emitted to Layer 2 / Layer 2.5.

import Foundation

/// A single BLE RSSI sample from Layer 1, with monotonic timestamp.
public struct Layer1BLESample: Sendable {
    public let beaconId: String          // "<uuid>-<major>-<minor>"
    public let receiverDeviceId: String  // UIDevice identifierForVendor
    public let rssi_dBm: Double          // raw RSSI (negative dBm)
    public let timestamp_ns: UInt64      // monotonic boot-relative ns

    public init(beaconId: String, receiverDeviceId: String,
                rssi_dBm: Double, timestamp_ns: UInt64) {
        self.beaconId = beaconId
        self.receiverDeviceId = receiverDeviceId
        self.rssi_dBm = rssi_dBm
        self.timestamp_ns = timestamp_ns
    }
}

/// A single IMU accelerometer sample from Layer 1, with monotonic timestamp.
public struct Layer1IMUSample: Sendable {
    public let ax: Double          // m/s², including gravity
    public let ay: Double
    public let az: Double
    public let timestamp_ns: UInt64  // monotonic boot-relative ns

    public init(ax: Double, ay: Double, az: Double, timestamp_ns: UInt64) {
        self.ax = ax; self.ay = ay; self.az = az
        self.timestamp_ns = timestamp_ns
    }
}
