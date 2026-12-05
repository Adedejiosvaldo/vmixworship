import SwiftUI
import AppKit

/// What one typed key does in the Bible reference box, e.g. "Genesis 1:1".
/// Space finishes the book and selects the chapter, then selects the verse. It works
/// wherever the cursor is, so typing over just the book never leaves old numbers behind.
enum ReferenceEntry {
    enum Action: Equatable {
        /// Type the key as usual.
        case insert
        /// Swallow the key.
        case ignore
        /// Replace the whole text, then select this range.
        case replace(String, NSRange)
    }

    /// - Parameter afterIgnoredLetters: the key just before this one was a letter swallowed in the
    ///   numbers. "Song " completes at once, so the rest of "Song of Solomon 2" is typed there.
    static func action(for key: String, in text: String, selection: NSRange, afterIgnoredLetters: Bool = false) -> Action {
        let isSpace = key == " ", isColon = key == ":" || key == "."
        let ns = text as NSString

        if let numbers = numberRanges(in: text), selection.location >= numbers.chapter.location {
            let isInChapter = selection.location <= NSMaxRange(numbers.chapter)
            if isSpace && afterIgnoredLetters { return .ignore }
            if isSpace || isColon {
                guard isInChapter else { return .ignore }
                return numbers.chapter.length == 0 ? .ignore : .replace(text, numbers.verse)
            }
            return key.rangeOfCharacter(from: .letters) == nil ? .insert : .ignore
        }

        guard isSpace || isColon else { return .insert }
        // Everything left of the cursor is what was typed; anything after it is left over.
        return complete(ns.substring(to: min(selection.location, ns.length))) ?? .insert
    }

    /// "pro" → "Proverbs 1:1" with the chapter selected; "jn 3" → "John 3:1" with the verse selected.
    static func complete(_ typed: String) -> Action? {
        let typed = typed.trimmingCharacters(in: .whitespaces)
        guard let match = typed.wholeMatch(of: /((?:[1-3]\s*)?[A-Za-z]+(?:\s+[A-Za-z]+)*)(?:\s*(\d+))?/),
              let book = BibleEngine.shared.canonicalBookOrNil(String(match.1)) else { return nil }
        let chapter = match.2.map(String.init)
        let text = "\(book) \(chapter ?? "1"):1"
        guard let numbers = numberRanges(in: text) else { return nil }
        return .replace(text, chapter == nil ? numbers.chapter : numbers.verse)
    }

    /// Where the chapter and verse are in "Book 1:1". Either may be empty while it's being retyped.
    private static func numberRanges(in text: String) -> (chapter: NSRange, verse: NSRange)? {
        guard let match = text.wholeMatch(of: /(?:[1-3]\s*)?[A-Za-z]+(?:\s+[A-Za-z]+)*\s+(\d*):([\d\-,]*)/) else { return nil }
        return (NSRange(match.1.startIndex..<match.1.endIndex, in: text),
                NSRange(match.2.startIndex..<match.2.endIndex, in: text))
    }
}

/// The reference text box. A native field, because moving the selection as you type
/// isn't possible with a SwiftUI TextField on macOS 14.
struct ReferenceField: NSViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let placeholder: String
    let font: NSFont
    let color: NSColor
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = SelectAllOnClickField()
        field.cell = ReferenceFieldCell(textCell: "")
        field.isEditable = true
        field.isSelectable = true
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.lineBreakMode = .byTruncatingTail
        field.delegate = context.coordinator
        field.onFocus = { [weak coordinator = context.coordinator] in coordinator?.parent.isFocused = true }
        field.setAccessibilityLabel("Bible reference")
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        field.placeholderString = placeholder
        if field.font != font { field.font = font }
        if field.textColor != color { field.textColor = color }
        if field.stringValue != text {
            field.stringValue = text
            // Rewritten by Return or a verse click: ready to type over.
            field.currentEditor()?.selectAll(nil)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ReferenceField

        init(_ parent: ReferenceField) { self.parent = parent }

        func controlTextDidEndEditing(_ notification: Notification) { parent.isFocused = false }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
            parent.onSubmit()
            textView.selectAll(nil) // the next reference types straight over this one
            return true
        }
    }
}

/// The first click selects the whole reference. Later clicks place the cursor as usual.
private final class SelectAllOnClickField: NSTextField {
    var onFocus: (() -> Void)?

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { DispatchQueue.main.async { [weak self] in self?.onFocus?() } }
        return accepted
    }

    override func mouseDown(with event: NSEvent) {
        let wasEditing = currentEditor() != nil
        super.mouseDown(with: event)
        if !wasEditing, let editor = currentEditor(), editor.selectedRange.length == 0 { editor.selectAll(nil) }
    }
}

private final class ReferenceFieldCell: NSTextFieldCell {
    private lazy var editor: ReferenceEditor = {
        let editor = ReferenceEditor(frame: .zero)
        editor.isFieldEditor = true
        editor.isRichText = false
        editor.allowsUndo = true
        return editor
    }()

    override func fieldEditor(for controlView: NSView) -> NSTextView? { editor }
}

/// Handles each typed key. Pasted text goes in unchanged.
final class ReferenceEditor: NSTextView {
    private var ignoredLetters = false

    override func insertText(_ string: Any, replacementRange: NSRange) {
        let key = (string as? String) ?? (string as? NSAttributedString)?.string ?? ""
        guard key.count == 1, !hasMarkedText() else {
            ignoredLetters = false
            return super.insertText(string, replacementRange: replacementRange)
        }
        // A text substitution (such as double-space to full stop) can give its own range.
        let target = replacementRange.location == NSNotFound ? selectedRange() : replacementRange
        switch ReferenceEntry.action(for: key, in: self.string, selection: target, afterIgnoredLetters: ignoredLetters) {
        case .insert:
            ignoredLetters = false
            super.insertText(string, replacementRange: replacementRange)
        case .ignore:
            ignoredLetters = key.rangeOfCharacter(from: .letters) != nil
        case .replace(let text, let selection):
            ignoredLetters = false
            if text != self.string {
                let all = NSRange(location: 0, length: (self.string as NSString).length)
                guard shouldChangeText(in: all, replacementString: text) else { return }
                replaceCharacters(in: all, with: text)
                didChangeText()
            }
            setSelectedRange(selection)
        }
    }
}
