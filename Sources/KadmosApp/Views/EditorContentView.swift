import KadmosCore
import SwiftUI
import UniformTypeIdentifiers

/// Main document window view composing the Swiss Sage tab strip, warning banners,
/// native AppKit plain-text editor (or >1 GB streaming viewer), floating Find/Replace HUD, and status bar.
public struct EditorContentView: View {
    @Bindable public var store: WindowTabStore
    public let settings: KadmosSettings

    public init(store: WindowTabStore, settings: KadmosSettings = .shared) {
        self.store = store
        self.settings = settings
    }

    public var body: some View {
        VStack(spacing: 0) {
            GlassTabBarView(store: store, isFullScreen: store.isFullScreen)

            if let tab = store.activeTab {
                warningBanners(for: tab)
            }

            ZStack(alignment: .topTrailing) {
                if let tab = store.activeTab {
                    Group {
                        if tab.isReadOnlyLargeMode {
                            StreamingLargeFileView(
                                tab: tab,
                                store: store,
                                settings: settings,
                                topContentInset: 0
                            )
                        } else {
                            KadmosEditorRepresentable(
                                tab: tab,
                                store: store,
                                settings: settings,
                                topContentInset: 0
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    KadmosTheme.cardIvory
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if store.isFindBarVisible {
                    FindReplaceBarView(store: store)
                        .padding(.top, 10)
                        .padding(.trailing, 14)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let tab = store.activeTab, store.showStatusBar {
                StatusBarView(tab: tab, store: store, settings: settings)
            }
        }
        .background(KadmosTheme.canvasCream)
        .ignoresSafeArea(.container, edges: .top)
        .preferredColorScheme(settings.themeMode.colorScheme)
        .sheet(isPresented: $store.isGoToLinePresented) {
            GoToLineSheetView(store: store)
        }
        .alert(item: $store.alertMessage) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text("Tamam"))
            )
        }
        .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
            handleDroppedFiles(providers)
        }
        .onChange(of: settings.highlightTrojanChars) { _, enabled in
            for tab in store.tabs {
                tab.refreshTrojanFindings(enabled: enabled)
            }
        }
    }

    @ViewBuilder
    private func warningBanners(for tab: DocumentTab) -> some View {
        if settings.highlightTrojanChars && !tab.trojanFindings.isEmpty && !tab.isTrojanBannerDismissed {
            bannerRow(
                icon: "exclamationmark.shield.fill",
                bg: KadmosTheme.movePeachBg,
                fg: KadmosTheme.movePeachFg,
                message: "Güvenlik Uyarısı: Bu belgede \(tab.trojanFindings.count) adet görünmez veya çift yönlü (Trojan Source) kontrol karakteri tespit edildi."
            ) {
                if let first = tab.trojanFindings.first {
                    Button("İlkine Git") {
                        tab.selectedRange = first.utf16Range
                        store.dispatchEditorAction(.scrollToRange(first.utf16Range))
                    }
                    .buttonStyle(
                        KadmosSwissButtonStyle(
                            bg: KadmosTheme.cardIvory,
                            fg: KadmosTheme.movePeachFg,
                            border: KadmosTheme.movePeachFg.opacity(0.45),
                            fontSize: 11,
                            horizontalPadding: 9,
                            verticalPadding: 3
                        )
                    )
                }
                dismissBannerButton(fg: KadmosTheme.movePeachFg) {
                    tab.isTrojanBannerDismissed = true
                }
            }
        }

        if tab.hasEncodingWarning && !tab.isEncodingBannerDismissed {
            bannerRow(
                icon: "exclamationmark.triangle.fill",
                bg: KadmosTheme.diffAmberBg,
                fg: KadmosTheme.diffAmberFg,
                message: "Kodlama Uyarısı: Dosyada geçersiz bayt dizileri bulundu ve U+FFFD değiştirme karakteri ile açıldı."
            ) {
                if tab.fileURL != nil && !tab.isReadOnlyLargeMode {
                    Menu("Kodlama ile Yeniden Aç") {
                        ForEach(KadmosTextEncoding.allCases) { enc in
                            Button(enc.displayName) {
                                store.reopenActiveTab(withEncoding: enc)
                            }
                        }
                    }
                    .font(KadmosTheme.font(size: 11, weight: .bold))
                    .foregroundColor(KadmosTheme.diffAmberFg)
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
                dismissBannerButton(fg: KadmosTheme.diffAmberFg) {
                    tab.isEncodingBannerDismissed = true
                }
            }
        }

        if tab.isLimitedLargeMode && !tab.isLargeFileBannerDismissed {
            bannerRow(
                icon: "info.circle.fill",
                bg: KadmosTheme.syncLavenderBg,
                fg: KadmosTheme.syncLavenderFg,
                message: "Büyük Dosya (> 50 MB): Performans ve bellek güvenliği için canlı yazım denetimi devre dışı bırakıldı."
            ) {
                dismissBannerButton(fg: KadmosTheme.syncLavenderFg) {
                    tab.isLargeFileBannerDismissed = true
                }
            }
        }
    }

    private func bannerRow<Actions: View>(
        icon: String,
        bg: Color,
        fg: Color,
        message: String,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(fg)
                Text(message)
                    .font(KadmosTheme.font(size: 11.5))
                    .foregroundColor(KadmosTheme.textCharcoal)
                    .lineLimit(2)
                Spacer(minLength: 8)
                actions()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(bg)

            Rectangle()
                .fill(KadmosTheme.borderWarm)
                .frame(height: 1)
        }
    }

    private func dismissBannerButton(fg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(fg)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Kapat")
    }

    private func handleDroppedFiles(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let resolvedURL: URL?
                if let data = item as? Data {
                    resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                } else if let url = item as? URL {
                    resolvedURL = url
                } else {
                    resolvedURL = nil
                }

                if let resolvedURL {
                    Task { @MainActor in
                        AppController.shared.openFilesFromFinderOrSystem([resolvedURL])
                    }
                }
            }
        }
        return accepted
    }
}
