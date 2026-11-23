import AppKit
import Observation
import SwiftUI

/// Theme mode matching Sentor's Cream Light & OLED Dark Swiss Sage aesthetic.
public enum AppThemeMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case creamLight
    case oledDark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .creamLight: return "Krem Açık"
        case .oledDark: return "OLED Koyu"
        }
    }

    public var toggleTooltip: String {
        switch self {
        case .creamLight: return "OLED Koyu Temaya Geç"
        case .oledDark: return "Krem Açık Temaya Geç"
        }
    }

    public var toggleSymbolName: String {
        switch self {
        case .creamLight: return "moon.fill"
        case .oledDark: return "sun.max.fill"
        }
    }

    public var colorScheme: ColorScheme {
        switch self {
        case .creamLight: return .light
        case .oledDark: return .dark
        }
    }

    @MainActor
    public var nsAppearance: NSAppearance? {
        switch self {
        case .creamLight: return NSAppearance(named: .aqua)
        case .oledDark: return NSAppearance(named: .darkAqua)
        }
    }
}

@Observable
@MainActor
private final class KadmosThemeState {
    var mode: AppThemeMode

    init() {
        if let raw = UserDefaults.standard.string(forKey: KadmosTheme.themeDefaultsKey),
           let parsed = AppThemeMode(rawValue: raw) {
            self.mode = parsed
        } else {
            self.mode = .creamLight
        }
    }
}

/// Swiss Sage / Warm Cream & OLED Dark design tokens, AppKit bridges, and typography for Kadmos.
@MainActor
public enum KadmosTheme {
    public static let themeDefaultsKey = "kadmos.settings.themeMode"
    public static let themeDidChangeNotification = Notification.Name("KadmosThemeDidChangeNotification")

    private static let state = KadmosThemeState()

    public static var current: AppThemeMode {
        get { state.mode }
        set {
            guard state.mode != newValue else {
                UserDefaults.standard.set(newValue.rawValue, forKey: themeDefaultsKey)
                return
            }
            state.mode = newValue
            UserDefaults.standard.set(newValue.rawValue, forKey: themeDefaultsKey)
        }
    }

    public static func setTheme(_ mode: AppThemeMode) {
        let changed = (state.mode != mode)
        current = mode
        if let appearance = mode.nsAppearance {
            NSApp?.appearance = appearance
        }
        if changed {
            NotificationCenter.default.post(name: themeDidChangeNotification, object: mode)
        }
    }

    public static var isDarkMode: Bool { current == .oledDark }
    public static var colorScheme: ColorScheme { current.colorScheme }

    // MARK: - Token Definitions (Single Source of Truth)

    private struct TokenPair {
        let light: UInt
        let dark: UInt
        let alpha: Double

        init(light: UInt, dark: UInt, alpha: Double = 1.0) {
            self.light = light
            self.dark = dark
            self.alpha = alpha
        }

        @MainActor var hex: UInt { KadmosTheme.isDarkMode ? dark : light }
        @MainActor var color: Color { Color(hex: hex, alpha: alpha) }
        @MainActor var nsColor: NSColor { NSColor(hex: hex, alpha: alpha) }
    }

    private static let canvasCreamToken = TokenPair(light: 0xF5F7F3, dark: 0x000000)
    private static let cardIvoryToken = TokenPair(light: 0xFCFDFB, dark: 0x080B08)
    private static let surfaceLinenToken = TokenPair(light: 0xE4ECE0, dark: 0x101711)
    private static let surfaceHoverToken = TokenPair(light: 0xD6E2D1, dark: 0x182219)
    private static let borderWarmToken = TokenPair(light: 0xC4D1BE, dark: 0x243025)
    private static let gridStrongToken = TokenPair(light: 0x1C3018, dark: 0x425A45)

    private static let textCharcoalToken = TokenPair(light: 0x1C3018, dark: 0xF2F6F0)
    private static let textMutedToken = TokenPair(light: 0x52644E, dark: 0x8C9E8A)
    private static let textSubtleToken = TokenPair(light: 0x7A8C75, dark: 0x5E6E5C)

    private static let sageAccentToken = TokenPair(light: 0x3A6845, dark: 0x3D6E49)
    private static let sageAccentFgToken = TokenPair(light: 0xFCF8F4, dark: 0xFCF8F4)
    private static let sageBarBgToken = TokenPair(light: 0x1C3018, dark: 0x0B120C)
    private static let sageBarFgToken = TokenPair(light: 0xF5F8F3, dark: 0xF5F8F3)
    private static let sageBarSubtleToken = TokenPair(light: 0xA8BEA3, dark: 0x8AA387)

    private static let copySageBgToken = TokenPair(light: 0xE4ECE0, dark: 0x182417)
    private static let copySageFgToken = TokenPair(light: 0x2E5638, dark: 0xA8C9A3)

    private static let movePeachBgToken = TokenPair(light: 0xF6DFD0, dark: 0x2A1A12)
    private static let movePeachFgToken = TokenPair(light: 0x8B4A2B, dark: 0xEAB093)

    private static let syncLavenderBgToken = TokenPair(light: 0xEAE3F0, dark: 0x211B29)
    private static let syncLavenderFgToken = TokenPair(light: 0x5A4670, dark: 0xC9B8DC)

    private static let diffAmberBgToken = TokenPair(light: 0xF5E9CE, dark: 0x282010)
    private static let diffAmberFgToken = TokenPair(light: 0x7A581B, dark: 0xE5C888)

    private static let deleteRoseBgToken = TokenPair(light: 0xF4DCE0, dark: 0x2A161A)
    private static let deleteRoseFgToken = TokenPair(light: 0x863B48, dark: 0xE4A3AE)

    private static let accentWarmToken = TokenPair(light: 0x3A6845, dark: 0x4A7E56)
    private static let selectionSageToken = TokenPair(light: 0xCFE0CA, dark: 0x23422B)

    // MARK: - SwiftUI Color Tokens

    public static var canvasCream: Color { canvasCreamToken.color }
    public static var cardIvory: Color { cardIvoryToken.color }
    public static var surfaceLinen: Color { surfaceLinenToken.color }
    public static var surfaceHover: Color { surfaceHoverToken.color }
    public static var borderWarm: Color { borderWarmToken.color }
    public static var gridStrong: Color { gridStrongToken.color }

    public static var textCharcoal: Color { textCharcoalToken.color }
    public static var textMuted: Color { textMutedToken.color }
    public static var textSubtle: Color { textSubtleToken.color }

    public static var sageAccent: Color { sageAccentToken.color }
    public static var sageAccentFg: Color { sageAccentFgToken.color }
    public static var sageBarBg: Color { sageBarBgToken.color }
    public static var sageBarFg: Color { sageBarFgToken.color }
    public static var sageBarSubtle: Color { sageBarSubtleToken.color }

    public static var copySageBg: Color { copySageBgToken.color }
    public static var copySageFg: Color { copySageFgToken.color }
    public static var movePeachBg: Color { movePeachBgToken.color }
    public static var movePeachFg: Color { movePeachFgToken.color }
    public static var syncLavenderBg: Color { syncLavenderBgToken.color }
    public static var syncLavenderFg: Color { syncLavenderFgToken.color }
    public static var diffAmberBg: Color { diffAmberBgToken.color }
    public static var diffAmberFg: Color { diffAmberFgToken.color }
    public static var deleteRoseBg: Color { deleteRoseBgToken.color }
    public static var deleteRoseFg: Color { deleteRoseFgToken.color }
    public static var accentWarm: Color { accentWarmToken.color }
    public static var selectionSage: Color { selectionSageToken.color }

    // MARK: - AppKit NSColor Bridges

    public static var nsCanvasCream: NSColor { canvasCreamToken.nsColor }
    public static var nsCardIvory: NSColor { cardIvoryToken.nsColor }
    public static var nsSurfaceLinen: NSColor { surfaceLinenToken.nsColor }
    public static var nsSurfaceHover: NSColor { surfaceHoverToken.nsColor }
    public static var nsBorderWarm: NSColor { borderWarmToken.nsColor }
    public static var nsGridStrong: NSColor { gridStrongToken.nsColor }

    public static var nsTextCharcoal: NSColor { textCharcoalToken.nsColor }
    public static var nsTextMuted: NSColor { textMutedToken.nsColor }
    public static var nsTextSubtle: NSColor { textSubtleToken.nsColor }

    public static var nsSageAccent: NSColor { sageAccentToken.nsColor }
    public static var nsSageAccentFg: NSColor { sageAccentFgToken.nsColor }
    public static var nsSageBarBg: NSColor { sageBarBgToken.nsColor }
    public static var nsSageBarFg: NSColor { sageBarFgToken.nsColor }
    public static var nsSageBarSubtle: NSColor { sageBarSubtleToken.nsColor }

    public static var nsCopySageBg: NSColor { copySageBgToken.nsColor }
    public static var nsCopySageFg: NSColor { copySageFgToken.nsColor }
    public static var nsMovePeachBg: NSColor { movePeachBgToken.nsColor }
    public static var nsMovePeachFg: NSColor { movePeachFgToken.nsColor }
    public static var nsSyncLavenderBg: NSColor { syncLavenderBgToken.nsColor }
    public static var nsSyncLavenderFg: NSColor { syncLavenderFgToken.nsColor }
    public static var nsDiffAmberBg: NSColor { diffAmberBgToken.nsColor }
    public static var nsDiffAmberFg: NSColor { diffAmberFgToken.nsColor }
    public static var nsDeleteRoseBg: NSColor { deleteRoseBgToken.nsColor }
    public static var nsDeleteRoseFg: NSColor { deleteRoseFgToken.nsColor }
    public static var nsAccentWarm: NSColor { accentWarmToken.nsColor }
    public static var nsSelectionSage: NSColor { selectionSageToken.nsColor }

    // MARK: - Typography (Helvetica with SF Pro fallback)

    public static let isHelveticaAvailable: Bool = {
        NSFont(name: "Helvetica", size: 13) != nil
    }()

    public static func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        if isHelveticaAvailable {
            switch weight {
            case .bold, .heavy, .black, .semibold:
                return .custom("Helvetica-Bold", size: size)
            default:
                return .custom("Helvetica", size: size)
            }
        }
        return .system(size: size, weight: weight, design: .default)
    }

    public static func nsFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        if isHelveticaAvailable {
            let isBold = weight == .semibold || weight == .bold || weight == .heavy || weight == .black
            let name = isBold ? "Helvetica-Bold" : "Helvetica"
            if let font = NSFont(name: name, size: size) {
                return font
            }
        }
        return NSFont.systemFont(ofSize: size, weight: weight)
    }

    public static func mono(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    public static func nsMono(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.monospacedSystemFont(ofSize: size, weight: weight)
    }
}

// MARK: - Reusable Swiss UI Components

/// Crisp Sentor-style surface card (`cardIvory` fill + `1px` `borderWarm` stroke).
public struct KadmosSwissCard<Content: View>: View {
    public let title: String?
    public let content: Content

    public init(title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(KadmosTheme.font(size: 13, weight: .bold))
                    .foregroundColor(KadmosTheme.textCharcoal)
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(KadmosTheme.cardIvory)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(KadmosTheme.borderWarm, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

/// Sentor-style crisp Swiss action button style.
public struct KadmosSwissButtonStyle: ButtonStyle {
    public let bg: Color
    public let fg: Color
    public let border: Color?
    public let fontSize: CGFloat
    public let horizontalPadding: CGFloat
    public let verticalPadding: CGFloat
    public let cornerRadius: CGFloat

    public init(
        bg: Color,
        fg: Color,
        border: Color? = nil,
        fontSize: CGFloat = 11.5,
        horizontalPadding: CGFloat = 11,
        verticalPadding: CGFloat = 5.5,
        cornerRadius: CGFloat = 4
    ) {
        self.bg = bg
        self.fg = fg
        self.border = border
        self.fontSize = fontSize
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
        self.cornerRadius = cornerRadius
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(KadmosTheme.font(size: fontSize, weight: .bold))
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(bg.opacity(configuration.isPressed ? 0.78 : 1.0))
            .foregroundColor(fg)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(border ?? .clear, lineWidth: border == nil ? 0 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

// MARK: - Color Hex Initializers

public extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

public extension NSColor {
    convenience init(hex: UInt, alpha: CGFloat = 1.0) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0,
            alpha: alpha
        )
    }
}
