import SwiftUI

/// The mug from the app icon. It steams while the Mac is kept awake.
struct MugView: View {
    let isHot: Bool
    let steam: Color

    var body: some View {
        ZStack {
            Drawing { p in
                for x in [23.0, 35.0] {
                    p.move(to: CGPoint(x: x, y: 17))
                    p.addCurve(to: CGPoint(x: x, y: 6), control1: CGPoint(x: x - 4, y: 13), control2: CGPoint(x: x + 4, y: 11))
                }
            }
            .stroke(steam, style: line(3.5))
            .opacity(isHot ? 1 : 0)

            Drawing { p in
                p.move(to: CGPoint(x: 45, y: 29))
                p.addLine(to: CGPoint(x: 50, y: 29))
                p.addArc(center: CGPoint(x: 50, y: 36), radius: 7, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
                p.addLine(to: CGPoint(x: 45, y: 43))
            }
            .stroke(mug, style: StrokeStyle(lineWidth: 5 * Self.scale))

            Drawing { p in
                p.addPath(UnevenRoundedRectangle(bottomLeadingRadius: 12, bottomTrailingRadius: 12, style: .circular)
                    .path(in: CGRect(x: 12, y: 24, width: 34, height: 30)))
            }
            .fill(mug)

            Drawing { p in
                p.move(to: CGPoint(x: 20, y: 33))
                p.addLine(to: CGPoint(x: 26, y: 38))
                p.addLine(to: CGPoint(x: 20, y: 43))
                p.move(to: CGPoint(x: 30, y: 44))
                p.addLine(to: CGPoint(x: 38, y: 44))
            }
            .stroke(Theme.ivory, style: line(3.5))
        }
        .frame(width: Self.size, height: Self.size)
        .animation(.easeInOut(duration: 0.3), value: isHot)
        .accessibilityHidden(true)
    }

    private static let size = 56.0
    private static let scale = size / 64
    private var mug: Color { isHot ? Theme.clay : Theme.idleMug }

    private func line(_ width: Double) -> StrokeStyle {
        StrokeStyle(lineWidth: width * Self.scale, lineCap: .round, lineJoin: .round)
    }

    /// A path drawn on the design's 64 × 64 grid, scaled to the view.
    private struct Drawing: Shape {
        let draw: (inout Path) -> Void

        func path(in rect: CGRect) -> Path {
            var path = Path()
            draw(&path)
            return path.applying(CGAffineTransform(scaleX: rect.width / 64, y: rect.height / 64))
        }
    }
}
