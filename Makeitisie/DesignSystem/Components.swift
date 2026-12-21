import SwiftUI

/// Rounded card container used for exercise cards and summaries.
struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Theme.Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Palette.cardBackground, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }
}

extension View {
    func card() -> some View {
        modifier(CardModifier())
    }
}

/// Small capsule label, e.g. "3 × 8–12" or "Active".
struct TagView: View {
    let text: String
    var systemImage: String?
    var tint: Color = .secondary

    var body: some View {
        HStack(spacing: Theme.Spacing.xxs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .imageScale(.small)
            }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(tint)
        .padding(.horizontal, Theme.Spacing.xs)
        .padding(.vertical, Theme.Spacing.xxs)
        .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: Theme.Radius.tag, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// How a filled button sizes itself.
struct FilledButtonLayout {
    let fillsWidth: Bool
    let minHeight: CGFloat

    /// Full width at the 56 pt gym height: the screen's main action.
    static let wide = FilledButtonLayout(fillsWidth: true, minHeight: Theme.Size.primaryTapTarget)
    /// Hugs its label at the 56 pt gym height, for rows of gym actions.
    static let gym = FilledButtonLayout(fillsWidth: false, minHeight: Theme.Size.primaryTapTarget)
    /// Hugs its label at the 44 pt minimum, for empty-state and inline actions.
    static let compact = FilledButtonLayout(fillsWidth: false, minHeight: Theme.Size.minimumTapTarget)
}

/// The primary action: a filled button. On the accent fill's deep red the
/// text is white in both schemes; other fills pass a text colour that inverts with
/// the scheme (white on the deeper light-mode fill, black on the bright
/// dark-mode fill), so every fill the app uses keeps over 4.5:1 with its text.
struct PrimaryButtonStyle: ButtonStyle {
    var fill: Color = Theme.Palette.accentFill
    var label: Color = .white
    var layout: FilledButtonLayout = .wide

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(FilledButtonShape(layout: layout, isPressed: configuration.isPressed))
            .foregroundStyle(label)
            .background(
                fill.opacity(isEnabled ? 1 : 0.4),
                in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
            )
    }
}

/// The companion to `primary`: neutral fill, primary text, same sizes. For
/// actions that sit next to a primary one.
struct SecondaryButtonStyle: ButtonStyle {
    var layout: FilledButtonLayout = .wide

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(FilledButtonShape(layout: layout, isPressed: configuration.isPressed))
            .foregroundStyle(Color.primary)
            .background(
                Theme.Palette.controlBackground,
                in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
            )
            .opacity(isEnabled ? 1 : 0.4)
    }
}

/// Size, padding and press feedback shared by the filled button styles.
private struct FilledButtonShape: ViewModifier {
    let layout: FilledButtonLayout
    let isPressed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.vertical, Theme.Spacing.xs)
            .frame(
                minWidth: Theme.Size.minimumTapTarget,
                maxWidth: layout.fillsWidth ? .infinity : nil,
                minHeight: layout.minHeight
            )
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            .opacity(isPressed ? 0.8 : 1)
            .scaleEffect(isPressed && !reduceMotion ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: isPressed)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }

    /// The primary style in another fill, e.g. the Duo partner's colour. Its
    /// text inverts with the scheme unless `label` says otherwise.
    static func primary(fill: Color, label: Color = Color(.systemBackground)) -> PrimaryButtonStyle {
        PrimaryButtonStyle(fill: fill, label: label)
    }

    static var compactPrimary: PrimaryButtonStyle { PrimaryButtonStyle(layout: .compact) }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }

    static var compactSecondary: SecondaryButtonStyle { SecondaryButtonStyle(layout: .compact) }
}

/// Side by side, or stacked at accessibility text sizes so neither side is
/// squeezed or cut off.
struct AdaptiveStack<Content: View>: View {
    var horizontalAlignment: HorizontalAlignment = .leading
    var verticalAlignment: VerticalAlignment = .center
    var spacing: CGFloat?
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = Theme.Layout.isAccessibilityLayout(dynamicTypeSize)
            ? AnyLayout(VStackLayout(alignment: horizontalAlignment, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: verticalAlignment, spacing: spacing))
        layout { content }
    }
}

/// Equal flexible columns that become one column at accessibility text sizes.
struct AdaptiveGrid<Content: View>: View {
    let columns: Int
    var spacing: CGFloat = Theme.Spacing.s
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let count = Theme.Layout.columns(columns, for: dynamicTypeSize)
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .topLeading), count: count),
            alignment: .leading,
            spacing: spacing
        ) {
            content
        }
    }
}

private struct AdaptiveLineLimit: ViewModifier {
    let limit: Int

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content.lineLimit(Theme.Layout.lineLimit(limit, for: dynamicTypeSize))
    }
}

extension View {
    /// `lineLimit(limit)` that lifts in the accessibility layout, so large
    /// text wraps instead of being cut off.
    func adaptiveLineLimit(_ limit: Int) -> some View {
        modifier(AdaptiveLineLimit(limit: limit))
    }
}

/// The placeholder row of an empty list section: what will show here and
/// how to add it.
struct EmptyRowText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: Theme.Size.minimumTapTarget, alignment: .leading)
    }
}

/// A screen or section that failed to load: what happened and Try again.
struct LoadFailedView: View {
    let title: String
    let message: String
    let onRetry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Try again", action: onRetry)
                .buttonStyle(.compactPrimary)
        }
    }
}
