import AppKit
import Foundation

/// Swiss-styled line-number gutter (`NSRulerView`) displaying `surfaceLinen` background,
/// `textMuted` tabular line numbers, and a crisp `1px` `borderWarm` divider.
@MainActor
public final class KadmosLineNumberRulerView: NSRulerView {
    private static let lfUnit: unichar = 0x000A
    private static let scanChunkSize = 65_536

    private weak var textView: NSTextView?
    private weak var observedTextStorage: NSTextStorage?
    private var lineStartOffsets: [Int] = [0]
    private var lastIndexedLength: Int = -1
    private var lastCalculatedDigits: Int = 0
    private var lastCalculatedFontSize: CGFloat = 0

    public override var isFlipped: Bool { true }

    public init(textView: NSTextView, scrollView: NSScrollView) {
        self.textView = textView
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        self.clientView = textView
        self.ruleThickness = 42

        scrollView.contentView.postsBoundsChangedNotifications = true
        textView.postsFrameChangedNotifications = true

        attachObservers(textView: textView, scrollView: scrollView)
        rebuildLineIndex()
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Observers & Index Maintenance

    private func attachObservers(textView: NSTextView, scrollView: NSScrollView) {
        let nc = NotificationCenter.default
        nc.addObserver(
            self,
            selector: #selector(handleViewportOrFrameChange(_:)),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
        nc.addObserver(
            self,
            selector: #selector(handleViewportOrFrameChange(_:)),
            name: NSView.frameDidChangeNotification,
            object: textView
        )
        nc.addObserver(
            self,
            selector: #selector(handleThemeDidChange(_:)),
            name: KadmosTheme.themeDidChangeNotification,
            object: nil
        )
        if let storage = textView.textStorage {
            observedTextStorage = storage
            nc.addObserver(
                self,
                selector: #selector(handleTextStorageDidProcessEditing(_:)),
                name: NSTextStorage.didProcessEditingNotification,
                object: storage
            )
        }
    }

    @objc private func handleViewportOrFrameChange(_ notification: Notification) {
        needsDisplay = true
    }

    @objc private func handleThemeDidChange(_ notification: Notification) {
        needsDisplay = true
    }

    @objc private func handleTextStorageDidProcessEditing(_ notification: Notification) {
        guard let storage = notification.object as? NSTextStorage else { return }
        guard storage.editedMask.contains(.editedCharacters) else { return }
        updateLineStarts(for: storage)
        needsDisplay = true
    }

    /// Recomputes all line-start UTF-16 offsets from scratch (called on tab switches / full reloads).
    public func rebuildLineIndex() {
        guard let storage = textView?.textStorage else {
            lineStartOffsets = [0]
            lastIndexedLength = 0
            updateThicknessIfNeeded()
            needsDisplay = true
            return
        }

        let nsText = storage.string as NSString
        let totalLength = nsText.length
        var starts: [Int] = [0]

        if totalLength > 0 {
            var chunk = [unichar](repeating: 0, count: min(Self.scanChunkSize, totalLength))
            var offset = 0
            while offset < totalLength {
                let len = min(Self.scanChunkSize, totalLength - offset)
                nsText.getCharacters(&chunk, range: NSRange(location: offset, length: len))
                for idx in 0..<len where chunk[idx] == Self.lfUnit {
                    starts.append(offset + idx + 1)
                }
                offset += len
            }
        }

        lineStartOffsets = starts
        lastIndexedLength = totalLength
        updateThicknessIfNeeded()
        needsDisplay = true
    }

    /// Incrementally updates `lineStartOffsets` after localized edits so typing stays O(edit) even on huge files.
    private func updateLineStarts(for storage: NSTextStorage) {
        let editedRange = storage.editedRange
        let delta = storage.changeInLength
        let totalLength = storage.length

        if editedRange.location == NSNotFound
            || editedRange.length > 50_000
            || lastIndexedLength < 0
            || (lastIndexedLength + delta) != totalLength {
            rebuildLineIndex()
            return
        }

        let nsText = storage.string as NSString
        let postEditStart = max(0, min(editedRange.location, totalLength))
        let postEditEnd = max(postEditStart, min(NSMaxRange(editedRange), totalLength))
        let preEditEnd = max(postEditStart, postEditEnd - delta)

        let replaceStartIdx = firstLineIndexStrictlyGreaterThan(postEditStart)
        let replaceEndIdx = firstLineIndexStrictlyGreaterThan(preEditEnd)

        var insertedStarts: [Int] = []
        let scanLen = postEditEnd - postEditStart
        if scanLen > 0 {
            var chunk = [unichar](repeating: 0, count: scanLen)
            nsText.getCharacters(&chunk, range: NSRange(location: postEditStart, length: scanLen))
            for idx in 0..<scanLen where chunk[idx] == Self.lfUnit {
                insertedStarts.append(postEditStart + idx + 1)
            }
        }

        lineStartOffsets.replaceSubrange(replaceStartIdx..<replaceEndIdx, with: insertedStarts)
        if delta != 0 {
            let tailStart = replaceStartIdx + insertedStarts.count
            for i in tailStart..<lineStartOffsets.count {
                lineStartOffsets[i] += delta
            }
        }

        lastIndexedLength = totalLength
        updateThicknessIfNeeded()
    }

    public func updateThicknessIfNeeded() {
        let lineCount = max(1, lineStartOffsets.count)
        let digits = max(2, String(lineCount).count)
        let editorSize = textView?.font?.pointSize ?? 14.0

        guard digits != lastCalculatedDigits || abs(editorSize - lastCalculatedFontSize) > 0.2 else {
            return
        }
        lastCalculatedDigits = digits
        lastCalculatedFontSize = editorSize

        let gutterFont = gutterFont(forEditorPointSize: editorSize)
        let sample = String(repeating: "8", count: digits) as NSString
        let width = ceil(sample.size(withAttributes: [.font: gutterFont]).width) + 20.0
        let targetThickness = max(40.0, width)

        if abs(ruleThickness - targetThickness) > 0.5 {
            ruleThickness = targetThickness
        }
    }

    // MARK: - Drawing

    public override func draw(_ dirtyRect: NSRect) {
        drawHashMarksAndLabels(in: dirtyRect)
    }

    public override func drawHashMarksAndLabels(in rect: NSRect) {
        // Gutter surface + 1px warm border
        KadmosTheme.nsSurfaceLinen.setFill()
        rect.fill()

        KadmosTheme.nsBorderWarm.setFill()
        NSRect(x: bounds.width - 1.0, y: rect.minY, width: 1.0, height: rect.height).fill()

        guard let textView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer,
              let textStorage = textView.textStorage else {
            return
        }

        if lastIndexedLength != textStorage.length {
            rebuildLineIndex()
        } else {
            updateThicknessIfNeeded()
        }

        let editorFont = textView.font ?? NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        let labelFont = gutterFont(forEditorPointSize: editorFont.pointSize)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: labelFont,
            .foregroundColor: KadmosTheme.nsTextMuted
        ]
        let defaultLineHeight = layoutManager.defaultLineHeight(for: editorFont)
        let relativeOriginY = convert(NSPoint.zero, from: textView).y + textView.textContainerOrigin.y

        let visibleTextRect = textView.visibleRect
        let origin = textView.textContainerOrigin
        let containerVisibleRect = NSRect(
            x: 0,
            y: visibleTextRect.minY - origin.y,
            width: max(1, textContainer.containerSize.width),
            height: max(1, visibleTextRect.height)
        )

        let visibleGlyphRange = layoutManager.glyphRange(forBoundingRect: containerVisibleRect, in: textContainer)
        let nsText = textStorage.string as NSString

        func drawNumber(_ lineNumber: Int, inFragmentRect fragmentRect: NSRect) {
            let y = relativeOriginY + fragmentRect.minY
            guard y + fragmentRect.height >= rect.minY - 2 && y <= rect.maxY + 2 else { return }

            let text = "\(lineNumber)" as NSString
            let size = text.size(withAttributes: attributes)
            let lineHeight = min(fragmentRect.height, max(size.height + 2.0, defaultLineHeight))
            let drawY = y + (lineHeight - size.height) / 2.0
            let drawX = bounds.width - 10.0 - size.width
            text.draw(at: NSPoint(x: drawX, y: drawY), withAttributes: attributes)
        }

        var glyphIndex = visibleGlyphRange.location
        let endGlyph = NSMaxRange(visibleGlyphRange)

        while glyphIndex < endGlyph {
            var effectiveGlyphRange = NSRange(location: 0, length: 0)
            let fragmentRect = layoutManager.lineFragmentRect(
                forGlyphAt: glyphIndex,
                effectiveRange: &effectiveGlyphRange,
                withoutAdditionalLayout: true
            )
            let charRange = layoutManager.characterRange(forGlyphRange: effectiveGlyphRange, actualGlyphRange: nil)

            let isLogicalStart: Bool
            if charRange.location == 0 {
                isLogicalStart = true
            } else if charRange.location <= nsText.length {
                isLogicalStart = nsText.character(at: charRange.location - 1) == Self.lfUnit
            } else {
                isLogicalStart = false
            }

            if isLogicalStart {
                let lineNumber = oneBasedLineNumber(forStartOffset: charRange.location)
                drawNumber(lineNumber, inFragmentRect: fragmentRect)
            }

            let nextGlyph = NSMaxRange(effectiveGlyphRange)
            if nextGlyph <= glyphIndex { break }
            glyphIndex = nextGlyph
        }

        let extraRect = layoutManager.extraLineFragmentRect
        if extraRect.height > 0 {
            drawNumber(max(1, lineStartOffsets.count), inFragmentRect: extraRect)
        } else if textStorage.length == 0 {
            drawNumber(1, inFragmentRect: NSRect(x: 0, y: 0, width: 0, height: defaultLineHeight))
        }
    }

    // MARK: - Helpers

    private func gutterFont(forEditorPointSize editorSize: CGFloat) -> NSFont {
        let size = max(9.5, (editorSize * 0.78).rounded())
        return NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
    }

    private func firstLineIndexStrictlyGreaterThan(_ offset: Int) -> Int {
        var low = 0
        var high = lineStartOffsets.count
        while low < high {
            let mid = low + (high - low) / 2
            if lineStartOffsets[mid] <= offset {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }

    private func oneBasedLineNumber(forStartOffset offset: Int) -> Int {
        max(1, firstLineIndexStrictlyGreaterThan(offset))
    }
}
