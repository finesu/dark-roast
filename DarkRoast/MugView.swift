import SwiftUI

/// The mug: gray when idle, orange and steaming while caffeinate runs.
struct MugView: View {
    let isHot: Bool
    let steam: Color

    private var color: Color { isHot ? Theme.clay : Theme.idleMug }
    private static let size = 56.0
    private static let scale = size / 64

    var body: some View {
        ZStack {
            if isHot {
                Drawing { path in
                    for x in [23.0, 35.0] {
                        path.move(to: CGPoint(x: x, y: 17))
                        path.addCurve(to: CGPoint(x: x, y: 6), control1: CGPoint(x: x - 4, y: 13), control2: CGPoint(x: x + 4, y: 11))
                    }
                }
                .stroke(steam, style: StrokeStyle(lineWidth: 3.5 * Self.scale, lineCap: .round))
            }

            Drawing { path in
                path.move(to: CGPoint(x: 46, y: 29))
                path.addLine(to: CGPoint(x: 50, y: 29))
                path.addArc(center: CGPoint(x: 50, y: 36), radius: 7,
                            startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
                path.addLine(to: CGPoint(x: 45, y: 43))
            }
            .stroke(color, lineWidth: 5 * Self.scale)

            Drawing { path in
                path.addPath(UnevenRoundedRectangle(bottomLeadingRadius: 12, bottomTrailingRadius: 12, style: .circular)
                    .path(in: CGRect(x: 12, y: 24, width: 34, height: 30)))
            }
            .fill(color)

            // The prompt: ">" and "_".
            Drawing { path in
                path.move(to: CGPoint(x: 20, y: 33))
                path.addLine(to: CGPoint(x: 26, y: 38))
                path.addLine(to: CGPoint(x: 20, y: 43))
                path.move(to: CGPoint(x: 30, y: 44))
                path.addLine(to: CGPoint(x: 38, y: 44))
            }
            .stroke(Theme.ivory, style: StrokeStyle(lineWidth: 3.5 * Self.scale, lineCap: .round, lineJoin: .round))
        }
        .frame(width: Self.size, height: Self.size)
        .accessibilityHidden(true)
    }

    /// A path drawn on the design's 64 × 64 grid, scaled to the view.
    private struct Drawing: Shape {
        let draw: @Sendable (inout Path) -> Void

        func path(in rect: CGRect) -> Path {
            var path = Path()
            draw(&path)
            return path.applying(CGAffineTransform(scaleX: rect.width / 64, y: rect.height / 64))
        }
    }
}
