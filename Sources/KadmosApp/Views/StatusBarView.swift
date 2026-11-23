import KadmosCore
import SwiftUI

/// Sentor-inspired Swiss Sage bottom status bar with mono telemetry, harmonized pastel
/// security/encoding badges, zoom/EOL/encoding pickers, and a one-click theme switcher.
public struct StatusBarView: View {
    public let tab: DocumentTab
    public let store: WindowTabStore
    public let settings: KadmosSettings

    @State private var trojanJumpIndex: Int = 0

    public init(tab: DocumentTab, store: WindowTabStore, settings: KadmosSettings) {
        self.tab = tab
        self.store = store
        self.settings = settings
    }

    public var body: some View {
        let stats = tab.stats
        let pos = tab.cursorPosition

        VStack(spacing: 0) {
            Rectangle()
                .fill(KadmosTheme.borderWarm)
                .frame(height: 1)

            HStack(spacing: 10) {
                Button {
                    store.isGoToLinePresented = true
                } label: {
                    Text("St \(pos.line), Süt \(pos.column)")
                        .font(KadmosTheme.mono(size: 11))
                        .foregroundColor(KadmosTheme.sageBarFg)
                }
                .buttonStyle(.plain)
                .help("Satıra Git (⌘L)")

                separatorDot

                Text(characterWordSummary(stats: stats))
                    .font(KadmosTheme.mono(size: 11))
                    .foregroundColor(KadmosTheme.sageBarSubtle)
                    .lineLimit(1)

                if settings.highlightTrojanChars && !tab.trojanFindings.isEmpty {
                    Button {
                        jumpToNextTrojanFinding()
                    } label: {
                        statusBadge(
                            text: "\(tab.trojanFindings.count) gizli karakter",
                            systemImage: "exclamationmark.shield.fill",
                            bg: KadmosTheme.movePeachBg,
                            fg: KadmosTheme.movePeachFg
                        )
                    }
                    .buttonStyle(.plain)
                    .help("Görünmez / çift yönlü kontrol karakteri tespit edildi — konuma gitmek için tıklayın")
                }

                if tab.hasEncodingWarning {
                    statusBadge(
                        text: tab.invalidEncodingCount > 0 ? "\(tab.invalidEncodingCount) U+FFFD" : "Kodlama uyarısı",
                        systemImage: "exclamationmark.triangle.fill",
                        bg: KadmosTheme.diffAmberBg,
                        fg: KadmosTheme.diffAmberFg
                    )
                    .help("Geçersiz bayt dizileri U+FFFD değiştirme karakteriyle açıldı")
                }

                if let tierLabel = largeFileTierLabel {
                    statusBadge(
                        text: tierLabel,
                        systemImage: "externaldrive.badge.exclamationmark",
                        bg: KadmosTheme.syncLavenderBg,
                        fg: KadmosTheme.syncLavenderFg
                    )
                }

                Spacer(minLength: 8)

                // Trailing pickers + one-click theme switcher
                HStack(spacing: 10) {
                    zoomMenu

                    barDivider

                    lineEndingMenu

                    barDivider

                    encodingMenu

                    barDivider

                    themeToggleButton
                }
            }
            .monospacedDigit()
            .padding(.horizontal, 14)
            .frame(height: 27)
            .background(KadmosTheme.sageBarBg)
        }
    }

    private var separatorDot: some View {
        Text("•")
            .font(KadmosTheme.mono(size: 11))
            .foregroundColor(KadmosTheme.sageBarSubtle)
    }

    private var barDivider: some View {
        Rectangle()
            .fill(KadmosTheme.sageBarSubtle.opacity(0.35))
            .frame(width: 1, height: 12)
    }

    private func statusBadge(text: String, systemImage: String, bg: Color, fg: Color) -> some View {
        Label(text, systemImage: systemImage)
            .font(KadmosTheme.mono(size: 10.5, weight: .semibold))
            .foregroundColor(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 3))
    }

    private var largeFileTierLabel: String? {
        switch tab.largeFileTier {
        case .normal:
            return nil
        case .limitedMode:
            return "> 50 MB Sınırlı Mod"
        case .streamingReadOnly:
            return "> 1 GB Salt-Okunur Akış"
        }
    }

    private var zoomMenu: some View {
        Menu {
            Button("Yakınlaştır (⌘+)") { store.zoomIn() }
            Button("Uzaklaştır (⌘-)") { store.zoomOut() }
            Button("Varsayılan (%100)") { store.resetZoom() }

            Divider()

            ForEach([50, 75, 100, 125, 150, 200], id: \.self) { level in
                Button {
                    store.setZoom(level)
                } label: {
                    if tab.zoomPercent == level {
                        Label("%\(level)", systemImage: "checkmark")
                    } else {
                        Text("%\(level)")
                    }
                }
            }
        } label: {
            Text("%\(tab.zoomPercent)")
                .font(KadmosTheme.mono(size: 11))
                .foregroundStyle(KadmosTheme.sageBarFg)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Yakınlaştırma Düzeyi")
    }

    private var lineEndingMenu: some View {
        Menu {
            ForEach(KadmosLineEnding.allCases) { eol in
                Button {
                    store.convertLineEnding(eol)
                } label: {
                    if tab.lineEnding == eol {
                        Label(eol.displayName, systemImage: "checkmark")
                    } else {
                        Text(eol.displayName)
                    }
                }
            }
        } label: {
            Text(tab.lineEnding.shortStatusName)
                .font(KadmosTheme.mono(size: 11))
                .foregroundStyle(tab.isReadOnlyLargeMode ? KadmosTheme.sageBarSubtle : KadmosTheme.sageBarFg)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(tab.isReadOnlyLargeMode)
        .help("Satır Sonu Biçimi")
    }

    private var encodingMenu: some View {
        Menu {
            Menu("Kodlama ile Kaydet (Dönüştür)") {
                ForEach(KadmosTextEncoding.allCases) { enc in
                    Button {
                        store.convertEncoding(enc)
                    } label: {
                        if tab.encoding == enc {
                            Label(enc.displayName, systemImage: "checkmark")
                        } else {
                            Text(enc.displayName)
                        }
                    }
                }
            }
            .disabled(tab.isReadOnlyLargeMode)

            Menu("Kodlama ile Yeniden Aç") {
                ForEach(KadmosTextEncoding.allCases) { enc in
                    Button(enc.displayName) {
                        store.reopenActiveTab(withEncoding: enc)
                    }
                }
            }
            .disabled(tab.fileURL == nil || tab.isReadOnlyLargeMode)
        } label: {
            Text(tab.encoding.shortStatusName)
                .font(KadmosTheme.mono(size: 11))
                .foregroundStyle(KadmosTheme.sageBarFg)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Karakter Kodlaması")
    }

    private var themeToggleButton: some View {
        Button {
            settings.toggleThemeMode()
        } label: {
            Image(systemName: settings.themeMode.toggleSymbolName)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(KadmosTheme.sageBarFg)
                .frame(width: 22, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(settings.themeMode.toggleTooltip)
        .accessibilityLabel(settings.themeMode.toggleTooltip)
    }

    private func characterWordSummary(stats: DocumentStats) -> String {
        let formatter = Self.integerFormatter
        let totalChars = formatter.string(from: NSNumber(value: stats.characterCount)) ?? "\(stats.characterCount)"
        let totalWords = formatter.string(from: NSNumber(value: stats.wordCount)) ?? "\(stats.wordCount)"

        if stats.selectedCharacterCount > 0 {
            let selected = formatter.string(from: NSNumber(value: stats.selectedCharacterCount))
                ?? "\(stats.selectedCharacterCount)"
            return "Seçili: \(selected) / \(totalChars) karakter • \(totalWords) kelime"
        }
        return "\(totalChars) karakter • \(totalWords) kelime"
    }

    private func jumpToNextTrojanFinding() {
        guard !tab.trojanFindings.isEmpty else { return }
        let idx = trojanJumpIndex % tab.trojanFindings.count
        trojanJumpIndex = (idx + 1) % tab.trojanFindings.count
        let range = tab.trojanFindings[idx].utf16Range
        tab.selectedRange = range
        store.dispatchEditorAction(.scrollToRange(range))
    }

    private static let integerFormatter: NumberFormatter = {
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.usesGroupingSeparator = true
        return nf
    }()
}
