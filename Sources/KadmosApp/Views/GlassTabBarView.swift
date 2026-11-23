import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Sentor-inspired Swiss Sage tab bar integrated seamlessly into the `40pt` window header,
/// supporting inline tab/file renaming, drag-to-reorder, middle-click close, and explicit confirmation.
public struct GlassTabBarView: View {
    public static let barHeight: CGFloat = 40

    public let store: WindowTabStore
    public let isFullScreen: Bool

    @State private var hoveredTabID: UUID?
    @State private var draggingTabID: UUID?
    @State private var middleClickMonitor: Any?

    @State private var renamingTabID: UUID?
    @State private var renameDraft: String = ""
    @State private var renameInitial: String = ""

    public init(store: WindowTabStore, isFullScreen: Bool) {
        self.store = store
        self.isFullScreen = isFullScreen
    }

    public var body: some View {
        VStack(spacing: 0) {
            ZStack {
                // Empty header space remains draggable across the titlebar.
                WindowDragArea()

                HStack(spacing: 6) {
                    // Exact clearance for macOS `.unifiedCompact` traffic lights (`x = 12..66`, centered at `y = 20`).
                    Color.clear
                        .frame(width: isFullScreen ? 6 : 70, height: 1)
                        .allowsHitTesting(false)

                    swissTabTrack

                    newTabSwissButton

                    WindowDragArea()
                        .frame(minWidth: 16, maxWidth: .infinity, maxHeight: .infinity)

                    trailingUtilityCluster
                }
                .padding(.trailing, 10)
            }
            .frame(height: Self.barHeight - 1)
            .background(KadmosTheme.canvasCream)

            Rectangle()
                .fill(KadmosTheme.borderWarm)
                .frame(height: 1)
        }
        .frame(height: Self.barHeight)
        .onAppear {
            installMiddleClickMonitor()
        }
        .onDisappear {
            removeMiddleClickMonitor()
        }
        .onChange(of: store.activeTabID) { _, newActiveID in
            if let renamingTabID, renamingTabID != newActiveID {
                cancelRename()
            }
        }
    }

    // MARK: - Swiss Tab Track

    @ViewBuilder
    private var swissTabTrack: some View {
        if store.tabs.count <= 5 {
            HStack(spacing: 5) {
                ForEach(store.tabs) { tab in
                    let isActive = tab.id == store.activeTab?.id
                    let isHovered = hoveredTabID == tab.id
                    let isRenamingThis = renamingTabID == tab.id

                    makeTabItem(tab: tab, isActive: isActive, isHovered: isHovered)
                        .frame(
                            minWidth: isRenamingThis ? 240 : 120,
                            idealWidth: isRenamingThis ? 260 : 190,
                            maxWidth: isRenamingThis ? 290 : 220
                        )
                }
            }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(store.tabs) { tab in
                        let isActive = tab.id == store.activeTab?.id
                        let isHovered = hoveredTabID == tab.id
                        let isRenamingThis = renamingTabID == tab.id

                        makeTabItem(tab: tab, isActive: isActive, isHovered: isHovered)
                            .frame(
                                minWidth: isRenamingThis ? 240 : 125,
                                maxWidth: isRenamingThis ? 280 : 195
                            )
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
        }
    }

    private func makeTabItem(
        tab: DocumentTab,
        isActive: Bool,
        isHovered: Bool
    ) -> some View {
        SwissTabItemView(
            tab: tab,
            isActive: isActive,
            isSingleTab: store.tabs.count <= 1,
            isHovered: isHovered,
            isRenaming: renamingTabID == tab.id,
            renameDraft: $renameDraft,
            renameInitial: renameInitial,
            canCloseOthers: store.tabs.count > 1,
            hasTabsToRight: hasTabsToRight(of: tab),
            onSelect: {
                withAnimation(.snappy(duration: 0.16)) {
                    store.selectTab(tab.id)
                }
            },
            onBeginRename: {
                beginRename(for: tab)
            },
            onCommitRename: {
                commitRename(for: tab)
            },
            onCancelRename: {
                cancelRename()
            },
            onClose: {
                if renamingTabID == tab.id {
                    cancelRename()
                }
                _ = store.closeTab(tab)
            },
            onCloseOthers: { store.closeOtherTabs(except: tab) },
            onCloseRight: { store.closeTabsToRight(of: tab) },
            onDuplicate: { store.duplicateTab(tab) },
            onMoveToNewWindow: { AppController.shared.moveTabToNewWindow(tab, from: store) },
            onRevealInFinder: { revealInFinder(tab) }
        )
        .frame(height: 28)
        .onHover { hovering in
            if hovering {
                hoveredTabID = tab.id
            } else if hoveredTabID == tab.id {
                hoveredTabID = nil
            }
        }
        .onDrag {
            if renamingTabID == tab.id {
                return NSItemProvider()
            }
            draggingTabID = tab.id
            return NSItemProvider(object: tab.id.uuidString as NSString)
        }
        .onDrop(
            of: [UTType.plainText],
            delegate: TabReorderDropDelegate(
                targetTabID: tab.id,
                draggingTabID: $draggingTabID,
                store: store
            )
        )
    }

    // MARK: - Inline Rename State Management

    private func beginRename(for tab: DocumentTab) {
        guard !tab.isReadOnlyLargeMode else { return }
        if store.activeTabID != tab.id {
            store.selectTab(tab.id)
        }
        let editable = tab.defaultEditableFilename
        renameInitial = editable
        renameDraft = editable
        withAnimation(.snappy(duration: 0.15)) {
            renamingTabID = tab.id
        }
    }

    private func commitRename(for tab: DocumentTab) {
        guard renamingTabID == tab.id else { return }
        let candidate = renameDraft
        if store.renameTab(tab, to: candidate) {
            withAnimation(.snappy(duration: 0.15)) {
                renamingTabID = nil
            }
            renameDraft = ""
            renameInitial = ""
            store.dispatchEditorAction(.focusEditor)
        }
    }

    private func cancelRename() {
        withAnimation(.snappy(duration: 0.15)) {
            renamingTabID = nil
        }
        renameDraft = ""
        renameInitial = ""
        store.dispatchEditorAction(.focusEditor)
    }

    // MARK: - Swiss Header Controls

    private var newTabSwissButton: some View {
        SwissHeaderIconButton(
            systemImage: "plus",
            isActive: false,
            activeStyle: .solidSage,
            tooltip: "Yeni Sekme (⌘N)"
        ) {
            withAnimation(.snappy(duration: 0.16)) {
                _ = store.addNewTab()
            }
        }
    }

    private var trailingUtilityCluster: some View {
        HStack(spacing: 5) {
            SwissHeaderIconButton(
                systemImage: "magnifyingglass",
                isActive: store.isFindBarVisible,
                activeStyle: .solidSage,
                tooltip: "Bul (⌘F)"
            ) {
                if store.isFindBarVisible {
                    store.closeFindBar()
                } else {
                    store.showFindBar(replaceExpanded: false)
                }
            }

            SwissHeaderIconButton(
                systemImage: "text.word.spacing",
                isActive: store.wordWrap,
                activeStyle: .tintedLinen,
                tooltip: "Sözcük Kaydırma (⌥Z)"
            ) {
                store.wordWrap.toggle()
            }

            SettingsLink {
                SwissHeaderButtonChrome(
                    systemImage: "gearshape",
                    isActive: false,
                    isHovered: false,
                    activeStyle: .solidSage
                )
            }
            .buttonStyle(.plain)
            .help("Ayarlar (⌘,)")
        }
    }

    private func revealInFinder(_ tab: DocumentTab) {
        if let url = tab.fileURL {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    private func hasTabsToRight(of tab: DocumentTab) -> Bool {
        guard let idx = store.tabs.firstIndex(where: { $0.id == tab.id }) else { return false }
        return idx + 1 < store.tabs.count
    }

    private func installMiddleClickMonitor() {
        guard middleClickMonitor == nil else { return }
        middleClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .otherMouseUp) { event in
            if event.buttonNumber == 2,
               let targetID = hoveredTabID,
               let tab = store.tabs.first(where: { $0.id == targetID }),
               event.window === store.hostWindow {
                _ = store.closeTab(tab)
                return nil
            }
            return event
        }
    }

    private func removeMiddleClickMonitor() {
        if let middleClickMonitor {
            NSEvent.removeMonitor(middleClickMonitor)
            self.middleClickMonitor = nil
        }
    }
}

// MARK: - Swiss Header Icon Button

private enum SwissHeaderActiveStyle {
    case solidSage
    case tintedLinen
}

private struct SwissHeaderIconButton: View {
    let systemImage: String
    let isActive: Bool
    let activeStyle: SwissHeaderActiveStyle
    let tooltip: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            SwissHeaderButtonChrome(
                systemImage: systemImage,
                isActive: isActive,
                isHovered: isHovered,
                activeStyle: activeStyle
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(tooltip)
    }
}

private struct SwissHeaderButtonChrome: View {
    let systemImage: String
    let isActive: Bool
    let isHovered: Bool
    let activeStyle: SwissHeaderActiveStyle

    private var backgroundColor: Color {
        if isActive {
            switch activeStyle {
            case .solidSage: return KadmosTheme.sageAccent
            case .tintedLinen: return KadmosTheme.surfaceLinen
            }
        }
        return isHovered ? KadmosTheme.surfaceHover : KadmosTheme.cardIvory
    }

    private var foregroundColor: Color {
        if isActive {
            switch activeStyle {
            case .solidSage: return KadmosTheme.sageAccentFg
            case .tintedLinen: return KadmosTheme.sageAccent
            }
        }
        return isHovered ? KadmosTheme.textCharcoal : KadmosTheme.textMuted
    }

    private var borderColor: Color {
        if isActive {
            switch activeStyle {
            case .solidSage: return KadmosTheme.sageAccent
            case .tintedLinen: return KadmosTheme.sageAccent.opacity(0.65)
            }
        }
        return KadmosTheme.borderWarm
    }

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 11.5, weight: .bold))
            .foregroundColor(foregroundColor)
            .frame(width: 28, height: 28)
            .background(backgroundColor)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(borderColor, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .contentShape(RoundedRectangle(cornerRadius: 4))
    }
}

// MARK: - Swiss Tab Item

private struct SwissTabItemView: View {
    let tab: DocumentTab
    let isActive: Bool
    let isSingleTab: Bool
    let isHovered: Bool
    let isRenaming: Bool
    @Binding var renameDraft: String
    let renameInitial: String
    let canCloseOthers: Bool
    let hasTabsToRight: Bool

    let onSelect: () -> Void
    let onBeginRename: () -> Void
    let onCommitRename: () -> Void
    let onCancelRename: () -> Void
    let onClose: () -> Void
    let onCloseOthers: () -> Void
    let onCloseRight: () -> Void
    let onDuplicate: () -> Void
    let onMoveToNewWindow: () -> Void
    let onRevealInFinder: () -> Void

    @State private var isCloseHovered = false

    private var trimmedDraft: String {
        renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasPendingRenameChange: Bool {
        !trimmedDraft.isEmpty && trimmedDraft != renameInitial
    }

    private var tabBackground: Color {
        if isActive {
            return KadmosTheme.cardIvory
        }
        return isHovered ? KadmosTheme.surfaceHover : KadmosTheme.surfaceLinen
    }

    private var tabBorderColor: Color {
        if isRenaming {
            return KadmosTheme.sageAccent
        }
        return KadmosTheme.borderWarm
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                if isRenaming {
                    inlineRenameContent
                } else {
                    standardTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if isActive && !isRenaming {
                Rectangle()
                    .fill(KadmosTheme.sageAccent)
                    .frame(height: 2)
            }
        }
        .background(tabBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(tabBorderColor, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .contentShape(RoundedRectangle(cornerRadius: 4))
        .onTapGesture {
            if !isActive {
                onSelect()
            }
        }
        .contextMenu {
            Button("Adını Değiştir…", action: onBeginRename)
                .disabled(tab.isReadOnlyLargeMode)

            Divider()

            Button("Kapat", action: onClose)
            Button("Diğerlerini Kapat", action: onCloseOthers)
                .disabled(!canCloseOthers)
            Button("Sağdakileri Kapat", action: onCloseRight)
                .disabled(!hasTabsToRight)

            Divider()

            Button("Sekmeyi Çoğalt", action: onDuplicate)
            Button("Yeni Pencereye Taşı", action: onMoveToNewWindow)
                .disabled(!canCloseOthers)

            if tab.fileURL != nil {
                Divider()
                Button("Finder'da Göster", action: onRevealInFinder)
            }
        }
    }

    private var standardTabContent: some View {
        HStack(spacing: 6) {
            Image(systemName: tab.isReadOnlyLargeMode ? "doc.text.magnifyingglass" : "doc.text")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(isActive ? KadmosTheme.sageAccent : KadmosTheme.textSubtle)

            Text(tab.displayTitle)
                .font(KadmosTheme.font(size: 13, weight: isActive ? .bold : .regular))
                .foregroundColor(isActive ? KadmosTheme.textCharcoal : KadmosTheme.textMuted)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    if isActive && !tab.isReadOnlyLargeMode {
                        onBeginRename()
                    } else {
                        onSelect()
                    }
                }
                .help(isActive && !tab.isReadOnlyLargeMode ? "Dosya adını ve uzantısını değiştirmek için tıklayın" : tab.displayTitle)

            closeOrDirtySlot
        }
        .padding(.leading, 9)
        .padding(.trailing, 6)
    }

    private var inlineRenameContent: some View {
        HStack(spacing: 6) {
            Image(systemName: "pencil")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(KadmosTheme.sageAccent)

            InlineRenameTextField(
                text: $renameDraft,
                onSubmit: onCommitRename,
                onCancel: onCancelRename
            )
            .frame(maxWidth: .infinity)

            if hasPendingRenameChange {
                Button(action: onCommitRename) {
                    Label("Onayla", systemImage: "checkmark")
                        .font(KadmosTheme.font(size: 10.5, weight: .bold))
                        .foregroundColor(KadmosTheme.sageAccentFg)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(KadmosTheme.sageAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                }
                .buttonStyle(.plain)
                .transition(.scale(scale: 0.92).combined(with: .opacity))
                .help("Yeni adı onayla (↩)")
            }

            Button(action: onCancelRename) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(KadmosTheme.textMuted)
                    .frame(width: 18, height: 18)
                    .background(KadmosTheme.surfaceLinen)
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(KadmosTheme.borderWarm, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            }
            .buttonStyle(.plain)
            .help("İptal (Esc)")
        }
        .padding(.horizontal, 8)
        .animation(.snappy(duration: 0.15), value: hasPendingRenameChange)
    }

    @ViewBuilder
    private var closeOrDirtySlot: some View {
        let showClose = isHovered || isCloseHovered || (!isSingleTab && isActive && !tab.isDirty) || (isActive && !tab.isDirty)
        Button(action: onClose) {
            ZStack {
                if tab.isDirty && !isHovered && !isCloseHovered {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(isActive ? KadmosTheme.sageAccent : KadmosTheme.textMuted)
                        .frame(width: 6, height: 6)
                } else {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(isCloseHovered ? KadmosTheme.textCharcoal : KadmosTheme.textMuted)
                        .opacity(showClose ? 0.95 : 0.0)
                }
            }
            .frame(width: 18, height: 18)
            .background(isCloseHovered ? KadmosTheme.surfaceHover : Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .stroke(isCloseHovered ? KadmosTheme.borderWarm : Color.clear, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 3))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isCloseHovered = hovering
        }
        .help("Sekmeyi Kapat (⌘W)")
    }
}

// MARK: - Inline NSTextField for Immediate Focus & Return/Esc Handling

private struct InlineRenameTextField: NSViewRepresentable {
    @Binding var text: String
    let onSubmit: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onSubmit: onSubmit, onCancel: onCancel)
    }

    func makeNSView(context: Context) -> FocusAutoSelectTextField {
        let field = FocusAutoSelectTextField(string: text)
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = KadmosTheme.nsFont(size: 12.5, weight: .bold)
        field.textColor = KadmosTheme.nsTextCharcoal
        field.lineBreakMode = .byTruncatingMiddle
        field.usesSingleLineMode = true
        field.maximumNumberOfLines = 1
        field.delegate = context.coordinator
        field.placeholderString = "dosya.txt"
        return field
    }

    func updateNSView(_ nsView: FocusAutoSelectTextField, context: Context) {
        context.coordinator.text = $text
        context.coordinator.onSubmit = onSubmit
        context.coordinator.onCancel = onCancel
        nsView.font = KadmosTheme.nsFont(size: 12.5, weight: .bold)
        nsView.textColor = KadmosTheme.nsTextCharcoal
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
    }

    @MainActor
    final class FocusAutoSelectTextField: NSTextField {
        private var didFocusOnce = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard !didFocusOnce, let window else { return }
            didFocusOnce = true
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window else { return }
                window.makeFirstResponder(self)
                self.selectText(nil)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>
        var onSubmit: () -> Void
        var onCancel: () -> Void

        init(text: Binding<String>, onSubmit: @escaping () -> Void, onCancel: @escaping () -> Void) {
            self.text = text
            self.onSubmit = onSubmit
            self.onCancel = onCancel
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            let value = field.stringValue
            if text.wrappedValue != value {
                text.wrappedValue = value
            }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                onSubmit()
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                onCancel()
                return true
            }
            return false
        }
    }
}

// MARK: - Drag-to-Reorder Drop Delegate

private struct TabReorderDropDelegate: DropDelegate {
    let targetTabID: UUID
    @Binding var draggingTabID: UUID?
    let store: WindowTabStore

    func dropEntered(info: DropInfo) {
        guard let draggingTabID, draggingTabID != targetTabID else { return }
        withAnimation(.snappy(duration: 0.16)) {
            store.moveTab(id: draggingTabID, toTab: targetTabID)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingTabID = nil
        return true
    }
}
