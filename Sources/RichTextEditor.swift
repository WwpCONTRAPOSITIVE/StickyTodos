import AppKit
import SwiftUI

struct BoldSpan: Codable, Equatable {
    var location: Int
    var length: Int
}

enum RichTextFormatting {
    static let boldKey = NSAttributedString.Key("StickyTodosBold")
    static let redKey = NSAttributedString.Key("StickyTodosRed")
    static let highlightKey = NSAttributedString.Key("StickyTodosHighlight")
    static let fontSize: CGFloat = 12

    static func normalizedSpans(_ spans: [BoldSpan], in text: String) -> [BoldSpan] {
        let total = (text as NSString).length
        let valid = spans.filter { span in
            span.location >= 0 && span.length > 0 && span.location <= total
                && span.length <= total - span.location
                && Range(NSRange(location: span.location, length: span.length), in: text) != nil
        }.sorted { $0.location < $1.location }
        var merged: [BoldSpan] = []
        for span in valid {
            if let last = merged.last,
               span.location <= last.location + last.length {
                merged[merged.count - 1].length = max(
                    last.location + last.length,
                    span.location + span.length
                ) - last.location
            } else {
                merged.append(span)
            }
        }
        return merged
    }

    static func attributed(
        title: String,
        boldSpans: [BoldSpan],
        redSpans: [BoldSpan],
        highlightSpans: [BoldSpan]
    ) -> NSAttributedString {
        let result = NSMutableAttributedString(
            string: title,
            attributes: [
                .font: AppTypography.roundedFont(size: fontSize, weight: .medium),
                .foregroundColor: NSColor.labelColor
            ]
        )
        for span in normalizedSpans(boldSpans, in: title) {
            let range = NSRange(location: span.location, length: span.length)
            result.addAttributes([
                boldKey: true,
                .font: AppTypography.roundedFont(size: fontSize, weight: .bold)
            ], range: range)
        }
        for span in normalizedSpans(redSpans, in: title) {
            result.addAttributes([
                redKey: true,
                .foregroundColor: NSColor.systemRed
            ], range: NSRange(location: span.location, length: span.length))
        }
        for span in normalizedSpans(highlightSpans, in: title) {
            result.addAttributes([
                highlightKey: true,
                .backgroundColor: NSColor.systemYellow.withAlphaComponent(0.4)
            ], range: NSRange(location: span.location, length: span.length))
        }
        return result
    }

    static func spans(from attributed: NSAttributedString) -> [BoldSpan] {
        spans(from: attributed, key: boldKey)
    }

    static func redSpans(from attributed: NSAttributedString) -> [BoldSpan] {
        spans(from: attributed, key: redKey)
    }

    static func highlightSpans(from attributed: NSAttributedString) -> [BoldSpan] {
        spans(from: attributed, key: highlightKey)
    }

    private static func spans(
        from attributed: NSAttributedString, key: NSAttributedString.Key
    ) -> [BoldSpan] {
        guard attributed.length > 0 else { return [] }
        var spans: [BoldSpan] = []
        attributed.enumerateAttribute(
            key,
            in: NSRange(location: 0, length: attributed.length),
            options: []
        ) { value, range, _ in
            if (value as? Bool) == true {
                spans.append(BoldSpan(location: range.location, length: range.length))
            }
        }
        return normalizedSpans(spans, in: attributed.string)
    }

    static func displayText(
        _ title: String,
        boldSpans: [BoldSpan],
        redSpans: [BoldSpan],
        highlightSpans: [BoldSpan]
    ) -> Text {
        let source = title as NSString
        let bold = normalizedSpans(boldSpans, in: title)
        let red = normalizedSpans(redSpans, in: title)
        let highlighted = normalizedSpans(highlightSpans, in: title)
        let boundaries = Set(
            [0, source.length] + (bold + red + highlighted).flatMap {
                [$0.location, $0.location + $0.length]
            }
        ).sorted()
        var result = AttributedString("")
        for index in 0..<(boundaries.count - 1) {
            let start = boundaries[index]
            let end = boundaries[index + 1]
            var part = AttributedString(source.substring(
                with: NSRange(location: start, length: end - start)
            ))
            let isBold = bold.contains(where: {
                $0.location <= start && start < $0.location + $0.length
            })
            part.swiftUI.font = .system(
                size: fontSize,
                weight: isBold ? .bold : .medium,
                design: .rounded
            )
            if red.contains(where: { $0.location <= start && start < $0.location + $0.length }) {
                part.swiftUI.foregroundColor = .red
            }
            if highlighted.contains(where: {
                $0.location <= start && start < $0.location + $0.length
            }) {
                part.swiftUI.backgroundColor = .yellow.opacity(0.45)
            }
            result += part
        }
        return Text(result)
    }
}

final class RichTextEditorHandle {
    weak var textView: NSTextView?
    var didChange: ((NSAttributedString) -> Void)?
    var lastSelection = NSRange(location: 0, length: 0)

    func snapshot() -> (String, [BoldSpan], [BoldSpan], [BoldSpan])? {
        guard let textView else { return nil }
        let value = textView.attributedString()
        return (value.string, RichTextFormatting.spans(from: value),
                RichTextFormatting.redSpans(from: value),
                RichTextFormatting.highlightSpans(from: value))
    }

    func toggleBold() {
        toggleStyle(
            marker: RichTextFormatting.boldKey,
            property: .font,
            onValue: AppTypography.roundedFont(
                size: RichTextFormatting.fontSize, weight: .bold
            ),
            offValue: AppTypography.roundedFont(
                size: RichTextFormatting.fontSize, weight: .medium
            )
        )
    }

    func toggleRed() {
        toggleStyle(
            marker: RichTextFormatting.redKey,
            property: .foregroundColor,
            onValue: NSColor.systemRed,
            offValue: NSColor.labelColor
        )
    }

    func toggleHighlight() {
        toggleStyle(
            marker: RichTextFormatting.highlightKey,
            property: .backgroundColor,
            onValue: NSColor.systemYellow.withAlphaComponent(0.4),
            offValue: nil
        )
    }

    private func toggleStyle(
        marker: NSAttributedString.Key,
        property: NSAttributedString.Key,
        onValue: Any,
        offValue: Any?
    ) {
        guard let textView,
              let storage = textView.textStorage else { return }
        let currentSelection = textView.selectedRange()
        let selection = currentSelection.length > 0 ? currentSelection : lastSelection
        guard selection.location + selection.length <= storage.length else { return }

        if selection.length == 0 {
            var typing = textView.typingAttributes
            let enabled = (typing[marker] as? Bool) != true
            if enabled {
                typing[marker] = true
                typing[property] = onValue
            } else {
                typing.removeValue(forKey: marker)
                if let offValue { typing[property] = offValue }
                else { typing.removeValue(forKey: property) }
            }
            textView.typingAttributes = typing
            textView.window?.makeFirstResponder(textView)
            return
        }

        var allStyled = true
        storage.enumerateAttribute(marker, in: selection, options: []) { value, _, _ in
            if (value as? Bool) != true { allStyled = false }
        }
        storage.beginEditing()
        if allStyled {
            storage.removeAttribute(marker, range: selection)
            if let offValue {
                storage.addAttribute(property, value: offValue, range: selection)
            } else {
                storage.removeAttribute(property, range: selection)
            }
        } else {
            storage.addAttributes([marker: true, property: onValue], range: selection)
        }
        storage.endEditing()
        didChange?(NSAttributedString(attributedString: storage))
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(selection)
        lastSelection = selection
    }
}

private final class ShortcutTextView: NSTextView {
    var onBoldShortcut: (() -> Void)?
    weak var formattingHandle: RichTextEditorHandle?

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = (super.menu(for: event)?.copy() as? NSMenu) ?? NSMenu()
        menu.insertItem(withTitle: "加粗所选文字", action: #selector(contextBold),
                        keyEquivalent: "", at: 0).target = self
        menu.insertItem(withTitle: "标红所选文字", action: #selector(contextRed),
                        keyEquivalent: "", at: 1).target = self
        menu.insertItem(withTitle: "高亮所选文字", action: #selector(contextHighlight),
                        keyEquivalent: "", at: 2).target = self
        menu.insertItem(.separator(), at: 3)
        return menu
    }

    @objc private func contextBold() { formattingHandle?.toggleBold() }
    @objc private func contextRed() { formattingHandle?.toggleRed() }
    @objc private func contextHighlight() { formattingHandle?.toggleHighlight() }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([
            .command, .shift, .option, .control
        ])
        if modifiers == .command,
           event.charactersIgnoringModifiers?.lowercased() == "b" {
            onBoldShortcut?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

struct RichTextEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var spans: [BoldSpan]
    @Binding var redSpans: [BoldSpan]
    @Binding var highlightSpans: [BoldSpan]
    let handle: RichTextEditorHandle

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = ShortcutTextView(frame: NSRect(
            x: 0, y: 0, width: 300, height: 110
        ))
        textView.isRichText = true
        textView.drawsBackground = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: 8, height: 8)
        textView.font = AppTypography.roundedFont(
            size: RichTextFormatting.fontSize, weight: .medium
        )
        textView.textColor = .labelColor
        textView.textStorage?.setAttributedString(
            RichTextFormatting.attributed(
                title: text,
                boldSpans: spans,
                redSpans: redSpans,
                highlightSpans: highlightSpans
            )
        )
        textView.delegate = context.coordinator
        textView.formattingHandle = handle
        textView.onBoldShortcut = { [weak handle] in handle?.toggleBold() }
        scrollView.documentView = textView
        handle.textView = textView
        handle.lastSelection = textView.selectedRange()
        setChangeHandler()
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        setChangeHandler()
    }

    private func setChangeHandler() {
        let textBinding = _text
        let spansBinding = _spans
        let redBinding = _redSpans
        let highlightBinding = _highlightSpans
        handle.didChange = { attributed in
            textBinding.wrappedValue = attributed.string
            spansBinding.wrappedValue = RichTextFormatting.spans(from: attributed)
            redBinding.wrappedValue = RichTextFormatting.redSpans(from: attributed)
            highlightBinding.wrappedValue = RichTextFormatting.highlightSpans(from: attributed)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: RichTextEditor

        init(_ parent: RichTextEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.handle.lastSelection = textView.selectedRange()
            parent.text = textView.string
            parent.spans = RichTextFormatting.spans(from: textView.attributedString())
            parent.redSpans = RichTextFormatting.redSpans(from: textView.attributedString())
            parent.highlightSpans = RichTextFormatting.highlightSpans(
                from: textView.attributedString()
            )
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView,
                  textView.window?.firstResponder === textView else { return }
            parent.handle.lastSelection = textView.selectedRange()
        }
    }
}
