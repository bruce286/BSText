import UIKit
import BSTextCore
import BSTextRender

// MARK: - BSTextView.bs Kingfisher-Style Shortcuts

@MainActor
public extension BSTextWrapper where Base: BSTextView {
    @discardableResult
    func setText(@BSTextBuilder _ content: () -> [BSTextComponent]) -> BSTextWrapper<Base> {
        base.attributedText = BSAttributedText(content).build()
        return self
    }

    @discardableResult
    func setParser(_ parser: BSTextParsing) -> BSTextWrapper<Base> {
        base.textParser = BSTextParserBridge(parser)
        return self
    }

    @discardableResult
    func toggleFontTrait(_ trait: UIFontDescriptor.SymbolicTraits) -> BSTextWrapper<Base> {
        let range = base.selectedRange
        guard let current = base.attributedText,
              range.location != NSNotFound,
              range.length > 0,
              range.location + range.length <= current.length else {
            return self
        }
        let sampleFont = current._bs_font(at: range.location) ?? base.font ?? UIFont.systemFont(ofSize: 15)
        let shouldRemove = sampleFont.fontDescriptor.symbolicTraits.contains(trait)
        var traits = sampleFont.fontDescriptor.symbolicTraits
        if shouldRemove {
            traits.remove(trait)
        } else {
            traits.insert(trait)
        }
        if let descriptor = sampleFont.fontDescriptor.withSymbolicTraits(traits) {
            let newFont = UIFont(descriptor: descriptor, size: sampleFont.pointSize)
            base.performIncrementalEdit(selectedRange: range) { mutable in
                guard range.location + range.length <= mutable.length else { return }
                mutable._bs_set(font: newFont, range: range)
            }
        }
        return self
    }

    @discardableResult
    func toggleUnderline() -> BSTextWrapper<Base> {
        let range = base.selectedRange
        guard let current = base.attributedText,
              range.location != NSNotFound,
              range.length > 0,
              range.location + range.length <= current.length else {
            return self
        }
        let hasUnderline = current._bs_textUnderline(at: range.location) != nil
        base.performIncrementalEdit(selectedRange: range) { mutable in
            guard range.location + range.length <= mutable.length else { return }
            mutable._bs_set(textUnderline: hasUnderline ? nil : TextDecoration.decoration(with: .single), range: range)
        }
        return self
    }

    @discardableResult
    func toggleStrikethrough() -> BSTextWrapper<Base> {
        let range = base.selectedRange
        guard let current = base.attributedText,
              range.location != NSNotFound,
              range.length > 0,
              range.location + range.length <= current.length else {
            return self
        }
        let hasStrike = current._bs_textStrikethrough(at: range.location) != nil
        base.performIncrementalEdit(selectedRange: range) { mutable in
            guard range.location + range.length <= mutable.length else { return }
            mutable._bs_set(textStrikethrough: hasStrike ? nil : TextDecoration.decoration(with: .single), range: range)
        }
        return self
    }

    @discardableResult
    func insertAttachment(_ component: BSTextComponent) -> BSTextWrapper<Base> {
        let attachmentText = component.asAttributedString()
        let range = base.selectedRange
        let currentLength = base.attributedText?.length ?? 0
        let safeLoc = max(0, min(range.location == NSNotFound ? currentLength : range.location, currentLength))
        let safeLen = max(0, min(range.length, currentLength - safeLoc))
        let newSelection = NSRange(location: safeLoc + attachmentText.length, length: 0)
        base.performIncrementalEdit(selectedRange: newSelection) { mutable in
            let clampedLoc = max(0, min(safeLoc, mutable.length))
            let clampedLen = max(0, min(safeLen, mutable.length - clampedLoc))
            mutable.replaceCharacters(in: NSRange(location: clampedLoc, length: clampedLen), with: attachmentText)
        }
        return self
    }

    var canUndo: Bool {
        base._canUndo()
    }

    var canRedo: Bool {
        base._canRedo()
    }

    @discardableResult
    func saveUndoCheckpoint() -> BSTextWrapper<Base> {
        base._saveToUndoStack()
        return self
    }

    @discardableResult
    func undo() -> BSTextWrapper<Base> {
        base._undo()
        return self
    }

    @discardableResult
    func redo() -> BSTextWrapper<Base> {
        base._redo()
        return self
    }
}

// MARK: - UIPasteboard.bs Forwarding

extension UIPasteboard: BSTextCompatible {}

@MainActor
public extension BSTextWrapper where Base: UIPasteboard {
    var pngData: Data? {
        get { base.bs_PNGData }
        nonmutating set { base.bs_PNGData = newValue }
    }

    var jpegData: Data? {
        get { base.bs_JPEGData }
        nonmutating set { base.bs_JPEGData = newValue }
    }

    var gifData: Data? {
        get { base.bs_GIFData }
        nonmutating set { base.bs_GIFData = newValue }
    }

    var webpData: Data? {
        get { base.bs_WEBPData }
        nonmutating set { base.bs_WEBPData = newValue }
    }

    var imageData: Data? {
        get { base.bs_ImageData }
        nonmutating set { base.bs_ImageData = newValue }
    }

    var attributedString: NSAttributedString? {
        get { base.bs_AttributedString }
        nonmutating set { base.bs_AttributedString = newValue }
    }
}
