import SwiftUI

/// What the About window shows. The window itself is made in `AppDelegate`.
struct AboutView: View {
    static let site = URL(string: "https://dubenko.me")!
    static let repository = URL(string: "https://github.com/finesu/dark-roast")!
    @Bindable var updates: Updates
    @Environment(\.colorScheme) private var colorScheme

    private var theme: Theme { .of(colorScheme) }
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    var body: some View {
        VStack(spacing: 0) {
            icon
            Text(verbatim: "Dark Roast")
                .font(.system(size: 26, weight: .medium, design: .serif))
                .accessibilityAddTraits(.isHeader)
                .lineHeight(31.2, natural: 31)
                .padding(.top, 16)
                .padding(.bottom, 2)
            Text("Version \(version)")
                .font(.system(size: 12))
                .foregroundStyle(theme.muted)
                .lineHeight(17.4, natural: 15)
            BalancedLines {
                Text("Tiny Mac app for caffeinate. Screen off, Mac awake.")
                    .lineHeight(20.3, natural: 17)
            }
            .padding(.top, 12)
            link(Text(verbatim: "dubenko.me"), to: Self.site)
                .padding(.top, 10)
            link(Text("Recipe on GitHub"), to: Self.repository)
                .padding(.top, 2)
            Toggle(isOn: $updates.isOn) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Check for updates").lineHeight(20.3, natural: 17)
                    Text("New versions download automatically")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.muted)
                        .lineHeight(17.4, natural: 15)
                }
            }
            .toggleStyle(CheckboxStyle(theme: theme))
            .padding(.top, 18)
            theme.line
                .frame(height: 0.5)
                .padding(.top, 20)
                .padding(.bottom, 16)
            BalancedLines {
                Text("An idea by Oleksii Dubenko, designed and built with Claude. This is not an official Anthropic app.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.muted)
                    .lineHeight(18, natural: 15)
            }
        }
        .font(.system(size: 14))
        .foregroundStyle(theme.text)
        .multilineTextAlignment(.center)
        // 38 for the title bar, which is transparent and lies over the content.
        .padding(EdgeInsets(top: 38 + 6, leading: 24, bottom: 24, trailing: 24))
        .frame(width: 300)
        .movesWindow()
        .background(theme.background)
    }

    private func link(_ label: Text, to destination: URL) -> some View {
        Link(destination: destination) { label.underline().foregroundStyle(theme.link) }
            .cursor(.pointingHand)
            .lineHeight(20.3, natural: 17)
    }

    /// The icon file has an empty margin with a shadow around the tile: the tile is 824 of 1024.
    /// The image is drawn larger, so that the tile itself is 96.
    private var icon: some View {
        let side = 96.0 * 1024 / 824
        return Image(nsImage: NSApplication.shared.applicationIconImage)
            .resizable()
            .frame(width: side, height: side)
            .frame(width: 96, height: 96)
            .accessibilityHidden(true)
    }
}

/// Makes a text as narrow as it gets without adding a line, so its lines come out about equally long.
/// SwiftUI has no setting for this. In CSS it is `text-wrap: balance`.
private struct BalancedLines: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        return CGSize(width: width, height: height(subviews[0], width: width))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let target = height(subviews[0], width: bounds.width)
        var tooNarrow = 0.0, fits = bounds.width
        while fits - tooNarrow > 0.5 {
            let middle = (tooNarrow + fits) / 2
            if height(subviews[0], width: middle) > target { tooNarrow = middle } else { fits = middle }
        }
        subviews[0].place(
            at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top,
            proposal: ProposedViewSize(width: fits, height: nil))
    }

    private func height(_ text: LayoutSubview, width: CGFloat) -> CGFloat {
        text.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
    }
}

private extension View {
    /// Line height as in the design: the extra space goes above and below every line, half each.
    /// `natural` is the height the font has without it.
    func lineHeight(_ height: CGFloat, natural: CGFloat) -> some View {
        lineSpacing(height - natural).padding(.vertical, (height - natural) / 2)
    }
}
