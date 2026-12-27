import SwiftUI

/// The idle mug: gray, without steam.
struct MugView: View {
    private static let size = 56.0
    private static let scale = size / 64

    var body: some View {
        ZStack {
            Drawing { path in
                path.move(to: CGPoint(x: 46, y: 29))
                path.addLine(to: CGPoint(x: 50, y: 29))
                path.addArc(center: CGPoint(x: 50, y: 36), radius: 7,
                            startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
                path.addLine(to: CGPoint(x: 45, y: 43))
            }
            .stroke(Theme.idleMug, lineWidth: 5 * Self.scale)

            Drawing { path in
                path.addPath(UnevenRoundedRectangle(bottomLeadingRadius: 12, bottomTrailingRadius: 12, style: .circular)
                    .path(in: CGRect(x: 12, y: 24, width: 34, height: 30)))
            }
            .fill(Theme.idleMug)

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
