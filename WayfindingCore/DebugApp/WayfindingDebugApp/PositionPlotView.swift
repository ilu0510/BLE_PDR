// PositionPlotView.swift — 2D position plot with beacon positions and 1σ ellipse.

import SwiftUI

struct PositionPlotView: View {
    let beaconRows: [BeaconRow]
    let position: (x: Double, y: Double, cxx: Double, cxy: Double, cyy: Double)?

    private let beaconColors: [Color] = [.cyan, .mint, .yellow, .orange, .pink, .purple]

    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, size in
                let transform = plotTransform(size: size)

                // Draw grid
                drawGrid(ctx: ctx, size: size, transform: transform)

                // Draw beacons
                for (i, row) in beaconRows.enumerated() {
                    let color = beaconColors[i % beaconColors.count]
                    let pt = transform.point(x: row.x_m, y: row.y_m)
                    let rect = CGRect(x: pt.x - 6, y: pt.y - 6, width: 12, height: 12)
                    ctx.fill(Path(ellipseIn: rect), with: .color(color))
                    ctx.draw(Text(shortBeaconId(row.id))
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundColor(color),
                        at: CGPoint(x: pt.x + 8, y: pt.y - 8))
                }

                // Draw 1σ ellipse and position estimate
                if let pos = position {
                    let center = transform.point(x: pos.x, y: pos.y)

                    // SVD of 2×2 covariance to get semi-axes.
                    let (a, b, angle) = ellipseAxes(cxx: pos.cxx, cxy: pos.cxy, cyy: pos.cyy)
                    let ax = transform.scale(metres: a)
                    let bx = transform.scale(metres: b)

                    if ax > 0 && bx > 0 && ax < size.width && bx < size.height {
                        var ellipsePath = Path()
                        ellipsePath.addEllipse(in: CGRect(x: center.x - ax, y: center.y - bx,
                                                           width: ax * 2, height: bx * 2))
                        let rotated = ellipsePath.applying(
                            CGAffineTransform(translationX: -center.x, y: -center.y)
                                .concatenating(CGAffineTransform(rotationAngle: CGFloat(angle)))
                                .concatenating(CGAffineTransform(translationX: center.x, y: center.y))
                        )
                        ctx.stroke(rotated, with: .color(.white.opacity(0.5)), lineWidth: 1.5)
                    }

                    // Position dot
                    let dotRect = CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10)
                    ctx.fill(Path(ellipseIn: dotRect), with: .color(.white))
                    ctx.draw(Text(String(format: "(%.1f, %.1f)m", pos.x, pos.y))
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(.white),
                        at: CGPoint(x: center.x + 12, y: center.y + 4))
                }
            }
        }
    }

    private func plotTransform(size: CGSize) -> PlotTransform {
        // Map world coordinates [0..12] x [0..12] to view.
        let padding = 20.0
        return PlotTransform(
            worldMinX: -1, worldMaxX: 12,
            worldMinY: -1, worldMaxY: 12,
            viewSize: size, padding: padding
        )
    }

    private func drawGrid(ctx: GraphicsContext, size: CGSize, transform: PlotTransform) {
        for i in 0...11 {
            let xPt = transform.point(x: Double(i), y: 0)
            let yPt = transform.point(x: 0, y: Double(i))
            var hPath = Path(); hPath.move(to: CGPoint(x: 0, y: xPt.y)); hPath.addLine(to: CGPoint(x: size.width, y: xPt.y))
            var vPath = Path(); vPath.move(to: CGPoint(x: yPt.x, y: 0)); vPath.addLine(to: CGPoint(x: yPt.x, y: size.height))
            ctx.stroke(hPath, with: .color(.white.opacity(0.1)), lineWidth: 0.5)
            ctx.stroke(vPath, with: .color(.white.opacity(0.1)), lineWidth: 0.5)
        }
    }

    private func shortBeaconId(_ id: String) -> String {
        let parts = id.split(separator: "-")
        if parts.count >= 2 {
            return "\(parts[parts.count-2]):\(parts[parts.count-1])"
        }
        return id
    }

    /// Compute ellipse semi-axes and rotation from 2×2 covariance (symmetric).
    private func ellipseAxes(cxx: Double, cxy: Double, cyy: Double) -> (a: Double, b: Double, angle: Double) {
        // Eigenvalues of [[cxx, cxy], [cxy, cyy]]
        let trace = cxx + cyy
        let det = cxx * cyy - cxy * cxy
        let disc = max(0, trace * trace / 4 - det)
        let lambda1 = trace / 2 + disc.squareRoot()
        let lambda2 = trace / 2 - disc.squareRoot()
        let angle = atan2(lambda1 - cxx, cxy)
        return (a: lambda1.squareRoot(), b: lambda2.squareRoot(), angle: angle)
    }
}

/// Maps world coordinates to view coordinates.
struct PlotTransform {
    let worldMinX, worldMaxX, worldMinY, worldMaxY: Double
    let viewSize: CGSize
    let padding: Double

    func point(x: Double, y: Double) -> CGPoint {
        let wx = worldMaxX - worldMinX
        let wy = worldMaxY - worldMinY
        let vw = viewSize.width - 2 * padding
        let vh = viewSize.height - 2 * padding
        let sx = padding + (x - worldMinX) / wx * vw
        let sy = padding + (worldMaxY - y) / wy * vh   // flip Y
        return CGPoint(x: sx, y: sy)
    }

    func scale(metres: Double) -> Double {
        let wx = worldMaxX - worldMinX
        let vw = viewSize.width - 2 * padding
        return metres / wx * vw
    }
}
