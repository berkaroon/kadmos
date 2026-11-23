import AppKit
import SwiftUI

/// Sentor-inspired Swiss Card About Kadmos window displaying the emblem, version, and Profile A summary.
public struct AboutKadmosView: View {
    public init() {}

    public var body: some View {
        let _ = KadmosTheme.current

        VStack(spacing: 14) {
            KadmosSwissCard {
                VStack(spacing: 14) {
                    Image(nsImage: loadAppIcon())
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 88, height: 88)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(KadmosTheme.borderWarm, lineWidth: 1)
                        )

                    VStack(spacing: 5) {
                        Text("Kadmos")
                            .font(KadmosTheme.font(size: 24, weight: .bold))
                            .foregroundColor(KadmosTheme.textCharcoal)

                        Text("macOS için Yerel Düz Metin Editörü")
                            .font(KadmosTheme.font(size: 13))
                            .foregroundColor(KadmosTheme.textMuted)

                        Text("Sürüm \(appVersionString) (\(appBuildString))")
                            .font(KadmosTheme.mono(size: 11))
                            .monospacedDigit()
                            .foregroundColor(KadmosTheme.textCharcoal)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(KadmosTheme.surfaceLinen)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(KadmosTheme.borderWarm, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .padding(.top, 4)
                    }

                    Rectangle()
                        .fill(KadmosTheme.borderWarm)
                        .frame(height: 1)

                    HStack(spacing: 6) {
                        securityBadge(
                            "App Sandbox",
                            bg: KadmosTheme.copySageBg,
                            fg: KadmosTheme.copySageFg
                        )
                        securityBadge(
                            "Hardened Runtime",
                            bg: KadmosTheme.surfaceLinen,
                            fg: KadmosTheme.textCharcoal
                        )
                        securityBadge(
                            "Çevrimdışı",
                            bg: KadmosTheme.syncLavenderBg,
                            fg: KadmosTheme.syncLavenderFg
                        )
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }

            Text(copyrightString)
                .font(KadmosTheme.mono(size: 11))
                .foregroundColor(KadmosTheme.textSubtle)
        }
        .padding(20)
        .frame(width: 390)
        .background(KadmosTheme.canvasCream)
        .preferredColorScheme(KadmosTheme.colorScheme)
    }

    private func securityBadge(_ text: String, bg: Color, fg: Color) -> some View {
        Text(text)
            .font(KadmosTheme.mono(size: 10, weight: .semibold))
            .foregroundColor(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 3))
    }

    private var appVersionString: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return (short?.isEmpty == false) ? short! : "1.0.0"
    }

    private var appBuildString: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return (build?.isEmpty == false) ? build! : "1"
    }

    private var copyrightString: String {
        let raw = Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String
        return (raw?.isEmpty == false) ? raw! : "© 2026 Kadmos"
    }

    private func loadAppIcon() -> NSImage {
        if let url = Bundle.main.url(forResource: "kadmos-icon-1024", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        return NSApp?.applicationIconImage ?? NSImage()
    }
}
