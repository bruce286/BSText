//
//  BSTextView+Editing.swift
//  BSTextEditor
//
//  Coalescing delta undo/redo, text replacement, dirty-paragraph parsing, data detector, and pasteboard helpers.
//

import UIKit
import BSTextCore
import BSTextRender

extension BSTextView {

    package func _canPaste(from pasteboard: UIPasteboard) -> Bool {
        if pasteboard.hasStrings {
            return true
        }
        if allowsPasteAttributedString && pasteboard.contains(pasteboardTypes: [
            UIPasteboard.UTTypeBSTextDocument,
            UIPasteboard.UTTypeAttributedString
        ]) {
            return true
        }
        if allowsPasteImage && (pasteboard.hasImages || pasteboard.contains(pasteboardTypes: [
            UIPasteboard.UTTypeWEBP,
            "com.google.webp",
            "com.compuserve.gif",
            "public.png",
            "public.jpeg",
            "public.image"
        ])) {
            return true
        }
        return false
    }

    internal func _isPasteboardContainsValidValue() -> Bool {
        return _canPaste(from: UIPasteboard.general)
    }

    /// Save current selected attributed text to pasteboard.
    internal func _copySelectedTextToPasteboard() {
        let range = _selectedTextRange.asRange
        guard range.location != NSNotFound,
              range.location >= 0,
              range.length > 0,
              range.location + range.length <= _innerText.length else {
            return
        }
        if allowsCopyAttributedString {
            let text = _innerText.attributedSubstring(from: range)
            if text.length > 0 {
                UIPasteboard.general.bs_AttributedString = text
            }
        } else {
            let string = _innerText._bs_plainText(for: range)
            if (string?.utf16.count ?? 0) > 0 {
                UIPasteboard.general.string = string
            }
        }
    }

    /// Update state when pasteboard changes (`UIEditMenuInteraction` refreshes automatically on demand).
    @objc
    internal func _pasteboardChanged() {}

    /// Applies a mutation directly to the backing attributed text as a coalesced delta undo/redo step
    /// instead of resetting the entire undo history.
    public func performIncrementalEdit(selectedRange newSelection: NSRange? = nil, _ mutation: (NSMutableAttributedString) -> Void) {
        let beforeText = (_innerText.copy() as? NSAttributedString) ?? NSAttributedString()
        let beforeSelection = _selectedTextRange.asRange
        _undoCoordinator.sealCurrentGroup()

        state.selectedWithoutEdit = false
        state.deleteConfirm = false
        _endTouchTracking()
        _hideMenu()

        _inputDelegate?.selectionWillChange(self)
        _inputDelegate?.textWillChange(self)

        mutation(_innerText)
        _invalidateIncrementalLayout()
        _recordCoordinatorMutation(editedRange: nil, preserveUnscaledBaseline: false)
        _parseText(dirtyRanges: nil)

        let targetSelection = newSelection ?? _selectedTextRange.asRange
        let safeLoc = max(0, min(targetSelection.location == NSNotFound ? _innerText.length : targetSelection.location, _innerText.length))
        let safeLen = max(0, min(targetSelection.length, _innerText.length - safeLoc))
        _selectedTextRange = TextRange(range: NSRange(location: safeLoc, length: safeLen))

        if _innerText.length > 0 {
            let attrIndex = max(0, min(safeLoc > 0 ? safeLoc - 1 : 0, _innerText.length - 1))
            _typingAttributesHolder._bs_setAllAttributes(_innerText._bs_attributes(at: attrIndex))
        }

        _inputDelegate?.textDidChange(self)
        _inputDelegate?.selectionDidChange(self)

        _undoCoordinator.recordEdit(
            kind: .programmatic,
            beforeText: beforeText,
            afterText: _innerText,
            beforeSelectedRange: beforeSelection,
            afterSelectedRange: _selectedTextRange.asRange
        )

        _updateOuterProperties()
        _updateLayout()
        _updateSelectionView()
        if isFirstResponder {
            _scrollRangeToVisible(_selectedTextRange)
        }
        _notifyTextDidChange()
    }

    internal func _notifyTextDidChange() {
        _outerDelegate?.textViewDidChange?(self)
        editorDelegate?.textEditorDidChange(self)
        NotificationCenter.default.post(name: NSNotification.Name(rawValue: BSTextView.textViewTextDidChangeNotification), object: self)
    }

    internal func _notifySelectionDidChange() {
        _outerDelegate?.textViewDidChangeSelection?(self)
        editorDelegate?.textEditorDidChangeSelection(self)
    }

    @discardableResult
    internal func _recordCoordinatorMutation(editedRange: NSRange?, preserveUnscaledBaseline: Bool) -> UInt64 {
        let version = contentCoordinator.recordMutation(
            attributedText: _innerText,
            editedRange: editedRange,
            preserveUnscaledBaseline: preserveUnscaledBaseline
        )
        contentCoordinator.updateMarkedTextRange(_markedTextRange?.asRange)
        return version
    }

    /// Replace a validated range inside `_innerText` and shift `_selectedTextRange` accordingly.
    internal func _replace(_ range: TextRange, withText text: String, notifyToDelegate notify: Bool) {
        if notify {
            _inputDelegate?.textWillChange(self)
        }
        let newRange = NSRange(location: range.asRange.location, length: text.utf16.count)
        _recordEditDelta(editedRangeBefore: range.asRange, replacementLength: newRange.length)
        _innerText.replaceCharacters(in: range.asRange, with: text)
        _innerText._bs_removeDiscontinuousAttributes(in: newRange)

        if notify {
            _inputDelegate?.textDidChange(self)
        }

        if NSEqualRanges(range.asRange, _selectedTextRange.asRange) {
            if notify {
                _inputDelegate?.selectionWillChange(self)
            }
            var caretRange = NSRange(location: 0, length: 0)
            caretRange.location = _selectedTextRange.start.offset + text.utf16.count
            _selectedTextRange = _correctedTextRange(TextRange(range: caretRange)) ?? TextRange(range: NSRange(location: 0, length: 0))
            if notify {
                _inputDelegate?.selectionDidChange(self)
            }
        } else if range.asRange.length != text.utf16.count {
            if notify {
                _inputDelegate?.selectionWillChange(self)
            }
            let unionRange = NSIntersectionRange(_selectedTextRange.asRange, range.asRange)
            if unionRange.length == 0 {
                if range.end.offset <= _selectedTextRange.start.offset {
                    let ofs = text.utf16.count - range.asRange.length
                    var shifted = _selectedTextRange.asRange
                    shifted.location += ofs
                    _selectedTextRange = TextRange(range: shifted)
                }
            } else if unionRange.length == _selectedTextRange.asRange.length {
                _selectedTextRange = TextRange(range: NSRange(location: range.start.offset + text.utf16.count, length: 0))
            } else if range.start.offset >= _selectedTextRange.start.offset && range.end.offset <= _selectedTextRange.end.offset {
                let ofs = text.utf16.count - range.asRange.length
                var shifted = _selectedTextRange.asRange
                shifted.length += ofs
                _selectedTextRange = TextRange(range: shifted)
            } else {
                var shifted = _selectedTextRange.asRange
                if range.start.offset < _selectedTextRange.start.offset {
                    shifted.location = range.start.offset + text.utf16.count
                    shifted.length -= unionRange.length
                } else {
                    shifted.length -= unionRange.length
                }
                _selectedTextRange = TextRange(range: shifted)
            }
            _selectedTextRange = _correctedTextRange(_selectedTextRange) ?? TextRange(range: NSRange(location: 0, length: 0))
            if notify {
                _inputDelegate?.selectionDidChange(self)
            }
        }
    }

    /// Save current typing attributes to the attributes holder.
    internal func _updateAttributesHolder() {
        if _innerText.length > 0 {
            let index = _selectedTextRange.end.offset == 0 ? 0 : min(_selectedTextRange.end.offset - 1, _innerText.length - 1)
            let attributes = _innerText._bs_attributes(at: index) ?? [:]

            _typingAttributesHolder._bs_setAllAttributes(attributes)
            _typingAttributesHolder._bs_removeDiscontinuousAttributes(in: NSRange(location: 0, length: _typingAttributesHolder.length))
            _typingAttributesHolder.removeAttribute(NSAttributedString.Key(rawValue: TextAttribute.textBorderAttributeName), range: NSRange(location: 0, length: _typingAttributesHolder.length))
            _typingAttributesHolder.removeAttribute(NSAttributedString.Key(rawValue: TextAttribute.textBackgroundBorderAttributeName), range: NSRange(location: 0, length: _typingAttributesHolder.length))
        }
    }

    /// Update outer properties from current inner data.
    internal func _updateOuterProperties() {
        _updateAttributesHolder()
        var style: NSParagraphStyle? = _innerText._bs_paragraphStyle
        if style == nil {
            style = _typingAttributesHolder._bs_paragraphStyle
        }
        if style == nil {
            style = NSParagraphStyle.default
        }

        var font: UIFont? = _innerText._bs_font
        if font == nil {
            font = _typingAttributesHolder._bs_font
        }
        if font == nil {
            font = BSTextView._defaultFont
        }

        var color: UIColor? = _innerText._bs_color
        if color == nil {
            color = _typingAttributesHolder._bs_color
        }
        if color == nil {
            color = UIColor.black
        }

        _setText(_innerText._bs_plainText(for: NSRange(location: 0, length: _innerText.length)))
        _setFont(font)
        _setTextColor(color)
        _setTextAlignment(style!.alignment)
        _setSelectedRange(_selectedTextRange.asRange)
        _setTypingAttributes(_typingAttributesHolder._bs_attributes)
        _setAttributedText(_innerText)
    }

    /// Active incremental parser (`incrementalParser` takes precedence over legacy `textParser`).
    internal var _activeIncrementalParser: (any BSTextIncrementalParser)? {
        return incrementalParser ?? _legacyParserAdapter
    }

    /// Builds dirty paragraph slices intersected by `dirtyRanges` (or full text when `nil`).
    internal func _dirtyParagraphSlices(for dirtyRanges: [NSRange]?) -> [BSDirtyParagraphSlice] {
        guard _innerText.length > 0 else { return [] }
        let nsText = _innerText.string as NSString
        let targetRanges: [NSRange]
        if let dirtyRanges = dirtyRanges, !dirtyRanges.isEmpty {
            var collected: [NSRange] = []
            for raw in dirtyRanges {
                let safeLoc = max(0, min(raw.location == NSNotFound ? 0 : raw.location, nsText.length))
                let safeLen = max(0, min(raw.length, nsText.length - safeLoc))
                let paraRanges = BSTextContentCoordinator.paragraphRanges(
                    intersecting: NSRange(location: safeLoc, length: safeLen),
                    in: nsText
                )
                for p in paraRanges where !collected.contains(p) {
                    collected.append(p)
                }
            }
            targetRanges = collected.sorted { $0.location < $1.location }
        } else {
            targetRanges = [NSRange(location: 0, length: nsText.length)]
        }

        return targetRanges.enumerated().compactMap { index, range in
            guard range.location >= 0, range.length >= 0, range.location + range.length <= nsText.length else {
                return nil
            }
            return BSDirtyParagraphSlice(
                paragraphIndex: index,
                paragraphRange: BSTextUTF16Range(range),
                text: nsText.substring(with: range)
            )
        }
    }

    /// Parse dirty paragraphs when outside IME marked composition.
    @discardableResult
    internal func _parseText(dirtyRanges: [NSRange]? = nil) -> Bool {
        // IME freeze rule: never invoke parser while marked text composition is active.
        if _markedTextRange != nil {
            return false
        }
        guard let parser = _activeIncrementalParser else {
            return false
        }
        let version = contentCoordinator.documentVersion
        guard contentCoordinator.isCurrentVersion(version) else {
            return false
        }
        let slices = _dirtyParagraphSlices(for: dirtyRanges)
        guard !slices.isEmpty else {
            return false
        }

        let oldTextRange = _selectedTextRange
        var newRange = _selectedTextRange.asRange

        _inputDelegate?.textWillChange(self)
        let textChanged = parser.parseDirtyParagraphs(
            slices,
            in: _innerText,
            selectedRange: &newRange,
            documentVersion: version
        )
        _inputDelegate?.textDidChange(self)

        if textChanged {
            _invalidateIncrementalLayout()
            _recordCoordinatorMutation(editedRange: nil, preserveUnscaledBaseline: false)
        }

        let newTextRange = _correctedTextRange(TextRange(range: newRange)) ?? _selectedTextRange
        if !(oldTextRange == newTextRange) {
            _inputDelegate?.selectionWillChange(self)
            _selectedTextRange = newTextRange
            _inputDelegate?.selectionDidChange(self)
        }
        return textChanged
    }

    /// Returns whether the text should be detected by the data detector.
    internal func _shouldDetectText() -> Bool {
        if _markedTextRange != nil {
            return false
        }
        if _dataDetector == nil {
            return false
        }
        if !isHighlightable {
            return false
        }
        if _linkTextAttributes?.count ?? 0 == 0 && _highlightTextAttributes?.count ?? 0 == 0 {
            return false
        }
        if isFirstResponder || _containerView.isFirstResponder {
            return false
        }
        return true
    }

    /// Detect data in text and add highlight attributes.
    internal func _detectText(_ text: NSMutableAttributedString?) -> Bool {
        guard let text = text, text.length > 0, _shouldDetectText() else {
            return false
        }
        var detected = false
        _dataDetector?.enumerateMatches(in: text.string, options: [], range: NSRange(location: 0, length: text.length)) { result, _, _ in
            guard let match = result else { return }
            switch match.resultType {
            case .date, .address, .link, .phoneNumber:
                detected = true
                if self.highlightTextAttributes?.count ?? 0 > 0 {
                    let highlight = TextHighlight(attributes: self.highlightTextAttributes)
                    text._bs_set(textHighlight: highlight, range: match.range)
                }
                if self.linkTextAttributes?.count ?? 0 > 0 {
                    for (key, obj) in self.linkTextAttributes! {
                        text._bs_set(attribute: key, value: obj, range: match.range)
                    }
                }
            default:
                break
            }
        }
        return detected
    }

    /// Clear the undo and redo stack and capture current state as baseline.
    internal func _resetUndoAndRedoStack() {
        _invalidateIncrementalLayout()
        _undoCoordinator.reset(baseline: _innerText, selectedRange: _selectedTextRange.asRange)
        _lastTypeRange = _selectedTextRange.asRange
    }

    /// Seal the active undo coalescing group.
    internal func _saveToUndoStack() {
        guard allowsUndoAndRedo else { return }
        _undoCoordinator.sealCurrentGroup()
        _lastTypeRange = _selectedTextRange.asRange
    }

    internal func _canUndo() -> Bool {
        guard allowsUndoAndRedo else { return false }
        return _undoCoordinator.canUndo(currentText: _innerText)
    }

    internal func _canRedo() -> Bool {
        guard allowsUndoAndRedo else { return false }
        return _undoCoordinator.canRedo()
    }

    internal func _applyUndoOrRedo(text: NSAttributedString, selectedRange: NSRange) {
        state.insideUndoBlock = true
        defer { state.insideUndoBlock = false }

        state.typingAttributesOnce = false
        state.selectedWithoutEdit = false
        state.deleteConfirm = false
        _endTouchTracking()
        _hideMenu()

        _inputDelegate?.selectionWillChange(self)
        _inputDelegate?.textWillChange(self)
        _innerText = (text.mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString(attributedString: text)
        _invalidateIncrementalLayout()
        _recordCoordinatorMutation(editedRange: nil, preserveUnscaledBaseline: false)
        _setAttributedText((_innerText.copy() as? NSAttributedString) ?? _innerText)
        let targetRange = TextRange(range: selectedRange)
        _selectedTextRange = _correctedTextRange(targetRange) ?? TextRange(range: NSRange(location: 0, length: 0))
        _setSelectedRange(_selectedTextRange.asRange)
        _lastTypeRange = _selectedTextRange.asRange
        if _innerText.length > 0 && _selectedTextRange.end.offset > 0 {
            let attrIndex = min(_selectedTextRange.end.offset - 1, _innerText.length - 1)
            _typingAttributesHolder._bs_setAllAttributes(_innerText._bs_attributes(at: attrIndex))
        }
        _inputDelegate?.textDidChange(self)
        _inputDelegate?.selectionDidChange(self)

        _updateOuterProperties()
        _updateLayout()
        _updateSelectionView()
        if isFirstResponder {
            _scrollRangeToVisible(_selectedTextRange)
        }
        _notifyTextDidChange()
    }

    internal func _undo() {
        guard _canUndo() else { return }
        guard let result = _undoCoordinator.undo(currentText: _innerText, currentSelectedRange: _selectedTextRange.asRange) else {
            return
        }
        _applyUndoOrRedo(text: result.text, selectedRange: result.selectedRange)
    }

    internal func _redo() {
        guard _canRedo() else { return }
        guard let result = _undoCoordinator.redo(currentText: _innerText, currentSelectedRange: _selectedTextRange.asRange) else {
            return
        }
        _applyUndoOrRedo(text: result.text, selectedRange: result.selectedRange)
    }

    /// Returns the default font for text view (same as CoreText).
    internal static let _defaultFont = UIFont.systemFont(ofSize: 12)
}
