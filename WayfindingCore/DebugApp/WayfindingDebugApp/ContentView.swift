// ContentView.swift — Main debug screen.
// Dark theme, monospaced font, single screen.

import SwiftUI

struct ContentView: View {
    @StateObject private var vm = DebugViewModel()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // ── Carry-mode status line ──────────────────────────────────
                HStack {
                    Image(systemName: "iphone")
                        .foregroundColor(.secondary)
                    Text(vm.carryModeText)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
                .background(Color(.systemGray6))

                Divider()

                // ── 2D position plot ─────────────────────────────────────────
                PositionPlotView(
                    beaconRows: vm.displayRows,
                    position: vm.displayPosition
                )
                .frame(height: 200)
                .background(Color(.systemGray5))
                .overlay(
                    Text("Layer 4a v0 — inverse-variance centroid placeholder")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(.secondary)
                        .padding(4),
                    alignment: .bottomTrailing
                )

                Divider()

                // ── Beacon table ──────────────────────────────────────────────
                BeaconTableView(rows: vm.displayRows)

                Divider()

                // ── Controls ──────────────────────────────────────────────────
                HStack {
                    Button(vm.isFrozen ? "▶ Resume" : "⏸ Freeze") {
                        vm.toggleFreeze()
                    }
                    .buttonStyle(.bordered)
                    .font(.system(.caption, design: .monospaced))

                    Spacer()

                    Button("📋 Copy JSON") {
                        vm.copyTelemetry()
                    }
                    .buttonStyle(.bordered)
                    .font(.system(.caption, design: .monospaced))
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
                .background(Color(.systemGray6))
            }
            .navigationTitle("Wayfinding Debug")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
