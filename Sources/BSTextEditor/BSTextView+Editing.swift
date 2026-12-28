//
//  BSTextView+Editing.swift
//  BSText
//
//  Delta undo/redo, text replacement, parser, data detector, and pasteboard helpers.
//

import UIKit
import BSTextCore
import BSTextRender

extension BSTextView {

    package func _canPaste(from pasteboard: UIPasteboard) -> Bool {
        if pasteboard.hasStrings {
            return true
        }
        if allowsPasteAttributedString && pasteboard.contains(pasteboardTypes: [UIPasteboard.UTTypeAttributedString]) {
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
        if allowsCopyAttributedString {
            let text: NSAttributedString = _innerText.attributedSubstring(from: _selectedTextRange.asRange)
            if text.length > 0 {
                UIPasteboard.general.bs_AttributedString = text
            }
        } else {
            let string = _innerText._bs_plainText(for: _selectedTextRange.asRange)
            if (string?.utf16.count ?? 0) > 0 {
                UIPasteboard.general.string = string
            }
        }
    }
    
    /// Update the text view state when pasteboard changed.
    @objc
    internal func _pasteboardChanged() {
        if state.showingMenu {
            if #available(iOS 16.0, *) {
                // UIEditMenuInteraction refreshes menu items automatically.
            } else {
                UIMenuController.shared.update()
            }
        }
    }

    /// Applies a mutation directly to the backing attributed text as a delta undo/redo step
    /// instead of resetting the entire undo history.
    public func performIncrementalEdit(selectedRange newSelection: NSRange? = nil, _ mutation: (NSMutableAttributedString) -> Void) {
        _saveToUndoStack()
        _resetRedoStack()

        state.selectedWithoutEdit = false
        state.deleteConfirm = false
        _endTouchTracking()
        _hideMenu()

        _inputDelegate?.selectionWillChange(self)
        _inputDelegate?.textWillChange(self)

        mutation(_innerText)
        _invalidateIncrementalLayout()
        _parseText()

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

        _updateOuterProperties()
        _updateLayout()
        _updateSelectionView()
        if isFirstResponder {
            _scrollRangeToVisible(_selectedTextRange)
        }
        _outerDelegate?.textViewDidChange?(self)
        NotificationCenter.default.post(name: NSNotification.Name(rawValue: BSTextView.textViewTextDidChangeNotification), object: self)

        _saveToUndoStack()
    }
    
    /// Whether the position is valid (not out of bounds).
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
            var newRange = NSRange(location: 0, length: 0)
            // fixbug 修复连续输入 Emoji 时出现的乱码的问题，原因：NSString 中 Emoji 表情的 length 等于2，而 Swift 中 Emoji 的 Count 等于1，_innerText 继承于 NSString，所以此处用 (text as NSString).length
            // now use text.utf16.count replace (text as NSString).length
            newRange.location = _selectedTextRange.start.offset + text.utf16.count
            _selectedTextRange = TextRange(range: newRange)
            if notify {
                _inputDelegate?.selectionDidChange(self)
            }
        } else {
            if range.asRange.length != text.utf16.count {
                if notify {
                    _inputDelegate?.selectionWillChange(self)
                }
                let unionRange: NSRange = NSIntersectionRange(_selectedTextRange.asRange, range.asRange)
                if unionRange.length == 0 {
                    // no intersection
                    if range.end.offset <= _selectedTextRange.start.offset {
                        let ofs = text.utf16.count - range.asRange.length
                        var newRange = _selectedTextRange.asRange
                        newRange.location += ofs
                        _selectedTextRange = TextRange(range: newRange)
                    }
                } else if unionRange.length == _selectedTextRange.asRange.length {
                    // target range contains selected range
                    _selectedTextRange = TextRange(range: NSRange(location: range.start.offset + text.utf16.count, length: 0))
                } else if range.start.offset >= _selectedTextRange.start.offset && range.end.offset <= _selectedTextRange.end.offset {
                    // target range inside selected range
                    let ofs = text.utf16.count - range.asRange.length
                    var newRange: NSRange = _selectedTextRange.asRange
                    newRange.length += ofs
                    _selectedTextRange = TextRange(range: newRange)
                } else {
                    // interleaving
                    if range.start.offset < _selectedTextRange.start.offset {
                        var newRange: NSRange = _selectedTextRange.asRange
                        newRange.location = range.start.offset + text.utf16.count
                        newRange.length -= unionRange.length
                        _selectedTextRange = TextRange(range: newRange)
                    } else {
                        var newRange: NSRange = _selectedTextRange.asRange
                        newRange.length -= unionRange.length
                        _selectedTextRange = TextRange(range: newRange)
                    }
                }
                _selectedTextRange = _correctedTextRange(_selectedTextRange)!
                if notify {
                    _inputDelegate?.selectionDidChange(self)
                }
            }
        }
    }
    
    /// Save current typing attributes to the attributes holder.
    internal func _updateAttributesHolder() {
        if _innerText.length > 0 {
            let index: Int = _selectedTextRange.end.offset == 0 ? 0 : _selectedTextRange.end.offset - 1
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
    
    /// Parse text with `textParser` and update the _selectedTextRange.
    /// @return Whether changed (text or selection)
    @discardableResult
    internal func _parseText() -> Bool {
        if _markedTextRange != nil {
            return false
        }
        if let textParser = textParser {
            let oldTextRange = _selectedTextRange
            var newRange = _selectedTextRange.asRange
            
            _inputDelegate?.textWillChange(self)
            let textChanged = textParser.parseText(_innerText, selectedRange: &newRange)
            _inputDelegate?.textDidChange(self)
            if textChanged {
                _invalidateIncrementalLayout()
            }
            
            let newTextRange = _correctedTextRange(TextRange(range: newRange)) ?? _selectedTextRange
            
            if !(oldTextRange == newTextRange) {
                _inputDelegate?.selectionWillChange(self)
                _selectedTextRange = newTextRange
                _inputDelegate?.selectionDidChange(self)
            }
            return textChanged
        }
        return false
    }
    
    /// Returns whether the text should be detected by the data detector.
    internal func _shouldDetectText() -> Bool {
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
    
    /// Detect the data in text and add highlight to the data range.
    /// @return Whether detected.
    internal func _detectText(_ text: NSMutableAttributedString?) -> Bool {
        
        guard let text = text, text.length > 0 else {
            return false
        }
        if !_shouldDetectText() {
            return false
        }
        
        var detected = false
        _dataDetector?.enumerateMatches(in: text.string, options: [], range: NSRange(location: 0, length: text.length), using: { result, flags, stop in
            switch result!.resultType {
            case .date, .address, .link, .phoneNumber:
                detected = true
                if self.highlightTextAttributes?.count ?? 0 > 0 {
                    let highlight = TextHighlight(attributes: self.highlightTextAttributes)
                    text._bs_set(textHighlight: highlight, range: result!.range)
                }
                if self.linkTextAttributes?.count ?? 0 > 0 {
                    for (key, obj) in self.linkTextAttributes! {
                        text._bs_set(attribute: key, value: obj, range: result!.range)
                    }
                }
            default:
                break
            }
        })
        return detected
    }
    
    /// Returns the `root` view controller (returns nil if not found).
    /// Clear the undo and redo stack, and capture current state as baseline.
    internal func _resetUndoAndRedoStack() {
        _invalidateIncrementalLayout()
        _undoManager.reset(baseline: _innerText, selectedRange: _selectedTextRange.asRange)
        _lastTypeRange = _selectedTextRange.asRange
    }
    
    /// Clear the redo stack.
    internal func _resetRedoStack() {
        _undoManager.clearRedo()
    }
    
    /// Capture current minimal delta to the undo stack.
    internal func _saveToUndoStack() {
        guard allowsUndoAndRedo else { return }
        _undoManager.saveCheckpoint(currentText: _innerText, selectedRange: _selectedTextRange.asRange)
        _lastTypeRange = _selectedTextRange.asRange
    }
    
    internal func _canUndo() -> Bool {
        guard allowsUndoAndRedo else { return false }
        return _undoManager.canUndo(currentText: _innerText)
    }
    
    internal func _canRedo() -> Bool {
        guard allowsUndoAndRedo else { return false }
        return _undoManager.canRedo()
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
        _outerDelegate?.textViewDidChange?(self)
        NotificationCenter.default.post(name: NSNotification.Name(rawValue: BSTextView.textViewTextDidChangeNotification), object: self)
    }
    
    internal func _undo() {
        guard _canUndo() else { return }
        guard let result = _undoManager.undo(currentText: _innerText, currentSelectedRange: _selectedTextRange.asRange) else {
            return
        }
        _applyUndoOrRedo(text: result.text, selectedRange: result.selectedRange)
    }
    
    internal func _redo() {
        guard _canRedo() else { return }
        guard let result = _undoManager.redo(currentText: _innerText, currentSelectedRange: _selectedTextRange.asRange) else {
            return
        }
        _applyUndoOrRedo(text: result.text, selectedRange: result.selectedRange)
    }
    
    internal func _restoreFirstResponderAfterUndoAlert() {
        if state.firstResponderBeforeUndoAlert {
            perform(#selector(self.becomeFirstResponder), with: nil, afterDelay: 0)
        }
    }
    
    /// Show undo alert if it can undo or redo.
    internal func _showUndoRedoAlert() {
        state.firstResponderBeforeUndoAlert = isFirstResponder
        let strings = _localizedUndoStrings()
        let canUndo = _canUndo()
        let canRedo = _canRedo()
        
        let ctrl: UIViewController? = _getRootViewController()
        
        if canUndo && canRedo {
            
            let alert = UIAlertController(title: strings[4], message: "", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: strings[3], style: .default, handler: { [weak self] action in
                self?._undo()
                self?._restoreFirstResponderAfterUndoAlert()
            }))
            alert.addAction(UIAlertAction(title: strings[2], style: .default, handler: { [weak self] action in
                self?._redo()
                self?._restoreFirstResponderAfterUndoAlert()
            }))
            alert.addAction(UIAlertAction(title: strings[0], style: .cancel, handler: { [weak self] action in
                self?._restoreFirstResponderAfterUndoAlert()
            }))
            ctrl?.present(alert, animated: true)
        } else if canUndo {
            
            let alert = UIAlertController(title: strings[4], message: "", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: strings[3], style: .default, handler: { [weak self] action in
                self?._undo()
                self?._restoreFirstResponderAfterUndoAlert()
            }))
            alert.addAction(UIAlertAction(title: strings[0], style: .cancel, handler: { [weak self] action in
                self?._restoreFirstResponderAfterUndoAlert()
            }))
            ctrl?.present(alert, animated: true)
        } else if canRedo {
            let alert = UIAlertController(title: strings[2], message: "", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: strings[1], style: .default, handler: { [weak self] action in
                self?._redo()
                self?._restoreFirstResponderAfterUndoAlert()
            }))
            alert.addAction(UIAlertAction(title: strings[0], style: .cancel, handler: { [weak self] action in
                self?._restoreFirstResponderAfterUndoAlert()
            }))
            ctrl?.present(alert, animated: true)
        }
    }
    
    static let localizedUndoStringsDic =
        ["ar": ["إلغاء", "إعادة", "إعادة الكتابة", "تراجع", "تراجع عن الكتابة"], "ca": ["Cancel·lar", "Refer", "Refer l’escriptura", "Desfer", "Desfer l’escriptura"], "cs": ["Zrušit", "Opakovat akci", "Opakovat akci Psát", "Odvolat akci", "Odvolat akci Psát"], "da": ["Annuller", "Gentag", "Gentag Indtastning", "Fortryd", "Fortryd Indtastning"], "de": ["Abbrechen", "Wiederholen", "Eingabe wiederholen", "Widerrufen", "Eingabe widerrufen"], "el": ["Ακύρωση", "Επανάληψη", "Επανάληψη πληκτρολόγησης", "Αναίρεση", "Αναίρεση πληκτρολόγησης"], "en": ["Cancel", "Redo", "Redo Typing", "Undo", "Undo Typing"], "es": ["Cancelar", "Rehacer", "Rehacer escritura", "Deshacer", "Deshacer escritura"], "es_MX": ["Cancelar", "Rehacer", "Rehacer escritura", "Deshacer", "Deshacer escritura"], "fi": ["Kumoa", "Tee sittenkin", "Kirjoita sittenkin", "Peru", "Peru kirjoitus"], "fr": ["Annuler", "Rétablir", "Rétablir la saisie", "Annuler", "Annuler la saisie"], "he": ["ביטול", "חזור על הפעולה האחרונה", "חזור על הקלדה", "בטל", "בטל הקלדה"], "hr": ["Odustani", "Ponovi", "Ponovno upiši", "Poništi", "Poništi upisivanje"], "hu": ["Mégsem", "Ismétlés", "Gépelés ismétlése", "Visszavonás", "Gépelés visszavonása"], "id": ["Batalkan", "Ulang", "Ulang Pengetikan", "Kembalikan", "Batalkan Pengetikan"], "it": ["Annulla", "Ripristina originale", "Ripristina Inserimento", "Annulla", "Annulla Inserimento"], "ja": ["キャンセル", "やり直す", "やり直す - 入力", "取り消す", "取り消す - 入力"], "ko": ["취소", "실행 복귀", "입력 복귀", "실행 취소", "입력 실행 취소"], "ms": ["Batal", "Buat semula", "Ulang Penaipan", "Buat asal", "Buat asal Penaipan"], "nb": ["Avbryt", "Utfør likevel", "Utfør skriving likevel", "Angre", "Angre skriving"], "nl": ["Annuleer", "Opnieuw", "Opnieuw typen", "Herstel", "Herstel typen"], "pl": ["Anuluj", "Przywróć", "Przywróć Wpisz", "Cofnij", "Cofnij Wpisz"], "pt": ["Cancelar", "Refazer", "Refazer Digitação", "Desfazer", "Desfazer Digitação"], "pt_PT": ["Cancelar", "Refazer", "Refazer digitar", "Desfazer", "Desfazer digitar"], "ro": ["Renunță", "Refă", "Refă tastare", "Anulează", "Anulează tastare"], "ru": ["Отменить", "Повторить", "Повторить набор на клавиатуре", "Отменить", "Отменить набор на клавиатуре"], "sk": ["Zrušiť", "Obnoviť", "Obnoviť písanie", "Odvolať", "Odvolať písanie"], "sv": ["Avbryt", "Gör om", "Gör om skriven text", "Ångra", "Ångra skriven text"], "th": ["ยกเลิก", "ทำกลับมาใหม่", "ป้อนกลับมาใหม่", "เลิกทำ", "เลิกป้อน"], "tr": ["Vazgeç", "Yinele", "Yazmayı Yinele", "Geri Al", "Yazmayı Geri Al"], "uk": ["Скасувати", "Повторити", "Повторити введення", "Відмінити", "Відмінити введення"], "vi": ["Hủy", "Làm lại", "Làm lại thao tác Nhập", "Hoàn tác", "Hoàn tác thao tác Nhập"], "zh": ["取消", "重做", "重做键入", "撤销", "撤销键入"], "zh_CN": ["取消", "重做", "重做键入", "撤销", "撤销键入"], "zh_HK": ["取消", "重做", "重做輸入", "還原", "還原輸入"], "zh_TW": ["取消", "重做", "重做輸入", "還原", "還原輸入"]]
    
    static let localizedUndoStrings: [String] = {
        var strings: [String] = []
        
        var preferred = Bundle.main.preferredLocalizations.first ?? ""
        if preferred == "" {
            preferred = "English"
        }
        var canonical = NSLocale.canonicalLocaleIdentifier(from: preferred)
        if canonical == "" {
            canonical = "en"
        }
        strings = localizedUndoStringsDic[canonical] ?? []
        if strings.count == 0 && ((canonical as NSString).range(of: "_").location != NSNotFound) {
            
            if let prefix = canonical.components(separatedBy: "_").first, prefix != "" {
                strings = localizedUndoStringsDic[prefix] ?? []
            }
        }
        if strings.count == 0 {
            strings = localizedUndoStringsDic["en"] ?? []
        }
        
        return strings
    }()
    
    internal func _localizedUndoStrings() -> [String] {
        return BSTextView.localizedUndoStrings
    }
    
    /// Returns the default font for text view (same as CoreText).
    internal static let _defaultFont = UIFont.systemFont(ofSize: 12)
    
}
