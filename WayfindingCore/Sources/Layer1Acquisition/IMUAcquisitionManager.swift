// IMUAcquisitionManager.swift — Layer 1
// CoreMotion 50 Hz accelerometer. CMDeviceMotion.timestamp is already
// seconds-since-boot (same domain as mach_absolute_time), so conversion
// is a straight multiply by 1e9 — no clock anchor needed here.

#if canImport(CoreMotion)
import Foundation
import CoreMotion

public protocol IMUAcquisitionDelegate: AnyObject {
    func imuAcquisition(_ manager: IMUAcquisitionManager, didReceive sample: Layer1IMUSample)
}

public final class IMUAcquisitionManager {
    private let motionManager = CMMotionManager()
    public weak var delegate: IMUAcquisitionDelegate?
    public let queue: OperationQueue

    public init(queue: OperationQueue = OperationQueue()) {
        self.queue = queue
        self.queue.name = "com.wayfinding.imu"
        self.queue.maxConcurrentOperationCount = 1
    }

    public func start() {
        guard motionManager.isDeviceMotionAvailable else {
            print("[Layer1] DeviceMotion not available")
            return
        }
        motionManager.deviceMotionUpdateInterval = 1.0 / 50.0  // 50 Hz per L2.5 §4.1
        motionManager.startDeviceMotionUpdates(to: queue) { [weak self] motion, error in
            guard let self, let motion else { return }
            let ns = ClockAnchor.coreMotionTimestampToMonotonicNs(motion.timestamp)
            let g = motion.gravity
            let ua = motion.userAcceleration
            // CMDeviceMotion gives gravity and userAcceleration separately;
            // Layer 2.5 wants raw total acceleration (including gravity) in m/s².
            let ax = (g.x + ua.x) * 9.81
            let ay = (g.y + ua.y) * 9.81
            let az = (g.z + ua.z) * 9.81
            let sample = Layer1IMUSample(ax: ax, ay: ay, az: az, timestamp_ns: ns)
            self.delegate?.imuAcquisition(self, didReceive: sample)
        }
    }

    public func stop() {
        motionManager.stopDeviceMotionUpdates()
    }
}
#endif
