import SwiftUI

/// Property-wrapper alias to `SwiftUI.State<Value>` so builds using standalone Command Line Tools
/// on macOS 27 SDK work cleanly without requiring Xcode's SwiftUIMacros plugin.
public typealias ViewState<Value> = SwiftUI.State<Value>

public enum ThemePalette {
    public static let appMemory = Color(red: 0.24, green: 0.56, blue: 1.00)
    public static let wiredMemory = Color(red: 0.99, green: 0.58, blue: 0.16)
    public static let compressedMemory = Color(red: 0.64, green: 0.43, blue: 0.99)
    public static let cachedFiles = Color(red: 0.11, green: 0.76, blue: 0.68)
    public static let swapMemory = Color(red: 0.96, green: 0.35, blue: 0.51)

    public static let accentStart = Color(red: 0.19, green: 0.55, blue: 1.00)
    public static let accentEnd = Color(red: 0.42, green: 0.36, blue: 0.98)

    public static func pressureColor(_ level: MemoryPressureLevel) -> Color {
        switch level {
        case .normal:
            return Color(red: 0.16, green: 0.78, blue: 0.48)
        case .warning:
            return Color(red: 0.98, green: 0.66, blue: 0.12)
        case .critical:
            return Color(red: 0.96, green: 0.27, blue: 0.33)
        }
    }
}

public struct GlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat
    var padding: CGFloat

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        colorScheme == .dark
                            ? Color.white.opacity(0.055)
                            : Color.black.opacity(0.032)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                colorScheme == .dark
                                    ? Color.white.opacity(0.095)
                                    : Color.black.opacity(0.075),
                                lineWidth: 0.8
                            )
                    }
            }
    }
}

public extension View {
    func glassCard(cornerRadius: CGFloat = 13, padding: CGFloat = 12) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, padding: padding))
    }
}

public struct SubtleIconButtonStyle: ButtonStyle {
    @ViewState private var isHovering = false
    var isActive: Bool = false

    public init(isActive: Bool = false) {
        self.isActive = isActive
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isActive ? ThemePalette.appMemory : .secondary)
            .frame(width: 26, height: 26)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        isActive
                            ? ThemePalette.appMemory.opacity(0.16)
                            : (isHovering || configuration.isPressed ? Color.primary.opacity(0.09) : Color.clear)
                    )
            }
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.14), value: isHovering)
            .onHover { hovering in
                isHovering = hovering
            }
    }
}
