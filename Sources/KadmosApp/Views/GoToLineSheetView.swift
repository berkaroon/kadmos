import SwiftUI

/// Compact Swiss Sage Go-To-Line sheet (`⌘L`) jumping directly to a 1-based line number.
public struct GoToLineSheetView: View {
    public let store: WindowTabStore
    @Environment(\.dismiss) private var dismiss

    @State private var lineInput: String = ""
    @State private var errorMessage: String?
    @FocusState private var isInputFocused: Bool

    public init(store: WindowTabStore) {
        self.store = store
    }

    public var body: some View {
        let tab = store.activeTab
        let totalLines = max(1, tab?.stats.lineCount ?? 1)
        let currentLine = tab?.cursorPosition.line ?? 1

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.right.to.line")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(KadmosTheme.sageAccent)
                Text("Satıra Git")
                    .font(KadmosTheme.font(size: 16, weight: .bold))
                    .foregroundColor(KadmosTheme.textCharcoal)
            }

            Rectangle()
                .fill(KadmosTheme.borderWarm)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 6) {
                Text("Satır numarası (1 – \(totalLines)):")
                    .font(KadmosTheme.font(size: 12.5))
                    .foregroundColor(KadmosTheme.textMuted)

                TextField("Satır numarası", text: $lineInput)
                    .textFieldStyle(.plain)
                    .font(KadmosTheme.mono(size: 13))
                    .monospacedDigit()
                    .foregroundColor(KadmosTheme.textCharcoal)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(KadmosTheme.canvasCream)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(KadmosTheme.gridStrong, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .focused($isInputFocused)
                    .onSubmit {
                        submit(maxLine: totalLines)
                    }

                if let errorMessage {
                    Text(errorMessage)
                        .font(KadmosTheme.font(size: 11.5))
                        .foregroundColor(KadmosTheme.deleteRoseFg)
                }
            }

            Rectangle()
                .fill(KadmosTheme.borderWarm)
                .frame(height: 1)

            HStack(spacing: 8) {
                Spacer()
                Button("İptal") {
                    dismiss()
                }
                .buttonStyle(
                    KadmosSwissButtonStyle(
                        bg: KadmosTheme.surfaceLinen,
                        fg: KadmosTheme.textCharcoal,
                        border: KadmosTheme.borderWarm,
                        fontSize: 12.5,
                        horizontalPadding: 14,
                        verticalPadding: 6
                    )
                )
                .keyboardShortcut(.cancelAction)

                Button("Git") {
                    submit(maxLine: totalLines)
                }
                .buttonStyle(
                    KadmosSwissButtonStyle(
                        bg: KadmosTheme.sageAccent,
                        fg: KadmosTheme.sageAccentFg,
                        fontSize: 12.5,
                        horizontalPadding: 16,
                        verticalPadding: 6
                    )
                )
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 340)
        .background(KadmosTheme.cardIvory)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(KadmosTheme.borderWarm, lineWidth: 1)
        )
        .preferredColorScheme(KadmosTheme.colorScheme)
        .onAppear {
            lineInput = "\(currentLine)"
            isInputFocused = true
        }
    }

    private func submit(maxLine: Int) {
        let trimmed = lineInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let targetLine = Int(trimmed), targetLine >= 1, targetLine <= maxLine else {
            errorMessage = "Lütfen 1 ile \(maxLine) arasında geçerli bir satır numarası girin."
            return
        }
        if store.goToLine(targetLine) {
            dismiss()
        } else {
            errorMessage = "Satır konumu hesaplanamadı."
        }
    }
}
