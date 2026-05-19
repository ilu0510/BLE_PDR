// BeaconTableView.swift — Per-beacon data table.

import SwiftUI

struct BeaconTableView: View {
    let rows: [BeaconRow]

    var body: some View {
        if rows.isEmpty {
            VStack {
                Spacer()
                Text("No beacons detected")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else {
            List(rows) { row in
                BeaconRowView(row: row)
                    .listRowBackground(Color(.systemGray6))
            }
            .listStyle(.plain)
        }
    }
}

struct BeaconRowView: View {
    let row: BeaconRow

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(shortId(row.id))
                    .font(.system(.caption, design: .monospaced))
                    .bold()
                    .foregroundColor(.primary)
                Spacer()
                Text(row.qualityString)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(row.qualityColor)
            }
            HStack {
                label("RSSI", value: String(format: "%.1f dBm", row.rawRssi_dBm))
                label("Kalman", value: String(format: "%.2f", row.kalmanRssi_dBm))
                label("Cov", value: String(format: "%.4f", row.kalmanCovariance))
                label("Cvgd", value: row.filterConverged ? "✓" : "✗")
            }
            HStack {
                label("Dist", value: String(format: "%.2f m", row.distance_m))
                label("σ", value: String(format: "%.2f m", row.distanceSigma_m))
                label("Src", value: row.paramSourceString)
                label("Pos", value: String(format: "(%.1f,%.1f)", row.x_m, row.y_m))
            }
        }
        .padding(.vertical, 2)
    }

    private func label(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 8, design: .monospaced))
                .foregroundColor(.secondary)
            Text(value)
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.primary)
        }
        .frame(minWidth: 50, alignment: .leading)
    }

    private func shortId(_ id: String) -> String {
        // Show last 12 chars of UUID + major+minor
        let parts = id.split(separator: "-")
        if parts.count >= 2 {
            return "…\(parts[parts.count-3].suffix(4))-\(parts[parts.count-2])-\(parts[parts.count-1])"
        }
        return id
    }
}
