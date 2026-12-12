import AppKit
import SwiftUI

/// The page slide and the AppKit panel resize must move on the same curve.
enum AppMotion {
    static let pageDuration: Double = 0.34
    static let pageControlPoints: (Float, Float, Float, Float) = (0.2, 0.8, 0.2, 1)
    static let page = Animation.timingCurve(
        Double(pageControlPoints.0),
        Double(pageControlPoints.1),
        Double(pageControlPoints.2),
        Double(pageControlPoints.3),
        duration: pageDuration
    )
}

private struct ContentHeightPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

extension View {
    func onContentHeightChange(_ action: @escaping (CGFloat) -> Void) -> some View {
        background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: ContentHeightPreferenceKey.self,
                    value: proxy.size.height
                )
            }
        )
        .onPreferenceChange(ContentHeightPreferenceKey.self) { height in
            guard height > 0 else { return }
            let roundedHeight = ceil(height)
            DispatchQueue.main.async {
                action(roundedHeight)
            }
        }
    }
}

/// Feedback for custom rows while preserving the native Button keyboard behavior.
struct SurfaceButtonStyle: ButtonStyle {
    var showsHoverHighlight = true
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(
                        isEnabled && configuration.isPressed ? 0.10 : (showsHoverHighlight && isEnabled && isHovered ? 0.05 : 0)
                    ))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isFocused ? Color.accentColor : .clear, lineWidth: 2)
            )
            .opacity(isEnabled ? 1 : 0.5)
            .onHover { isHovered = $0 }
    }
}

/// Use the same system surface for the panel and its pinned navigation footer.
struct PopoverBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency {
            Color(nsColor: .windowBackgroundColor)
        } else {
            VisualEffectView(material: .popover)
                .opacity(0.9)
        }
    }
}
