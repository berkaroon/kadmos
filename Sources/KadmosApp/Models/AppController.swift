import AppKit
import Foundation
import KadmosCore
import Observation
import SwiftUI

/// Central application coordinator owning open window tab stores, `SessionVault` persistence,
/// `kadmos://` URL routing (`SECURITY.md` §5), and open/save panels.
@Observable
@MainActor
public final class AppController {
    public static let shared = AppController()

    public let sessionVault = SessionVault()
    public private(set) var windows: [WindowTabStore] = []
    public var activeWindowID: UUID?

    @ObservationIgnored private var windowControllers: [UUID: KadmosWindowController] = [:]
    @ObservationIgnored private var aboutWindowController: NSWindowController?
    @ObservationIgnored private var sessionSaveTask: Task<Void, Never>?
    @ObservationIgnored private var hasAttemptedInitialRestore = false
    @ObservationIgnored private var hasCheckedDefaultEditorPrompt = false

    private init() {}

    /// Currently active `WindowTabStore` (key window first, then `activeWindowID`, then first window).
    public var activeWindowStore: WindowTabStore? {
        if let keyWindow = NSApp?.keyWindow,
           let match = windows.first(where: { $0.hostWindow === keyWindow }) {
            return match
        }
        if let activeWindowID,
           let match = windows.first(where: { $0.windowID == activeWindowID }) {
            return match
        }
        return windows.first
    }

    /// Activates the application, unhides if hidden, and brings all windows forward (TextEdit-like behavior).
    public func activateApplication() {
        NSApp?.unhide(nil)
        NSRunningApplication.current.activate(options: [.activateAllWindows])
        NSApp?.activate()
        NSApp?.activate(ignoringOtherApps: true)
    }

    /// Opens the initial editor window on normal launch if `application(_:open:)` did not already open one.
    public func openInitialWindowIfNeeded() {
        if let existing = activeWindowStore ?? windows.first {
            bringWindowToFront(existing)
            return
        }

        if !hasAttemptedInitialRestore {
            hasAttemptedInitialRestore = true
            if KadmosSettings.shared.startupBehavior == .continuePreviousSession,
               let restored = restoreSessionIntoStore() {
                openWindow(for: restored)
                return
            }
        }

        let fresh = WindowTabStore(settings: KadmosSettings.shared, createInitialTab: true)
        openWindow(for: fresh)
    }

    /// Shows a one-time-per-launch prompt asking whether Kadmos should become the default plain-text editor.
    public func promptForDefaultEditorIfNeededOnLaunch() {
        guard !hasCheckedDefaultEditorPrompt else { return }
        hasCheckedDefaultEditorPrompt = true

        guard KadmosSettings.shared.promptForDefaultEditorOnLaunch else { return }
        guard Bundle.main.bundleURL.pathExtension.lowercased() == "app" else { return }

        DefaultEditorManager.shared.refreshStatus()
        guard !DefaultEditorManager.shared.isDefaultForAllBasicTextTypes else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self else { return }
            DefaultEditorManager.shared.refreshStatus()
            guard !DefaultEditorManager.shared.isDefaultForAllBasicTextTypes else { return }
            self.presentDefaultEditorPrompt()
        }
    }

    /// Presents the native alert asking to set Kadmos as the default plain-text editor.
    public func presentDefaultEditorPrompt() {
        activateApplication()

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "Varsayılan metin düzenleyici olarak ayarlansın mı?"
        alert.informativeText = "Kadmos varsayılan metin düzenleyici olarak ayarlandığında temel metin dosyalarının tamamı (\(DefaultEditorManager.coveredExtensionsSummary)) çift tıkladığınızda doğrudan Kadmos ile açılır."
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Bir daha sorma"
        alert.addButton(withTitle: "Varsayılan Olarak Ayarla")
        alert.addButton(withTitle: "Şimdi Değil")

        let handleResponse: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            if alert.suppressionButton?.state == .on {
                KadmosSettings.shared.promptForDefaultEditorOnLaunch = false
            }
            guard response == .alertFirstButtonReturn else { return }
            Task { @MainActor [weak self] in
                let result = await DefaultEditorManager.shared.setAsDefaultForBasicTextFiles()
                self?.presentDefaultEditorResultAlert(result)
            }
        }

        if let hostWindow = activeWindowStore?.hostWindow ?? windows.first?.hostWindow {
            alert.beginSheetModal(for: hostWindow, completionHandler: handleResponse)
        } else {
            handleResponse(alert.runModal())
        }
    }

    /// Reports the outcome of default plain-text editor registration when triggered by the user.
    public func presentDefaultEditorResultAlert(_ result: DefaultEditorRegistrationResult) {
        let feedback = NSAlert()
        if result.isPartialOrFullSuccess && DefaultEditorManager.shared.isDefaultForPlainText {
            feedback.alertStyle = .informational
            feedback.messageText = "Kadmos varsayılan metin düzenleyici olarak ayarlandı"
            feedback.informativeText = "Temel metin dosyaları (\(DefaultEditorManager.coveredExtensionsSummary)) artık doğrudan Kadmos ile açılacak."
        } else {
            feedback.alertStyle = .warning
            feedback.messageText = "Varsayılan düzenleyici tam olarak ayarlanamadı"
            let detail = result.firstErrorDescription.map { "\n\nAyrıntı: \($0)" } ?? ""
            feedback.informativeText = "macOS varsayılan uygulama değişikliğini kısıtladı. Finder'da bir .txt dosyasına sağ tıklayıp \"Bilgi Ver → Şununla Aç → Kadmos → Tümünü Değiştir\" adımıyla manuel olarak ayarlayabilirsiniz.\(detail)"
        }
        feedback.addButton(withTitle: "Tamam")

        if let hostWindow = activeWindowStore?.hostWindow ?? windows.first?.hostWindow {
            feedback.beginSheetModal(for: hostWindow)
        } else {
            feedback.runModal()
        }
    }

    /// Synchronously creates and presents a native `KadmosWindowController` for `store`.
    public func openWindow(for store: WindowTabStore) {
        let anchor = activeWindowStore?.hostWindow
        registerWindowStore(store)
        let controller = KadmosWindowController(
            store: store,
            settings: KadmosSettings.shared,
            cascadingFrom: anchor
        )
        windowControllers[store.windowID] = controller
        controller.showWindow(nil)
        bringWindowToFront(store)
    }

    /// Presents the native "Kadmos Hakkında" window (only when explicitly requested from the menu).
    public func showAboutWindow() {
        if let existing = aboutWindowController?.window {
            existing.appearance = KadmosSettings.shared.themeMode.nsAppearance
            existing.backgroundColor = KadmosTheme.nsCanvasCream
            activateApplication()
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let hosting = NSHostingController(rootView: AboutKadmosView())
        let window = NSWindow(contentViewController: hosting)
        window.title = "Kadmos Hakkında"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.appearance = KadmosSettings.shared.themeMode.nsAppearance
        window.backgroundColor = KadmosTheme.nsCanvasCream
        window.center()

        let controller = NSWindowController(window: window)
        aboutWindowController = controller
        activateApplication()
        controller.showWindow(nil)
        window.makeKeyAndOrderFront(nil)
    }

    /// Synchronously applies the active Swiss theme across `NSApp`, all windows, and all editor views.
    public func applyThemeToAllWindows(_ mode: AppThemeMode = KadmosSettings.shared.themeMode) {
        KadmosTheme.setTheme(mode)
        let appearance = mode.nsAppearance
        NSApp?.appearance = appearance
        let windowBg = KadmosTheme.nsCanvasCream

        var visitedWindows: [NSWindow] = []
        if let appWindows = NSApp?.windows {
            visitedWindows.append(contentsOf: appWindows)
        }
        if let aboutWin = aboutWindowController?.window,
           !visitedWindows.contains(where: { $0 === aboutWin }) {
            visitedWindows.append(aboutWin)
        }
        for store in windows {
            if let hostWin = store.hostWindow,
               !visitedWindows.contains(where: { $0 === hostWin }) {
                visitedWindows.append(hostWin)
            }
        }

        for window in visitedWindows {
            window.appearance = appearance
            window.backgroundColor = windowBg
            if let contentView = window.contentView {
                refreshThemeRecursively(in: contentView)
            }
            window.invalidateShadow()
        }
    }

    private func refreshThemeRecursively(in view: NSView) {
        if let textView = view as? KadmosTextView {
            textView.applyTheme(force: true)
        } else if let ruler = view as? KadmosLineNumberRulerView {
            ruler.needsDisplay = true
        } else if let scrollView = view as? NSScrollView {
            scrollView.backgroundColor = KadmosTheme.nsCardIvory
            scrollView.contentView.backgroundColor = KadmosTheme.nsCardIvory
            scrollView.verticalRulerView?.needsDisplay = true
        }
        view.needsDisplay = true
        for subview in view.subviews {
            refreshThemeRecursively(in: subview)
        }
    }

    /// Activates Kadmos, unminiaturizes if needed, orders the target window to front, and focuses the editor.
    public func bringWindowToFront(_ store: WindowTabStore) {
        activateApplication()
        guard let window = store.hostWindow else { return }
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
        store.dispatchEditorAction(.focusEditor)

        DispatchQueue.main.async { [weak self, weak window, weak store] in
            guard let self, let window, let store else { return }
            self.activateApplication()
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.makeKeyAndOrderFront(nil)
            store.dispatchEditorAction(.focusEditor)
        }
    }

    public func registerWindowStore(_ store: WindowTabStore) {
        if !windows.contains(where: { $0.windowID == store.windowID }) {
            windows.append(store)
        }
        store.onSessionMutated = { [weak self] in
            self?.scheduleSessionPersist()
        }
        activeWindowID = store.windowID
    }

    public func unregisterWindowController(_ controller: KadmosWindowController) {
        windowControllers.removeValue(forKey: controller.store.windowID)
        unregisterWindowStore(controller.store)
    }

    public func unregisterWindowStore(_ store: WindowTabStore) {
        windows.removeAll { $0.windowID == store.windowID }
        if activeWindowID == store.windowID {
            activeWindowID = windows.first?.windowID
        }
        scheduleSessionPersist()
    }

    /// Opens a brand-new editor window (`⌘⇧N`).
    public func openNewWindow() {
        let store = WindowTabStore(settings: KadmosSettings.shared, createInitialTab: true)
        openWindow(for: store)
    }

    /// Moves `tab` out of `sourceStore` into a newly spawned window.
    public func moveTabToNewWindow(_ tab: DocumentTab, from sourceStore: WindowTabStore) {
        guard let detached = sourceStore.detachTabForNewWindow(tab) else { return }
        let newStore = WindowTabStore(settings: KadmosSettings.shared, createInitialTab: false)
        newStore.insertRestoredTab(detached, select: true)
        openWindow(for: newStore)
        scheduleSessionPersist()
    }

    /// Presents the macOS Powerbox Open panel (`⌘O`).
    public func presentOpenPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.title = "Dosya Aç"

        guard panel.runModal() == .OK else { return }
        openFilesFromFinderOrSystem(panel.urls)
    }

    /// Opens files delivered by Finder, Open panel, or Drag & Drop according to `openFilesTarget`.
    public func openFilesFromFinderOrSystem(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        hasAttemptedInitialRestore = true
        activateApplication()

        switch KadmosSettings.shared.openFilesTarget {
        case .newTab:
            if let existing = activeWindowStore {
                for url in urls {
                    existing.openFile(url: url)
                }
                existing.pruneEmptyPristineUntitledTabs()
                bringWindowToFront(existing)
            } else {
                let fresh = WindowTabStore(settings: KadmosSettings.shared, createInitialTab: false)
                for url in urls {
                    fresh.openFile(url: url)
                }
                if fresh.tabs.isEmpty {
                    _ = fresh.addNewTab(select: true)
                } else {
                    fresh.pruneEmptyPristineUntitledTabs()
                }
                openWindow(for: fresh)
            }

        case .newWindow:
            if let existing = activeWindowStore,
               existing.tabs.count == 1,
               existing.tabs[0].isEmptyPristineUntitled {
                existing.openFile(url: urls[0])
                existing.pruneEmptyPristineUntitledTabs()
                bringWindowToFront(existing)
                for extraURL in urls.dropFirst() {
                    openURLInDedicatedNewWindow(extraURL)
                }
            } else {
                for url in urls {
                    openURLInDedicatedNewWindow(url)
                }
            }
        }
    }

    private func openURLInDedicatedNewWindow(_ url: URL) {
        activateApplication()
        let store = WindowTabStore(settings: KadmosSettings.shared, createInitialTab: false)
        store.openFile(url: url)
        if store.tabs.isEmpty {
            _ = store.addNewTab(select: true)
        }
        openWindow(for: store)
    }

    /// Opens a recent file entry using its stored security-scoped bookmark (`SECURITY.md` §2.4).
    public func openRecentEntry(_ entry: RecentFileEntry) {
        guard let resolvedURL = BookmarkStore.shared.resolveAndAccess(entry: entry) else {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "\"\(entry.displayName)\" açılamadı"
            alert.informativeText = "Dosya yer imi artık geçerli değil veya dosya taşınmış olabilir."
            alert.runModal()
            BookmarkStore.shared.removeRecentFile(id: entry.id)
            return
        }

        let targetStore = ensureTargetWindowStore()
        targetStore.openFile(url: resolvedURL, asEncoding: nil, bookmarkData: entry.bookmarkData)
        bringWindowToFront(targetStore)
    }

    /// Handles validated `kadmos://` external URLs with strict user confirmation (`SECURITY.md` §5).
    public func handleIncomingURL(_ url: URL) {
        switch URLRouteValidator.validate(url) {
        case .failure(let error):
            KadmosLogger.warning(.security, message: "Blocked invalid kadmos:// URL route (\(String(describing: error)))")

        case .success(.newDocument(let directory)):
            presentNewDocumentSavePanel(preselectedDirectory: directory)

        case .success(.openRequest(let fileURL)):
            guard let fileURL else {
                presentOpenPanel()
                return
            }
            confirmAndOpenRouteFile(fileURL)
        }
    }

    /// Presents a Powerbox `NSSavePanel` pre-directed to the right-clicked folder; never writes without consent (`SECURITY.md` §5).
    private func presentNewDocumentSavePanel(preselectedDirectory: URL?) {
        activateApplication()

        let panel = NSSavePanel()
        panel.title = "Yeni Kadmos Belgesi Oluştur"
        panel.prompt = "Oluştur ve Aç"
        panel.nameFieldStringValue = "Yeni Belge.txt"
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        if let preselectedDirectory {
            panel.directoryURL = preselectedDirectory
        }

        guard panel.runModal() == .OK, let destinationURL = panel.url else {
            return
        }

        do {
            try DocumentSecurity.atomicSave(data: Data(), to: destinationURL)
            let store = ensureTargetWindowStore()
            store.openFile(url: destinationURL)
            bringWindowToFront(store)
        } catch {
            let store = ensureTargetWindowStore()
            store.alertMessage = KadmosAlert(
                title: "Yeni Belge Oluşturulamadı",
                message: error.localizedDescription
            )
        }
    }

    /// Requires explicit user confirmation before opening a path passed via `kadmos://open-request`.
    private func confirmAndOpenRouteFile(_ fileURL: URL) {
        activateApplication()

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "\"\(fileURL.lastPathComponent)\" dosyasını Kadmos ile açmak istiyor musunuz?"
        alert.informativeText = "Harici bir bağlantı bu dosyayı açma isteği gönderdi:\n\(fileURL.path)"
        alert.addButton(withTitle: "Dosyayı Aç")
        let cancelBtn = alert.addButton(withTitle: "İptal")
        cancelBtn.keyEquivalent = "\u{1b}"

        guard alert.runModal() == .alertFirstButtonReturn else {
            return
        }

        // In App Sandbox, Powerbox permission may not yet exist for an arbitrary URL-scheme path.
        // Try opening directly if already permitted (e.g. matching recent bookmark), else guide user via NSOpenPanel.
        if let existingRecent = BookmarkStore.shared.recentFiles.first(where: { $0.path == fileURL.path }) {
            openRecentEntry(existingRecent)
            return
        }

        if FileManager.default.isReadableFile(atPath: fileURL.path) {
            let store = ensureTargetWindowStore()
            store.openFile(url: fileURL)
            bringWindowToFront(store)
            return
        }

        let panel = NSOpenPanel()
        panel.title = "Dosya Erişimini Onayla"
        panel.prompt = "Aç"
        panel.directoryURL = fileURL.deletingLastPathComponent()
        panel.allowsMultipleSelection = false
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let selected = panel.url {
            let store = ensureTargetWindowStore()
            store.openFile(url: selected)
            bringWindowToFront(store)
        }
    }

    // MARK: - Session Persistence & Restoration

    public func scheduleSessionPersist() {
        sessionSaveTask?.cancel()
        sessionSaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, let self else { return }
            self.persistSessionNow()
        }
    }

    public func persistSessionNow() {
        sessionSaveTask?.cancel()
        sessionSaveTask = nil

        guard KadmosSettings.shared.startupBehavior == .continuePreviousSession else {
            return
        }

        let rawTabs = windows.flatMap(\.tabs)
        let hasSubstantiveTab = rawTabs.contains { !$0.isEmptyPristineUntitled }
        let allTabs = hasSubstantiveTab ? rawTabs.filter { !$0.isEmptyPristineUntitled } : rawTabs
        var snapshots: [SessionTabSnapshot] = []
        snapshots.reserveCapacity(allTabs.count)

        for tab in allTabs {
            // Do not store streaming (>1 GB) buffer chunks in drafts.
            var draftFilename: String? = nil
            if !tab.isReadOnlyLargeMode && (tab.isDirty || (tab.fileURL == nil && (!tab.text.isEmpty || tab.customFilename != nil))) {
                draftFilename = try? sessionVault.saveDraft(text: tab.text, forTabID: tab.id)
            }

            let cursorLoc = tab.selectedRange.location == NSNotFound ? 0 : tab.selectedRange.location
            let snap = SessionTabSnapshot(
                id: tab.id,
                filePath: tab.fileURL?.path,
                bookmarkData: tab.bookmarkData,
                untitledNumber: tab.untitledNumber,
                encoding: tab.encoding,
                lineEnding: tab.lineEnding,
                isDirty: tab.isDirty,
                cursorLocation: cursorLoc,
                zoomPercent: tab.zoomPercent,
                draftFilename: draftFilename,
                customFilename: tab.customFilename
            )
            snapshots.append(snap)
        }

        let activeID = activeWindowStore?.activeTab?.id ?? allTabs.first?.id
        let snapshot = SessionSnapshot(activeTabID: activeID, tabs: snapshots)
        do {
            try sessionVault.saveSnapshot(snapshot)
        } catch {
            KadmosLogger.error(.session, message: "Failed to persist session snapshot", error: error)
        }
    }

    /// Handles `NSApplicationDelegate.applicationShouldTerminate` cleanly according to `startupBehavior`.
    public func handleApplicationShouldTerminate() -> NSApplication.TerminateReply {
        if KadmosSettings.shared.startupBehavior == .continuePreviousSession {
            persistSessionNow()
            return .terminateNow
        }

        for store in windows {
            if !store.confirmCloseAllTabsForWindowClose() {
                return .terminateCancel
            }
        }
        return .terminateNow
    }

    /// Removes all persisted session metadata and unsaved draft files (`SECURITY.md` §6).
    public func clearAllSessionData() {
        sessionSaveTask?.cancel()
        sessionSaveTask = nil
        do {
            try sessionVault.clearAll()
        } catch {
            KadmosLogger.error(.session, message: "Failed to clear SessionVault", error: error)
        }
    }

    // MARK: - Private Helpers

    private func ensureTargetWindowStore(createInitialTab: Bool = true) -> WindowTabStore {
        if let active = activeWindowStore {
            return active
        }
        let fresh = WindowTabStore(settings: KadmosSettings.shared, createInitialTab: createInitialTab)
        openWindow(for: fresh)
        return fresh
    }

    private func restoreSessionIntoStore() -> WindowTabStore? {
        guard let snapshot = try? sessionVault.loadSnapshot(), !snapshot.tabs.isEmpty else {
            return nil
        }

        let store = WindowTabStore(settings: KadmosSettings.shared, createInitialTab: false)
        for item in snapshot.tabs {
            if let restored = buildTabFromSnapshot(item) {
                store.insertRestoredTab(restored, select: item.id == snapshot.activeTabID)
            }
        }
        store.pruneEmptyPristineUntitledTabs()

        guard !store.tabs.isEmpty else { return nil }
        if let activeID = snapshot.activeTabID,
           store.tabs.contains(where: { $0.id == activeID }) {
            store.activeTabID = activeID
        } else {
            store.activeTabID = store.tabs.first?.id
        }
        return store
    }

    private func buildTabFromSnapshot(_ snap: SessionTabSnapshot) -> DocumentTab? {
        // Case 1: Draft buffer exists (unsaved untitled or dirty modified file).
        if let draftName = snap.draftFilename,
           let draftText = try? sessionVault.loadDraft(filename: draftName) {
            let fileURL = snap.filePath.map { URL(fileURLWithPath: $0) }
            let clampedCursor = max(0, min(snap.cursorLocation, (draftText as NSString).length))
            let tab = DocumentTab(
                id: snap.id,
                fileURL: fileURL,
                untitledNumber: snap.untitledNumber,
                customFilename: snap.customFilename,
                text: draftText,
                encoding: snap.encoding,
                lineEnding: snap.lineEnding,
                isDirty: snap.isDirty,
                zoomPercent: snap.zoomPercent,
                selectedRange: NSRange(location: clampedCursor, length: 0),
                bookmarkData: snap.bookmarkData
            )
            tab.refreshTrojanFindings(enabled: KadmosSettings.shared.highlightTrojanChars)
            return tab
        }

        // Case 2: Clean file-backed tab — reload via security-scoped bookmark (`SECURITY.md` §2.4).
        if let bookmarkData = snap.bookmarkData {
            do {
                let (payload, decoded, lineEnding): (OpenedDocumentPayload, DecodedTextResult?, KadmosLineEnding) =
                    try BookmarkStore.shared.withScopedAccess(to: bookmarkData) { scopedURL in
                        let overrideEnc: KadmosTextEncoding? = snap.encoding != .utf8 ? snap.encoding : nil
                        let payload = try DocumentSecurity.openDocument(at: scopedURL, overrideEncoding: overrideEnc)
                        return (payload, payload.decoded, payload.detectedLineEnding)
                    }

                if case .streamingReadOnly = payload.tier {
                    let tab = DocumentTab(
                        id: snap.id,
                        fileURL: payload.canonicalURL,
                        untitledNumber: nil,
                        text: "",
                        encoding: .utf8,
                        lineEnding: .lf,
                        isDirty: false,
                        zoomPercent: snap.zoomPercent,
                        largeFileTier: payload.tier,
                        streamingReader: payload.streamingReader,
                        bookmarkData: bookmarkData
                    )
                    return tab
                }

                if let decoded {
                    let clampedCursor = max(0, min(snap.cursorLocation, (decoded.text as NSString).length))
                    let tab = DocumentTab(
                        id: snap.id,
                        fileURL: payload.canonicalURL,
                        untitledNumber: nil,
                        text: decoded.text,
                        encoding: decoded.encoding,
                        lineEnding: lineEnding,
                        isDirty: false,
                        zoomPercent: snap.zoomPercent,
                        selectedRange: NSRange(location: clampedCursor, length: 0),
                        largeFileTier: payload.tier,
                        hasEncodingWarning: decoded.hadInvalidSequences,
                        invalidEncodingCount: decoded.invalidSequenceCount,
                        bookmarkData: bookmarkData
                    )
                    tab.refreshTrojanFindings(enabled: KadmosSettings.shared.highlightTrojanChars)
                    return tab
                }
            } catch {
                KadmosLogger.error(.session, message: "Skipped restoring unreachable file tab", error: error)
                return nil
            }
        }

        // Case 3: Empty untitled tab preserved across session.
        if snap.filePath == nil {
            return DocumentTab(
                id: snap.id,
                fileURL: nil,
                untitledNumber: snap.untitledNumber ?? 1,
                text: "",
                encoding: snap.encoding,
                lineEnding: snap.lineEnding,
                isDirty: false,
                zoomPercent: snap.zoomPercent
            )
        }

        return nil
    }
}
