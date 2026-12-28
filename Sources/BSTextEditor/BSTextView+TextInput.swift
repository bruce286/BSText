//
//  BSTextView+TextInput.swift
//  BSText
//
//  `UIKeyInput` and `UITextInput` protocol conformances for `BSTextView`.
//

import UIKit
import CoreText
import BSTextCore
import BSTextRender

extension BSTextView {

    // MARK: - @protocol UIKeyInput
    
    public var hasText: Bool {
        return _innerText.length > 0
    }
    
    public func insertText(_ text: String) {
        if text == "" {
            return
        }
        if !NSEqualRanges(_lastTypeRange ?? NSRange(location: 0, length: 0), _selectedTextRange.asRange) {
            _undoCoordinator.sealCurrentGroup()
        }
        _replaceRangeWithUndo(_selectedTextRange, withText: text, kind: .typing)
    }
    
    public func deleteBackward() {
        _updateIfNeeded()
        var range: NSRange = _selectedTextRange.asRange
        if range.location == 0 && range.length == 0 {
            return
        }
        state.typingAttributesOnce = false
        
        // test if there's 'TextBinding' before the caret
        if !state.deleteConfirm && range.length == 0 && range.location > 0 {
            var effectiveRange = NSRange(location: 0, length: 0)
            let binding = _innerText.attribute(NSAttributedString.Key(rawValue: TextAttribute.textBindingAttributeName), at: range.location - 1, longestEffectiveRange: &effectiveRange, in: NSRange(location: 0, length: _innerText.length)) as? TextBinding
            if let binding = binding, binding.deleteConfirm {
                state.deleteConfirm = true
                _inputDelegate?.selectionWillChange(self)
                _selectedTextRange = _correctedTextRange(TextRange(range: effectiveRange)) ?? TextRange(range: NSRange(location: 0, length: 0))
                _inputDelegate?.selectionDidChange(self)
                
                _updateOuterProperties()
                _updateSelectionView()
                return
            }
        }
        
        state.deleteConfirm = false
        if range.length == 0 {
            let extendRange = _innerLayout?.textRange(byExtending: _selectedTextRange.end, in: UITextLayoutDirection.left, offset: 1)
            if _isTextRangeValid(extendRange), let validRange = extendRange {
                range = validRange.asRange
            }
        }
        if !NSEqualRanges(_lastTypeRange ?? NSRange(location: 0, length: 0), _selectedTextRange.asRange) {
            _undoCoordinator.sealCurrentGroup()
        }
        _replaceRangeWithUndo(TextRange(range: range), withText: "", kind: .delete)
    }
    
    // MARK: - @protocol UITextInput
    
    weak public var inputDelegate: UITextInputDelegate? {
        set {
            _inputDelegate = newValue
        }
        get {
            return _inputDelegate
        }
    }
    
    public var selectedTextRange: UITextRange? {
        get {
            return _selectedTextRange
        }
        set {
            guard var n = newValue as? TextRange else {
                return
            }
            guard let corrected = _correctedTextRange(n) else {
                return
            }
            n = corrected
            if _selectedTextRange == n {
                return
            }
            _updateIfNeeded()
            _endTouchTracking()
            _hideMenu()
            state.deleteConfirm = false
            state.typingAttributesOnce = false
            
            _undoCoordinator.sealCurrentGroup()
            _inputDelegate?.selectionWillChange(self)
            _selectedTextRange = n
            _lastTypeRange = _selectedTextRange.asRange
            _inputDelegate?.selectionDidChange(self)
            
            _updateOuterProperties()
            _updateSelectionView()
            
            if isFirstResponder {
                _scrollRangeToVisible(self._selectedTextRange)
            }
        }
    }
    
    /*
     Replace current markedText with the new markedText
     @param markedText     New marked text.
     @param selectedRange  The range from the '_markedTextRange'
     */
    public func setMarkedText(_ markedText: String?, selectedRange: NSRange) {
        let markedText = markedText ?? ""
        _updateIfNeeded()
        _endTouchTracking()
        _hideMenu()
        
        let existingMarkedRange = _correctedTextRange(_markedTextRange)
        let replaceRange: NSRange
        if let existing = existingMarkedRange {
            replaceRange = existing.asRange
        } else if let selected = _correctedTextRange(_selectedTextRange) {
            replaceRange = selected.asRange
        } else {
            replaceRange = NSRange(location: min(_selectedTextRange.end.offset, _innerText.length), length: 0)
        }
        
        if let d = _outerDelegate {
            if let should = d.textView?(self, shouldChangeTextIn: replaceRange, replacementText: markedText), should == false {
                return
            }
        }
        if let ed = editorDelegate, !ed.textEditor(self, shouldChangeTextIn: replaceRange, replacementText: markedText) {
            return
        }
        
        if existingMarkedRange == nil && allowsUndoAndRedo {
            _undoCoordinator.beginMarkedComposition(baseline: _innerText, selectedRange: _selectedTextRange.asRange)
        }
        
        var needApplyHolderAttribute = false
        if _innerText.length > 0 && existingMarkedRange != nil {
            _updateAttributesHolder()
        } else {
            needApplyHolderAttribute = true
        }
        
        _inputDelegate?.textWillChange(self)
        _inputDelegate?.selectionWillChange(self)
        
        let safeLoc = max(0, min(replaceRange.location, _innerText.length))
        let safeLen = max(0, min(replaceRange.length, _innerText.length - safeLoc))
        let safeReplaceRange = NSRange(location: safeLoc, length: safeLen)
        _recordEditDelta(editedRangeBefore: safeReplaceRange, replacementLength: markedText.utf16.count)
        _innerText.replaceCharacters(in: safeReplaceRange, with: markedText)
        
        let markedLength = markedText.utf16.count
        if markedLength == 0 {
            _markedTextRange = nil
            _selectedTextRange = _correctedTextRange(TextRange(range: NSRange(location: safeLoc, length: 0))) ?? TextRange(range: NSRange(location: 0, length: 0))
            _recordCoordinatorMutation(editedRange: NSRange(location: safeLoc, length: 0), preserveUnscaledBaseline: false)
            if allowsUndoAndRedo {
                _undoCoordinator.commitMarkedComposition(currentText: _innerText, selectedRange: _selectedTextRange.asRange)
            }
        } else {
            let newMarkedRange = _correctedTextRange(TextRange(range: NSRange(location: safeLoc, length: markedLength)))
            _markedTextRange = newMarkedRange
            if let activeMarked = newMarkedRange {
                if needApplyHolderAttribute {
                    _innerText.setAttributes(_typingAttributesHolder._bs_attributes, range: activeMarked.asRange)
                }
                _innerText._bs_removeDiscontinuousAttributes(in: activeMarked.asRange)
            }
            let clampedSelLoc = max(0, min(selectedRange.location == NSNotFound ? markedLength : selectedRange.location, markedLength))
            let clampedSelLen = max(0, min(selectedRange.length, markedLength - clampedSelLoc))
            _selectedTextRange = _correctedTextRange(TextRange(range: NSRange(location: safeLoc + clampedSelLoc, length: clampedSelLen))) ?? TextRange(range: NSRange(location: 0, length: 0))
            _recordCoordinatorMutation(editedRange: NSRange(location: safeLoc, length: markedLength), preserveUnscaledBaseline: false)
        }
        
        _inputDelegate?.selectionDidChange(self)
        _inputDelegate?.textDidChange(self)
        
        _updateOuterProperties()
        _updateLayout()
        _updateSelectionView()
        _scrollRangeToVisible(_selectedTextRange)
        
        _notifyTextDidChange()
        
        _lastTypeRange = _selectedTextRange.asRange
    }
    
    public func unmarkText() {
        let previousMarkedRange = _markedTextRange?.asRange
        let hadMarkedText = (previousMarkedRange != nil)
        _markedTextRange = nil
        contentCoordinator.updateMarkedTextRange(nil)
        _endTouchTracking()
        _hideMenu()
        if hadMarkedText {
            _inputDelegate?.textWillChange(self)
            _inputDelegate?.selectionWillChange(self)
        }
        let dirtyRanges: [NSRange]? = previousMarkedRange.map { [$0] }
        if _parseText(dirtyRanges: dirtyRanges) {
            state.needUpdate = true
        }
        if hadMarkedText && allowsUndoAndRedo {
            _undoCoordinator.commitMarkedComposition(currentText: _innerText, selectedRange: _selectedTextRange.asRange)
        }
        
        _updateIfNeeded()
        if hadMarkedText {
            _inputDelegate?.selectionDidChange(self)
            _inputDelegate?.textDidChange(self)
        }
        _updateOuterProperties()
        _updateSelectionView()
        _scrollRangeToVisible(_selectedTextRange)
        if hadMarkedText {
            _notifyTextDidChange()
            _lastTypeRange = _selectedTextRange.asRange
        }
    }
    
    public func replace(_ range: UITextRange, withText text: String) {
        _replaceRangeWithUndo(range, withText: text, kind: text.isEmpty ? .delete : .typing)
    }

    internal func _replaceRangeWithUndo(_ range: UITextRange, withText text: String, kind: BSUndoEditKind) {
        guard let textRange = range as? TextRange else {
            return
        }
        var range = textRange
        let text = text
        
        if range.asRange.length == 0 && text == "" {
            return
        }
        guard let corrected = _correctedTextRange(range) else {
            return
        }
        range = corrected
        
        if let d = _outerDelegate {
            if let should = d.textView?(self, shouldChangeTextIn: range.asRange, replacementText: text), should == false {
                return
            }
        }
        if let ed = editorDelegate, !ed.textEditor(self, shouldChangeTextIn: range.asRange, replacementText: text) {
            return
        }
        
        let shouldRecordUndo = allowsUndoAndRedo && _markedTextRange == nil && !state.insideUndoBlock
        let beforeText: NSAttributedString? = shouldRecordUndo ? ((_innerText.copy() as? NSAttributedString) ?? NSAttributedString()) : nil
        let beforeSelection = _selectedTextRange.asRange

        var useInnerAttributes = false
        if _innerText.length > 0 {
            if range.start.offset == 0 && range.end.offset == _innerText.length {
                if text == "" {
                    var attrs = _innerText._bs_attributes(at: 0)
                    for k in NSMutableAttributedString._bs_allDiscontinuousAttributeKeys() {
                        attrs?.removeValue(forKey: k)
                    }
                    _typingAttributesHolder._bs_setAllAttributes(attrs)
                }
            }
        } else {
            useInnerAttributes = true
        }
        var applyTypingAttributes = false
        if state.typingAttributesOnce {
            state.typingAttributesOnce = false
            if !useInnerAttributes {
                if range.asRange.length == 0 && text != "" {
                    applyTypingAttributes = true
                }
            }
        }
        
        state.selectedWithoutEdit = false
        state.deleteConfirm = false
        _endTouchTracking()
        _hideMenu()
        
        _replace(range, withText: text, notifyToDelegate: true)
        let newRange = NSRange(location: range.asRange.location, length: text.utf16.count)
        if useInnerAttributes {
            _innerText._bs_setAttributes(_typingAttributesHolder._bs_attributes)
        } else if applyTypingAttributes {
            for (key, obj) in _typingAttributesHolder._bs_attributes ?? [:] {
                self._innerText._bs_set(attribute: key, value: obj, range: newRange)
            }
        }
        _recordCoordinatorMutation(editedRange: newRange, preserveUnscaledBaseline: false)
        _parseText(dirtyRanges: [newRange])
        if let beforeText = beforeText {
            _undoCoordinator.recordEdit(
                kind: kind,
                beforeText: beforeText,
                afterText: _innerText,
                beforeSelectedRange: beforeSelection,
                afterSelectedRange: _selectedTextRange.asRange
            )
        }
        _updateOuterProperties()
        _update()
        
        if isFirstResponder {
            _scrollRangeToVisible(_selectedTextRange)
        }
        
        _notifyTextDidChange()
        
        _lastTypeRange = _selectedTextRange.asRange
    }
    
    public func setBaseWritingDirection(_ writingDirection: NSWritingDirection, for range: UITextRange) {
        
        guard var range = range as? TextRange,
              let corrected = _correctedTextRange(range) else {
            return
        }
        range = corrected
        _recordEditDelta(editedRangeBefore: range.asRange, replacementLength: range.asRange.length)
        _innerText._bs_set(baseWritingDirection: writingDirection, range: range.asRange)
        _commitUpdate()
    }
    
    public func text(in range: UITextRange) -> String? {
        guard var range = range as? TextRange else {
            return ""
        }
        guard let r = _correctedTextRange(range) else {
            return ""
        }
        range = r
        let tmpstr = _innerText.attributedSubstring(from: range.asRange)
        return tmpstr.string
    }
    
    public func baseWritingDirection(for position: UITextPosition, in direction: UITextStorageDirection) -> NSWritingDirection {
        
        guard var position = position as? TextPosition else {
            return .natural
        }
        _updateIfNeeded()
        
        guard let p = _correctedTextPosition(position) else {
            return .natural
        }
        position = p
        
        if _innerText.length == 0 {
            return .natural
        }
        var idx = position.offset
        if idx == _innerText.length {
            idx -= 1
        }
        
        guard let attrs = _innerText._bs_attributes(at: idx),
              let rawStyle = attrs[NSAttributedString.Key.paragraphStyle] else {
            return .natural
        }
        if let nsStyle = rawStyle as? NSParagraphStyle {
            return nsStyle.baseWritingDirection
        }
        let cfStyle = rawStyle as AnyObject
        if CFGetTypeID(cfStyle) == CTParagraphStyleGetTypeID() {
            let paraStyle = cfStyle as! CTParagraphStyle
            var baseWritingDirection = CTWritingDirection.natural
            if CTParagraphStyleGetValueForSpecifier(paraStyle, .baseWritingDirection, MemoryLayout<CTWritingDirection>.size, &baseWritingDirection) {
                return NSWritingDirection(rawValue: Int(baseWritingDirection.rawValue)) ?? .natural
            }
        }
        
        return .natural
    }
    
    public var beginningOfDocument: UITextPosition {
        return TextPosition(offset: 0)
    }
    
    public var endOfDocument: UITextPosition {
        return TextPosition(offset: _innerText.length)
    }
    
    public func position(from position: UITextPosition, offset: Int) -> UITextPosition? {
        if offset == 0 {
            return position
        }
        
        guard let textPosition = position as? TextPosition else {
            return nil
        }
        let location = textPosition.offset
        var newLocation: Int = location + offset
        if newLocation < 0 || newLocation > _innerText.length {
            return nil
        }
        
        if newLocation != 0 && newLocation != _innerText.length {
            // fix emoji
            _updateIfNeeded()
            let extendRange: TextRange? = _innerLayout?.textRange(byExtending: TextPosition(offset: newLocation))
            if extendRange?.asRange.length ?? 0 > 0 {
                if offset < 0 {
                    newLocation = extendRange?.start.offset ?? 0
                } else {
                    newLocation = extendRange?.end.offset ?? 0
                }
            }
        }
        
        let p = TextPosition(offset: newLocation)
        return _correctedTextPosition(p)
    }
    
    public func position(from position: UITextPosition, in direction: UITextLayoutDirection, offset: Int) -> UITextPosition? {
        _updateIfNeeded()
        let range: TextRange? = _innerLayout?.textRange(byExtending: position as? TextPosition, in: direction, offset: offset)
        
        var forward: Bool
        if _innerContainer.isVerticalForm {
            forward = direction == .left || direction == .down
        } else {
            forward = direction == .down || direction == .right
        }
        if !forward && offset < 0 {
            forward = !forward
        }
        
        var newPosition: TextPosition? = forward ? range?.end : range?.start
        if let pos = newPosition, pos.offset > _innerText.length {
            newPosition = TextPosition(offset: _innerText.length, affinity: TextAffinity.backward)
        }
        
        return _correctedTextPosition(newPosition)
    }
    
    public func textRange(from fromPosition: UITextPosition, to toPosition: UITextPosition) -> UITextRange? {
        guard let p = fromPosition as? TextPosition,
              let q = toPosition as? TextPosition else {
            return nil
        }
        return TextRange(start: p, end: q)
    }
    
    public func compare(_ position: UITextPosition, to other: UITextPosition) -> ComparisonResult {
        return (position as? TextPosition)?.compare(other as? TextPosition) ?? .orderedAscending
    }
    
    public func offset(from: UITextPosition, to toPosition: UITextPosition) -> Int {
        guard let fromPos = from as? TextPosition,
              let toPos = toPosition as? TextPosition else {
            return 0
        }
        return toPos.offset - fromPos.offset
    }
    
    public func position(within range: UITextRange, farthestIn direction: UITextLayoutDirection) -> UITextPosition? {
        guard let nsRange = (range as? TextRange)?.asRange else {
            return nil
        }
        if direction == .left || direction == .up {
            return TextPosition(offset: nsRange.location)
        } else {
            return TextPosition(offset: nsRange.location + nsRange.length, affinity: TextAffinity.backward)
        }
    }
    
    public func characterRange(byExtending position: UITextPosition, in direction: UITextLayoutDirection) -> UITextRange? {
        guard let textPos = position as? TextPosition else {
            return nil
        }
        _updateIfNeeded()
        let range: TextRange? = _innerLayout?.textRange(byExtending: textPos, in: direction, offset: 1)
        return _correctedTextRange(range)
    }
    
    public func closestPosition(to point: CGPoint) -> UITextPosition? {
        var point = point
        _updateIfNeeded()
        point = _convertPoint(toLayout: point)
        let position = _innerLayout?.closestPosition(to: point)
        return _correctedTextPosition(position)
    }
    
    public func closestPosition(to point: CGPoint, within range: UITextRange) -> UITextPosition? {
        
        guard var range = range as? TextRange else {
            return nil
        }
        
        guard var pos = closestPosition(to: point) as? TextPosition else {
            return nil
        }
        
        guard let corrected = _correctedTextRange(range) else {
            return nil
        }
        range = corrected
        if pos.compare(range.start) == .orderedAscending {
            pos = range.start
        } else if pos.compare(range.end) == .orderedDescending {
            pos = range.end
        }
        return pos
    }
    
    public func characterRange(at point: CGPoint) -> UITextRange? {
        var point = point
        _updateIfNeeded()
        point = _convertPoint(toLayout: point)
        let r = _innerLayout?.closestTextRange(at: point)
        return _correctedTextRange(r)
    }
    
    public func firstRect(for range: UITextRange) -> CGRect {
        guard let textRange = range as? TextRange else {
            return .zero
        }
        _updateIfNeeded()
        guard let layout = _innerLayout else {
            return .zero
        }
        var rect: CGRect = layout.firstRect(for: textRange)
        if rect.isNull {
            rect = CGRect.zero
        }
        return _convertRect(fromLayout: rect)
    }
    
    public func caretRect(for position: UITextPosition) -> CGRect {
        guard let textPos = position as? TextPosition else {
            return .zero
        }
        _updateIfNeeded()
        guard let layout = _innerLayout else {
            return .zero
        }
        var caretRect: CGRect = layout.caretRect(for: textPos)
        if !caretRect.isNull {
            caretRect = _convertRect(fromLayout: caretRect)
            caretRect = caretRect.standardized
            if isVerticalForm {
                if caretRect.size.height == 0 {
                    caretRect.size.height = 2
                    caretRect.origin.y -= 2 * 0.5
                }
                if caretRect.origin.y < 0 {
                    caretRect.origin.y = 0
                } else if caretRect.origin.y + caretRect.size.height > bounds.size.height {
                    caretRect.origin.y = bounds.size.height - caretRect.size.height
                }
            } else {
                if caretRect.size.width == 0 {
                    caretRect.size.width = 2
                    caretRect.origin.x -= 2 * 0.5
                }
                if caretRect.origin.x < 0 {
                    caretRect.origin.x = 0
                } else if caretRect.origin.x + caretRect.size.width > bounds.size.width {
                    caretRect.origin.x = bounds.size.width - caretRect.size.width
                }
            }
            return TextUtilities.textCGRect(pixelRound: caretRect)
        }
        return CGRect.zero
    }
    
    public func selectionRects(for range: UITextRange) -> [UITextSelectionRect] {
        _updateIfNeeded()
        guard let r = range as? TextRange else {
            return []
        }
        let rects = _innerLayout?.selectionRects(for: r)
        
        for rect in rects ?? [] {
            rect.rect = self._convertRect(fromLayout: rect.rect)
        }
        return rects ?? []
    }
    
    // MARK: - @protocol UITextInput optional
    
    public var selectionAffinity: UITextStorageDirection {
        get {
            if _selectedTextRange.end.affinity == TextAffinity.forward {
                return .forward
            } else {
                return .backward
            }
        }
        set(selectionAffinity) {
            _selectedTextRange = TextRange(range: _selectedTextRange.asRange, affinity: selectionAffinity == .forward ? TextAffinity.forward : TextAffinity.backward)
            _updateSelectionView()
        }
    }
    
    public func textStyling(at position: UITextPosition, in direction: UITextStorageDirection) -> [NSAttributedString.Key : Any]? {
        guard let position = position as? TextPosition else {
            return nil
        }
        if _innerText.length == 0 {
            return _typingAttributesHolder._bs_attributes
        }
        var attrs: [NSAttributedString.Key : Any]? = nil
        if 0 <= position.offset && position.offset <= _innerText.length {
            var ofs = position.offset
            if position.offset == _innerText.length || direction == .backward {
                ofs = ofs - 1
            }
            ofs = max(0, min(ofs, _innerText.length - 1))
            attrs = _innerText.attributes(at: ofs, effectiveRange: nil)
        }
        return attrs
    }
    
    public func position(within range: UITextRange, atCharacterOffset offset: Int) -> UITextPosition? {
        guard let range = range as? TextRange else {
            return nil
        }
        if offset < range.start.offset || offset > range.end.offset {
            return nil
        }
        if offset == range.start.offset {
            return range.start
        } else if offset == range.end.offset {
            return range.end
        } else {
            return TextPosition(offset: offset)
        }
    }
    
    public func characterOffset(of position: UITextPosition, within range: UITextRange) -> Int {
        guard let position = position as? TextPosition else {
            return NSNotFound
        }
        return position.offset
    }
}
