import SwiftUI

/// Floating top-right Swiss Sage HUD for ReDoS-safe Find & Replace (`⌘F` / `⌥⌘F`).
public struct FindReplaceBarView: View {
    @Bindable public var store: WindowTabStore
    @FocusState private var focusedField: Field?

    private enum Field {
        case find
        case replace
    }

    public init(store: WindowTabStore) {
        self.store = store
    }

    public var body: some View {
        let isReadOnly = store.activeTab?.isReadOnlyLargeMode ?? false

        VStack(alignment: .leading, spacing: 8) {
            // Find row
            HStack(spacing: 6) {
                Button {
                    withAnimation(.snappy(duration: 0.16)) {
                        store.isReplaceExpanded.toggle()
                    }
                } label: {
                    Image(systemName: store.isReplaceExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(isReadOnly ? KadmosTheme.textSubtle : KadmosTheme.textCharcoal)
                        .frame(width: 22, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isReadOnly)
                .help("Değiştir Panelini Aç/Kapat (⌥⌘F)")

                TextField("Bul...", text: $store.findQuery)
                    .textFieldStyle(.plain)
                    .font(KadmosTheme.font(size: 12.5))
                    .foregroundColor(KadmosTheme.textCharcoal)
                    .frame(minWidth: 165, idealWidth: 205)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(KadmosTheme.canvasCream)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(KadmosTheme.borderWarm, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .focused($focusedField, equals: .find)
                    .onChange(of: store.findQuery) { _, _ in
                        store.scheduleSearch()
                    }
                    .onKeyPress(.return, phases: .down) { press in
                        if press.modifiers.contains(.shift) {
                            store.findPrevious()
                        } else {
                            store.findNext()
                        }
                        return .handled
                    }
                    .onExitCommand {
                        store.closeFindBar()
                    }

                if let badge = store.searchStatusBadge {
                    Text(badge)
                        .font(KadmosTheme.mono(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundColor(statusForegroundColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(statusBackgroundColor)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .help(store.searchRegexError ?? "")
                }

                // Search option toggles
                HStack(spacing: 3) {
                    optionToggleButton(
                        title: "Aa",
                        isOn: $store.searchOptions.caseSensitive,
                        tooltip: "Büyük/Küçük Harf Eşleştir"
                    )
                    optionToggleButton(
                        title: "ab",
                        isOn: $store.searchOptions.wholeWord,
                        tooltip: "Tam Sözcük Eşleştir"
                    )
                    optionToggleButton(
                        title: ".*",
                        isOn: $store.searchOptions.isRegex,
                        tooltip: "Düzenli İfade (Regex)"
                    )
                    optionToggleButton(
                        systemImage: "arrow.trianglehead.2.clockwise",
                        isOn: $store.searchOptions.wrapAround,
                        tooltip: "Başa Sar"
                    )
                }

                Rectangle()
                    .fill(KadmosTheme.borderWarm)
                    .frame(width: 1, height: 16)

                HStack(spacing: 3) {
                    navButton(systemImage: "chevron.up", tooltip: "Öncekini Bul (⇧↩ / ⌘⇧G)") {
                        store.findPrevious()
                    }
                    navButton(systemImage: "chevron.down", tooltip: "Sonrakini Bul (↩ / ⌘G)") {
                        store.findNext()
                    }
                    navButton(systemImage: "xmark", tooltip: "Kapat (Esc)") {
                        store.closeFindBar()
                    }
                }
            }

            // Replace row
            if store.isReplaceExpanded && !isReadOnly {
                HStack(spacing: 6) {
                    Color.clear
                        .frame(width: 22, height: 1)

                    TextField("Değiştir...", text: $store.replaceQuery)
                        .textFieldStyle(.plain)
                        .font(KadmosTheme.font(size: 12.5))
                        .foregroundColor(KadmosTheme.textCharcoal)
                        .frame(minWidth: 165, idealWidth: 205)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(KadmosTheme.canvasCream)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(KadmosTheme.borderWarm, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .focused($focusedField, equals: .replace)
                        .onSubmit {
                            store.replaceCurrent()
                        }
                        .onExitCommand {
                            store.closeFindBar()
                        }

                    Button("Değiştir") {
                        store.replaceCurrent()
                    }
                    .buttonStyle(
                        KadmosSwissButtonStyle(
                            bg: store.findQuery.isEmpty ? KadmosTheme.textMuted : KadmosTheme.sageAccent,
                            fg: KadmosTheme.sageAccentFg,
                            fontSize: 11,
                            horizontalPadding: 10,
                            verticalPadding: 5
                        )
                    )
                    .disabled(store.findQuery.isEmpty)

                    Button("Tümünü Değiştir") {
                        Task {
                            await store.replaceAll()
                        }
                    }
                    .buttonStyle(
                        KadmosSwissButtonStyle(
                            bg: store.findQuery.isEmpty ? KadmosTheme.textMuted : KadmosTheme.sageAccent,
                            fg: KadmosTheme.sageAccentFg,
                            fontSize: 11,
                            horizontalPadding: 10,
                            verticalPadding: 5
                        )
                    )
                    .disabled(store.findQuery.isEmpty)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(KadmosTheme.cardIvory)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(KadmosTheme.borderWarm, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .shadow(color: Color.black.opacity(KadmosTheme.isDarkMode ? 0.45 : 0.10), radius: 8, x: 0, y: 4)
        .onAppear {
            focusedField = .find
        }
        .onChange(of: store.searchOptions) { _, _ in
            store.scheduleSearch(immediate: true)
        }
    }

    private var statusForegroundColor: Color {
        if store.searchTimedOut || store.searchRegexError != nil {
            return KadmosTheme.deleteRoseFg
        }
        if store.searchMatches.isEmpty && !store.findQuery.isEmpty {
            return KadmosTheme.textMuted
        }
        return KadmosTheme.textCharcoal
    }

    private var statusBackgroundColor: Color {
        if store.searchTimedOut || store.searchRegexError != nil {
            return KadmosTheme.deleteRoseBg
        }
        return KadmosTheme.surfaceLinen
    }

    private func navButton(systemImage: String, tooltip: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(KadmosTheme.textCharcoal)
                .frame(width: 24, height: 24)
                .background(KadmosTheme.surfaceLinen)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(KadmosTheme.borderWarm, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .contentShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .help(tooltip)
    }

    private func optionToggleButton(
        title: String? = nil,
        systemImage: String? = nil,
        isOn: Binding<Bool>,
        tooltip: String
    ) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            Group {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .bold))
                } else if let title {
                    Text(title)
                        .font(KadmosTheme.mono(size: 11, weight: .bold))
                }
            }
            .foregroundColor(isOn.wrappedValue ? KadmosTheme.sageAccentFg : KadmosTheme.textMuted)
            .frame(width: 26, height: 24)
            .background(isOn.wrappedValue ? KadmosTheme.sageAccent : KadmosTheme.surfaceLinen)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isOn.wrappedValue ? KadmosTheme.sageAccent : KadmosTheme.borderWarm, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .help(tooltip)
    }
}
