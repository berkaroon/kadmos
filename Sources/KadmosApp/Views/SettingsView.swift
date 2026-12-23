import AppKit
import KadmosCore
import SwiftUI

/// Sentor-style Swiss Card Settings window preserving full preferences control.
public struct SettingsView: View {
    private enum SectionTab: String, CaseIterable, Identifiable {
        case general = "Genel"
        case font = "Yazı Tipi"
        case spelling = "Yazım Denetimi"
        case finder = "Finder"
        case security = "Güvenlik"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .general: return "gearshape"
            case .font: return "textformat"
            case .spelling: return "textformat.abc"
            case .finder: return "folder.badge.plus"
            case .security: return "lock.shield"
            }
        }
    }

    @State private var settings = KadmosSettings.shared
    @State private var bookmarks = BookmarkStore.shared
    @State private var defaultEditor = DefaultEditorManager.shared

    @State private var selectedTab: SectionTab = .general
    @State private var extensionsInput: String = ""
    @State private var showClearSessionConfirm: Bool = false
    @State private var showClearRecentConfirm: Bool = false
    @State private var defaultEditorStatusNote: String? = nil

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            headerBar

            Rectangle()
                .fill(KadmosTheme.borderWarm)
                .frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch selectedTab {
                    case .general:
                        generalSection
                    case .font:
                        fontSection
                    case .spelling:
                        spellingSection
                    case .finder:
                        finderSection
                    case .security:
                        securitySection
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 600, height: 470)
        .background(KadmosTheme.canvasCream)
        .preferredColorScheme(settings.themeMode.colorScheme)
        .onAppear {
            extensionsInput = settings.spellCheckIgnoredExtensions.joined(separator: ", ")
            defaultEditor.refreshStatus()
        }
        .alert("Son Açılanlar Temizlensin mi?", isPresented: $showClearRecentConfirm) {
            Button("İptal", role: .cancel) {}
            Button("Temizle", role: .destructive) {
                bookmarks.clearRecentFiles()
            }
        } message: {
            Text("Tüm son açılan dosya kayıtları ve güvenlik kapsamlı yer imleri silinecektir.")
        }
        .alert("Oturum ve Taslak Verileri Silinsin mi?", isPresented: $showClearSessionConfirm) {
            Button("İptal", role: .cancel) {}
            Button("Sil", role: .destructive) {
                AppController.shared.clearAllSessionData()
            }
        } message: {
            Text("Kaydedilmiş oturum meta verileri ve taslak dosyaları kalıcı olarak silinecektir.")
        }
    }

    // MARK: - Swiss Section Tab Header

    private var headerBar: some View {
        HStack(spacing: 6) {
            ForEach(SectionTab.allCases) { tab in
                let isSelected = (selectedTab == tab)
                Button {
                    selectedTab = tab
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 11.5, weight: .bold))
                        Text(tab.rawValue)
                            .font(KadmosTheme.font(size: 12.5, weight: isSelected ? .bold : .regular))
                    }
                    .foregroundColor(isSelected ? KadmosTheme.sageAccentFg : KadmosTheme.textMuted)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(isSelected ? KadmosTheme.sageAccent : KadmosTheme.cardIvory)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(isSelected ? KadmosTheme.sageAccent : KadmosTheme.borderWarm, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(KadmosTheme.surfaceLinen.opacity(0.6))
    }

    // MARK: - Genel

    private var generalSection: some View {
        VStack(spacing: 14) {
            KadmosSwissCard(title: "Görünüm ve Oturum") {
                settingRow("Tema:") {
                    Picker("", selection: $settings.themeMode) {
                        ForEach(AppThemeMode.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                }

                cardDivider

                settingRow("Başlangıçta:") {
                    Picker("", selection: $settings.startupBehavior) {
                        ForEach(StartupBehavior.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 240, alignment: .trailing)
                }

                cardDivider

                settingRow("Dosyaları Aç:") {
                    Picker("", selection: $settings.openFilesTarget) {
                        ForEach(OpenFilesTarget.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 240, alignment: .trailing)
                }
            }

            KadmosSwissCard(title: "Yeni Pencere Varsayılanları") {
                Toggle("Sözcük Kaydırma", isOn: $settings.wordWrap)
                    .tint(KadmosTheme.accentWarm)
                    .font(KadmosTheme.font(size: 13))
                    .foregroundColor(KadmosTheme.textCharcoal)

                Toggle("Durum Çubuğunu Göster", isOn: $settings.showStatusBar)
                    .tint(KadmosTheme.accentWarm)
                    .font(KadmosTheme.font(size: 13))
                    .foregroundColor(KadmosTheme.textCharcoal)
            }

            KadmosSwissCard(title: "Varsayılan Metin Düzenleyici") {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text("Durum:")
                                .font(KadmosTheme.font(size: 13))
                                .foregroundColor(KadmosTheme.textCharcoal)

                            Text(defaultEditorBadgeTitle)
                                .font(KadmosTheme.font(size: 11.5, weight: .bold))
                                .foregroundColor(defaultEditor.isDefaultForAllBasicTextTypes ? KadmosTheme.copySageFg : KadmosTheme.textMuted)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(defaultEditor.isDefaultForAllBasicTextTypes ? KadmosTheme.copySageBg : KadmosTheme.surfaceLinen)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4)
                                        .stroke(KadmosTheme.borderWarm, lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }

                        Text("Kapsanan biçimler: \(DefaultEditorManager.coveredExtensionsSummary)")
                            .font(KadmosTheme.font(size: 11))
                            .foregroundColor(KadmosTheme.textMuted)
                    }

                    Spacer()

                    Button(defaultEditor.isUpdating ? "Ayarlanıyor…" : "Varsayılan Yap") {
                        Task { @MainActor in
                            let result = await defaultEditor.setAsDefaultForBasicTextFiles()
                            if result.isPartialOrFullSuccess && defaultEditor.isDefaultForPlainText {
                                defaultEditorStatusNote = "Temel metin dosyaları artık Kadmos ile açılacak."
                            } else {
                                defaultEditorStatusNote = result.firstErrorDescription
                                    ?? "macOS varsayılan uygulama değişikliğini kısıtladı."
                            }
                        }
                    }
                    .buttonStyle(
                        KadmosSwissButtonStyle(
                            bg: KadmosTheme.sageAccent,
                            fg: KadmosTheme.sageAccentFg,
                            border: KadmosTheme.sageAccent
                        )
                    )
                    .disabled(defaultEditor.isUpdating)
                }

                if let note = defaultEditorStatusNote {
                    Text(note)
                        .font(KadmosTheme.font(size: 11.5))
                        .foregroundColor(defaultEditor.isDefaultForPlainText ? KadmosTheme.copySageFg : KadmosTheme.movePeachFg)
                }

                cardDivider

                Toggle("Açılışta varsayılan metin düzenleyici olarak ayarlamayı sor", isOn: $settings.promptForDefaultEditorOnLaunch)
                    .tint(KadmosTheme.accentWarm)
                    .font(KadmosTheme.font(size: 13))
                    .foregroundColor(KadmosTheme.textCharcoal)
            }
        }
    }

    // MARK: - Yazı Tipi

    private var fontSection: some View {
        let styles = settings.availableStyles(forFamily: settings.fontFamily)
        let previewNSFont = settings.resolvedNSFont(zoomPercent: 100)

        return VStack(spacing: 14) {
            KadmosSwissCard(title: "Yazı Tipi Seçimi") {
                settingRow("Yazı Tipi Ailesi:") {
                    Picker("", selection: $settings.fontFamily) {
                        ForEach(settings.availableFontFamilies, id: \.self) { family in
                            Text(family).tag(family)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 230, alignment: .trailing)
                    .onChange(of: settings.fontFamily) { _, newFamily in
                        let available = settings.availableStyles(forFamily: newFamily)
                        if !available.contains(settings.fontStyle) {
                            settings.fontStyle = available.first ?? "Regular"
                        }
                    }
                }

                cardDivider

                settingRow("Stil:") {
                    Picker("", selection: $settings.fontStyle) {
                        ForEach(styles, id: \.self) { style in
                            Text(style).tag(style)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 230, alignment: .trailing)
                }

                cardDivider

                HStack(spacing: 12) {
                    Text("Boyut:")
                        .font(KadmosTheme.font(size: 13))
                        .foregroundColor(KadmosTheme.textCharcoal)
                    Slider(
                        value: $settings.fontSize,
                        in: KadmosSettings.minFontSize...KadmosSettings.maxFontSize,
                        step: 1
                    )
                    .tint(KadmosTheme.sageAccent)

                    Stepper(
                        value: $settings.fontSize,
                        in: KadmosSettings.minFontSize...KadmosSettings.maxFontSize,
                        step: 1
                    ) {
                        Text("\(Int(settings.fontSize)) pt")
                            .font(KadmosTheme.mono(size: 12))
                            .monospacedDigit()
                            .foregroundColor(KadmosTheme.textCharcoal)
                    }
                    .frame(width: 102)
                }
            }

            KadmosSwissCard(title: "Canlı Önizleme") {
                Text("Hızlı kahverengi tilki tembel köpeğin üzerinden atlar.\n0123456789 {} [] () <= => != ğüşıöç ĞÜŞİÖÇ")
                    .font(Font(previewNSFont))
                    .foregroundColor(KadmosTheme.textCharcoal)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(KadmosTheme.canvasCream)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(KadmosTheme.borderWarm, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
        }
    }

    // MARK: - Yazım Denetimi

    private var spellingSection: some View {
        VStack(spacing: 14) {
            KadmosSwissCard(title: "Düzenleyici Davranışı") {
                Toggle("Yazım denetimini etkinleştir", isOn: $settings.spellCheckEnabled)
                    .tint(KadmosTheme.accentWarm)
                    .font(KadmosTheme.font(size: 13))
                    .foregroundColor(KadmosTheme.textCharcoal)

                Toggle("Otomatik düzeltmeyi etkinleştir", isOn: $settings.autocorrectEnabled)
                    .tint(KadmosTheme.accentWarm)
                    .font(KadmosTheme.font(size: 13))
                    .foregroundColor(settings.spellCheckEnabled ? KadmosTheme.textCharcoal : KadmosTheme.textMuted)
                    .disabled(!settings.spellCheckEnabled)
            }

            KadmosSwissCard(title: "Yoksayılan Dosya Uzantıları") {
                Text("Bu uzantılara sahip kaynak kod veya yapılandırma dosyalarında yazım denetimi otomatik olarak devre dışı bırakılır (virgülle ayırın):")
                    .font(KadmosTheme.font(size: 11.5))
                    .foregroundColor(KadmosTheme.textMuted)

                TextEditor(text: $extensionsInput)
                    .scrollContentBackground(.hidden)
                    .font(KadmosTheme.mono(size: 12))
                    .foregroundColor(KadmosTheme.textCharcoal)
                    .frame(height: 86)
                    .padding(8)
                    .background(KadmosTheme.canvasCream)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(KadmosTheme.borderWarm, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .onChange(of: extensionsInput) { _, newValue in
                        let parts = newValue
                            .split(whereSeparator: { $0 == "," || $0 == " " || $0 == "\n" })
                            .map(String.init)
                        settings.spellCheckIgnoredExtensions = parts
                    }

                HStack {
                    Spacer()
                    Button("Varsayılanlara Sıfırla") {
                        settings.resetIgnoredSpellCheckExtensions()
                        extensionsInput = settings.spellCheckIgnoredExtensions.joined(separator: ", ")
                    }
                    .buttonStyle(
                        KadmosSwissButtonStyle(
                            bg: KadmosTheme.surfaceLinen,
                            fg: KadmosTheme.textCharcoal,
                            border: KadmosTheme.borderWarm
                        )
                    )
                }
            }
        }
    }

    // MARK: - Finder

    private var finderSection: some View {
        KadmosSwissCard(title: "Kadmos Finder Genişletmesi") {
            Text("KadmosFinderSync, Masaüstü veya herhangi bir Finder klasöründe sağ tıkladığınızda \"Yeni Kadmos Belgesi\" ve \"Kadmos ile Aç\" menü öğelerini sunar.")
                .font(KadmosTheme.font(size: 13))
                .foregroundColor(KadmosTheme.textCharcoal)

            Text("Kullanım: Sistem Ayarları → Gizlilik ve Güvenlik / Genişletmeler → Finder Genişletmeleri bölümünden KadmosFinderSync seçeneğini etkinleştirin.")
                .font(KadmosTheme.font(size: 11.5))
                .foregroundColor(KadmosTheme.textMuted)

            HStack {
                Spacer()
                Button("Finder Genişletmeleri Ayarlarını Aç") {
                    openExtensionsSettings()
                }
                .buttonStyle(
                    KadmosSwissButtonStyle(
                        bg: KadmosTheme.sageAccent,
                        fg: KadmosTheme.sageAccentFg,
                        fontSize: 12,
                        horizontalPadding: 14,
                        verticalPadding: 7
                    )
                )
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Güvenlik ve Gizlilik

    private var securitySection: some View {
        VStack(spacing: 14) {
            KadmosSwissCard(title: "Görünmez Karakter Koruması") {
                Toggle("Trojan Source / Gizli Karakterleri Vurgula", isOn: $settings.highlightTrojanChars)
                    .tint(KadmosTheme.accentWarm)
                    .font(KadmosTheme.font(size: 13))
                    .foregroundColor(KadmosTheme.textCharcoal)

                Text("Çift yönlü (bidi) kontrol karakterlerini, sıfır genişlikli karakterleri ve gizli işaretçileri görünür rozetlerle işaretler.")
                    .font(KadmosTheme.font(size: 11.5))
                    .foregroundColor(KadmosTheme.textMuted)
            }

            KadmosSwissCard(title: "Büyük Dosya Bellek Sınırları") {
                settingRow("Sınırlı Mod Eşiği:") {
                    Text("50 MB")
                        .font(KadmosTheme.mono(size: 12, weight: .bold))
                        .foregroundColor(KadmosTheme.sageAccent)
                }
                cardDivider
                settingRow("Salt-Okunur Akış Modu Eşiği:") {
                    Text("1 GB")
                        .font(KadmosTheme.mono(size: 12, weight: .bold))
                        .foregroundColor(KadmosTheme.sageAccent)
                }
            }

            KadmosSwissCard(title: "Yerel Veri ve Oturum Saklama") {
                Text("Oturum ve Taslak Konumu (0600 yalnızca kullanıcı izni):")
                    .font(KadmosTheme.font(size: 11.5))
                    .foregroundColor(KadmosTheme.textMuted)

                Text(SessionVault.defaultBaseDirectory().path)
                    .font(KadmosTheme.mono(size: 11))
                    .foregroundColor(KadmosTheme.textCharcoal)
                    .textSelection(.enabled)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(KadmosTheme.canvasCream)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(KadmosTheme.borderWarm, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                HStack {
                    Button("Son Açılanları Temizle (\(bookmarks.recentFiles.count))") {
                        showClearRecentConfirm = true
                    }
                    .buttonStyle(
                        KadmosSwissButtonStyle(
                            bg: KadmosTheme.surfaceLinen,
                            fg: bookmarks.recentFiles.isEmpty ? KadmosTheme.textSubtle : KadmosTheme.textCharcoal,
                            border: KadmosTheme.borderWarm
                        )
                    )
                    .disabled(bookmarks.recentFiles.isEmpty)

                    Spacer()

                    Button("Oturum ve Taslak Verilerini Sil") {
                        showClearSessionConfirm = true
                    }
                    .buttonStyle(
                        KadmosSwissButtonStyle(
                            bg: KadmosTheme.deleteRoseBg,
                            fg: KadmosTheme.deleteRoseFg,
                            border: KadmosTheme.deleteRoseFg.opacity(0.35)
                        )
                    )
                }
                .padding(.top, 2)
            }
        }
    }

    // MARK: - Helpers

    private var defaultEditorBadgeTitle: String {
        if defaultEditor.isDefaultForAllBasicTextTypes {
            return "Varsayılan Düzenleyici"
        }
        if defaultEditor.registeredBasicTypeCount > 0 {
            return "Kısmen Ayarlı (\(defaultEditor.registeredBasicTypeCount)/\(defaultEditor.totalBasicTypeCount))"
        }
        return "Varsayılan Değil"
    }

    private var cardDivider: some View {
        Rectangle()
            .fill(KadmosTheme.borderWarm)
            .frame(height: 1)
    }

    private func settingRow<Control: View>(_ label: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            Text(label)
                .font(KadmosTheme.font(size: 13))
                .foregroundColor(KadmosTheme.textCharcoal)
            Spacer()
            control()
        }
    }

    private func openExtensionsSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.ExtensionsPreferences",
            "x-apple.systempreferences:com.apple.LoginItems-Settings.extension",
            "x-apple.systempreferences:"
        ]
        for raw in candidates {
            if let url = URL(string: raw), NSWorkspace.shared.open(url) {
                return
            }
        }
    }
}
