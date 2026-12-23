import AppKit
import Foundation
import KadmosCore
import Observation
import UniformTypeIdentifiers

/// Result of attempting to register Kadmos as the default application for basic plain-text types.
public struct DefaultEditorRegistrationResult: Sendable {
    public let succeededCount: Int
    public let failedIdentifiers: [String]
    public let firstErrorDescription: String?

    public var isFullSuccess: Bool {
        failedIdentifiers.isEmpty && succeededCount > 0
    }

    public var isPartialOrFullSuccess: Bool {
        succeededCount > 0
    }
}

/// Manages checking and registering Kadmos as the system default plain-text editor via `NSWorkspace`.
@Observable
@MainActor
public final class DefaultEditorManager {
    public static let shared = DefaultEditorManager()

    /// Whether Kadmos is currently registered as the default handler for `public.plain-text` (`.txt`).
    public private(set) var isDefaultForPlainText: Bool = false

    /// Whether Kadmos is registered as the default handler for all core plain-text formats.
    public private(set) var isDefaultForAllBasicTextTypes: Bool = false

    /// Number of core plain-text formats currently handled by Kadmos.
    public private(set) var registeredBasicTypeCount: Int = 0

    /// Total number of core plain-text formats tracked for default status.
    public private(set) var totalBasicTypeCount: Int = 0

    /// Whether a default-registration request is currently in progress.
    public private(set) var isUpdating: Bool = false

    /// Human-readable summary of covered file extensions shown in prompts and Settings.
    public static let coveredExtensionsSummary = ".txt, .text, .md, .log, .json, .yaml, .xml, .csv, .tsv, .ini, .toml"

    /// Core plain-text UTType identifiers registered when the user sets Kadmos as default.
    public static let basicTextTypeIdentifiers: [String] = [
        UTType.plainText.identifier,
        UTType.utf8PlainText.identifier,
        UTType.utf16PlainText.identifier,
        UTType.utf16ExternalPlainText.identifier,
        UTType.text.identifier,
        "com.apple.log",
        UTType.log.identifier,
        "net.daringfireball.markdown",
        UTType.json.identifier,
        UTType.yaml.identifier,
        UTType.xml.identifier,
        UTType.commaSeparatedText.identifier,
        UTType.tabSeparatedText.identifier,
        "com.microsoft.ini",
        "public.toml"
    ]

    /// User-facing primary format UTTypes checked to determine whether all basic text formats open in Kadmos.
    private static let checkedFormatIdentifiers: [String] = [
        UTType.plainText.identifier,
        "com.apple.log",
        "net.daringfireball.markdown",
        UTType.json.identifier,
        UTType.yaml.identifier,
        UTType.xml.identifier,
        UTType.commaSeparatedText.identifier,
        UTType.tabSeparatedText.identifier,
        "com.microsoft.ini",
        "public.toml"
    ]

    private init() {
        refreshStatus()
    }

    /// Resolves non-dynamic `UTType` objects for all core plain-text formats.
    public var basicTextContentTypes: [UTType] {
        var seen = Set<String>()
        var types: [UTType] = []

        for identifier in Self.basicTextTypeIdentifiers {
            guard !seen.contains(identifier),
                  let type = UTType(identifier),
                  !type.isDynamic else {
                continue
            }
            seen.insert(identifier)
            types.append(type)
        }
        return types
    }

    private func isCurrentAppHandler(for contentType: UTType) -> Bool {
        guard let handlerURL = NSWorkspace.shared.urlForApplication(toOpen: contentType) else {
            return false
        }
        let currentBundleID = Bundle.main.bundleIdentifier?.lowercased()
        let handlerBundleID = Bundle(url: handlerURL)?.bundleIdentifier?.lowercased()

        if let currentBundleID, let handlerBundleID {
            return currentBundleID == handlerBundleID
        }
        return handlerURL.standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL
    }

    /// Re-queries LaunchServices to determine whether Kadmos is currently the default handler for basic text files.
    public func refreshStatus() {
        guard Bundle.main.bundleURL.pathExtension.lowercased() == "app" else {
            isDefaultForPlainText = false
            isDefaultForAllBasicTextTypes = false
            registeredBasicTypeCount = 0
            totalBasicTypeCount = Self.checkedFormatIdentifiers.count
            return
        }

        isDefaultForPlainText = isCurrentAppHandler(for: .plainText)

        let checkedTypes = Self.checkedFormatIdentifiers.compactMap { id -> UTType? in
            guard let type = UTType(id), !type.isDynamic else { return nil }
            return type
        }
        let matched = checkedTypes.filter { isCurrentAppHandler(for: $0) }.count
        registeredBasicTypeCount = matched
        totalBasicTypeCount = checkedTypes.count
        isDefaultForAllBasicTextTypes = !checkedTypes.isEmpty && matched == checkedTypes.count
    }

    /// Registers `Bundle.main.bundleURL` as the default editor for all core plain-text content types.
    public func setAsDefaultForBasicTextFiles() async -> DefaultEditorRegistrationResult {
        let appURL = Bundle.main.bundleURL
        guard appURL.pathExtension.lowercased() == "app" else {
            return DefaultEditorRegistrationResult(
                succeededCount: 0,
                failedIdentifiers: [UTType.plainText.identifier],
                firstErrorDescription: "Bu işlem yalnızca derlenmiş Kadmos.app paketinde kullanılabilir."
            )
        }

        isUpdating = true
        defer {
            isUpdating = false
            refreshStatus()
        }

        var succeededCount = 0
        var failedIdentifiers: [String] = []
        var firstErrorDescription: String?

        for contentType in basicTextContentTypes {
            do {
                try await NSWorkspace.shared.setDefaultApplication(at: appURL, toOpen: contentType)
                succeededCount += 1
            } catch {
                failedIdentifiers.append(contentType.identifier)
                if firstErrorDescription == nil {
                    firstErrorDescription = error.localizedDescription
                }
                KadmosLogger.warning(
                    .document,
                    message: "Default handler registration skipped for \(contentType.identifier): \(error.localizedDescription)"
                )
            }
        }

        return DefaultEditorRegistrationResult(
            succeededCount: succeededCount,
            failedIdentifiers: failedIdentifiers,
            firstErrorDescription: firstErrorDescription
        )
    }
}
