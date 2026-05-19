// DebugViewModel.swift — Aggregates all layer outputs for the debug UI.

import SwiftUI
import Combine
import Foundation

// ── Per-beacon display row ─────────────────────────────────────────────────────

struct BeaconRow: Identifiable {
    let id: String    // beaconId
    var rawRssi_dBm: Double
    var kalmanRssi_dBm: Double
    var kalmanCovariance: Double
    var filterConverged: Bool
    var distance_m: Double
    var distanceSigma_m: Double
    var qualityString: String
    var paramSourceString: String
    var x_m: Double
    var y_m: Double
    var timestamp: Date

    var qualityColor: Color {
        if qualityString.contains("SUPPRESS") { return .red }
        if qualityString.contains("NLOS") { return .orange }
        if qualityString.contains("COLD") { return .yellow }
        return .green
    }
}

// ── Main observable view model ─────────────────────────────────────────────────

@MainActor
final class DebugViewModel: ObservableObject {
    @Published var beaconRows: [BeaconRow] = []
    @Published var positionEstimate: (x: Double, y: Double, cxx: Double, cxy: Double, cyy: Double)?
    @Published var carryModeText: String = "shadow mode, no model"
    @Published var carryModeConfidence: Double = 0.0
    @Published var isFrozen: Bool = false
    @Published var telemetryJSON: String = "{}"

    private var frozenRows: [BeaconRow] = []
    private var frozenPosition: (x: Double, y: Double, cxx: Double, cxy: Double, cyy: Double)?

    // Pipeline components — created by AppCoordinator but accessed here for display.
    // In production, inject via init. For simplicity, DebugViewModel is the coordinator.

    private let coordinator: AppCoordinator

    init() {
        coordinator = AppCoordinator()
        coordinator.onBeaconUpdate = { [weak self] rows in
            Task { @MainActor in
                guard let self, !self.isFrozen else { return }
                self.beaconRows = rows
                self.telemetryJSON = self.buildTelemetryJSON(rows)
            }
        }
        coordinator.onPositionUpdate = { [weak self] pos in
            Task { @MainActor in
                guard let self, !self.isFrozen else { return }
                self.positionEstimate = pos
            }
        }
        coordinator.onCarryModeUpdate = { [weak self] mode, conf in
            Task { @MainActor in
                self?.carryModeText = "shadow mode, no model — \(mode) (\(String(format: "%.2f", conf)))"
                self?.carryModeConfidence = conf
            }
        }
        coordinator.start()
    }

    func toggleFreeze() {
        if isFrozen {
            isFrozen = false
        } else {
            frozenRows = beaconRows
            frozenPosition = positionEstimate
            isFrozen = true
        }
    }

    var displayRows: [BeaconRow] { isFrozen ? frozenRows : beaconRows }
    var displayPosition: (x: Double, y: Double, cxx: Double, cxy: Double, cyy: Double)? {
        isFrozen ? frozenPosition : positionEstimate
    }

    func copyTelemetry() {
#if canImport(UIKit)
        UIPasteboard.general.string = telemetryJSON
#endif
    }

    private func buildTelemetryJSON(_ rows: [BeaconRow]) -> String {
        let items = rows.map { r -> String in
            """
            {"id":"\(r.id)","rssi":\(r.rawRssi_dBm),"kalman":\(r.kalmanRssi_dBm),"cov":\(r.kalmanCovariance),"dist":\(r.distance_m),"sigma":\(r.distanceSigma_m),"quality":"\(r.qualityString)"}
            """
        }
        return "[\(items.joined(separator: ","))]"
    }
}

// ── Quality bitmask decoder ────────────────────────────────────────────────────

func decodeQuality(_ raw: UInt32) -> String {
    var parts: [String] = []
    if raw & (1 << 0) != 0 { parts.append("COLD_START") }
    if raw & (1 << 1) != 0 { parts.append("NLOS") }
    if raw & (1 << 2) != 0 { parts.append("NEAR_FIELD") }
    if raw & (1 << 3) != 0 { parts.append("SUPPRESS") }
    return parts.isEmpty ? "OK" : parts.joined(separator: "|")
}

func paramSourceString(_ raw: UInt8) -> String {
    switch raw {
    case 0: return "PER_BEACON"
    case 1: return "ZONE"
    case 2: return "VENUE"
    default: return "ENGINE"
    }
}
