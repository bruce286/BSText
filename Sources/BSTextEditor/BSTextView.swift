//
//  BSTextView.swift
//  BSText
//
//  Created by BlueSky on 2018/12/20.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import UIKit
import CoreText
import os
import BSTextCore
import BSTextRender

/**
 The TextViewDelegate protocol defines a set of optional methods you can use
 to receive editing-related messages for BSTextView objects.
 
 @discussion The API and behavior is similar to UITextViewDelegate,
 see UITextViewDelegate's documentation for more information.
 */
@MainActor
@objc public protocol TextViewDelegate: UIScrollViewDelegate {
    
    @objc optional func textViewShouldBeginEditing(_ textView: BSTextView) -> Bool
    @objc optional func textViewShouldEndEditing(_ textView: BSTextView) -> Bool
    @objc optional func textViewDidBeginEditing(_ textView: BSTextView)
    @objc optional func textViewDidEndEditing(_ textView: BSTextView)
    @objc optional func textView(_ textView: BSTextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool
    @objc optional func textViewDidChange(_ textView: BSTextView)
    @objc optional func textViewDidChangeSelection(_ textView: BSTextView)
    @objc optional func textView(_ textView: BSTextView, shouldTap highlight: TextHighlight, in characterRange: NSRange) -> Bool
    @objc optional func textView(_ textView: BSTextView, didTap highlight: TextHighlight, in characterRange: NSRange, rect: CGRect)
    @objc optional func textView(_ textView: BSTextView, shouldLongPress highlight: TextHighlight, in characterRange: NSRange) -> Bool
    @objc optional func textView(_ textView: BSTextView, didLongPress highlight: TextHighlight, in characterRange: NSRange, rect: CGRect)
}

internal let kDefaultUndoLevelMax: Int = 20

internal let kTextViewLongPressMinimumDuration = 0.5
internal let kTextViewLongPressAllowableMovement: Float = 10.0

internal let kTextViewHighlightFadeDuration: TimeInterval = 0.15

fileprivate let kDefaultInset = UIEdgeInsets(top: 6, left: 4, bottom: 6, right: 4)
fileprivate let kDefaultVerticalInset = UIEdgeInsets(top: 4, left: 6, bottom: 4, right: 6)

public enum TextGrabberDirection : UInt {
    case none = 0
    case start = 1
    case end = 2
}

public enum TextMoveDirection : UInt {
    case none = 0
    case left = 1
    case top = 2
    case right = 3
    case bottom = 4
}

/**
 The BSTextView class implements the behavior for a scrollable, multiline text region.
 
 @discussion The API and behavior is similar to UITextView, but provides more features:
 
 * It extends the CoreText attributes to support more text effects.
 * It allows to add UIImage, UIView and CALayer as text attachments.
 * It allows to add 'highlight' link to some range of text to allow user interact with.
 * It allows to add exclusion paths to control text container's shape.
 * It supports vertical form layout to display and edit CJK text.
 * It allows user to copy/paste image and attributed text from/to text view.
 * It allows to set an attributed text as placeholder.
 
 See NSAttributedStringExtension.swift for more convenience methods to set the attributes.
 See TextAttribute.swift and TextLayout.swift for more information.
 */
open class BSTextView: UIScrollView, UITextInput, UITextInputTraits, UIScrollViewDelegate, TextDebugTarget, NSSecureCoding {
    
    public lazy var tokenizer: UITextInputTokenizer = UITextInputStringTokenizer(textInput: self)
    public var markedTextRange: UITextRange? {
        get { return _markedTextRange }
        set { _markedTextRange = newValue as? TextRange }
    }
    
    @objc public static let textViewTextDidBeginEditingNotification = "TextViewTextDidBeginEditing"
    @objc public static let textViewTextDidChangeNotification = "TextViewTextDidChange"
    @objc public static let textViewTextDidEndEditingNotification = "TextViewTextDidEndEditing"
    
    // MARK: - Accessing the Delegate
    ///*****************************************************************************
    /// @name Accessing the Delegate
    ///*****************************************************************************
    @objc open weak override var delegate: UIScrollViewDelegate? {
        set {
            if let textDelegate = newValue as? TextViewDelegate {
                _outerDelegate = textDelegate
                _scrollDelegate = nil
            } else {
                _outerDelegate = nil
                _scrollDelegate = newValue
            }
        }
        get {
            return _outerDelegate ?? _scrollDelegate
        }
    }
    
    // MARK: - Configuring the Text Attributes
    ///*****************************************************************************
    /// @name Configuring the Text Attributes
    ///*****************************************************************************
    
    internal var _text = ""
    /**
     The text displayed by the text view.
     Set a new value to this property also replaces the text in `attributedText`.
     Get the value returns the plain text in `attributedText`.
     */
    @objc public var text: String {
        set {
            if _text == newValue {
                return
            }
            _setText(newValue)
            
            state.selectedWithoutEdit = false
            state.deleteConfirm = false
            _endTouchTracking()
            _hideMenu()
            _resetUndoAndRedoStack()
            _replaceRangeWithUndo(TextRange(range: NSRange(location: 0, length: _innerText.length)), withText: _text, kind: .programmatic)
            _undoCoordinator.reset(baseline: _innerText, selectedRange: _selectedTextRange.asRange)
            _lastTypeRange = _selectedTextRange.asRange
        }
        get {
            return _text
        }
    }
    
    internal lazy var _font: UIFont? = BSTextView._defaultFont
    /**
     The font of the text. Default is 12-point system font.
     Set a new value to this property also causes the new font to be applied to the entire `attributedText`.
     Get the value returns the font at the head of `attributedText`.
     */
    @objc public var font: UIFont? {
        set {
            if _font == newValue {
                return
            }
            _setFont(newValue)
            
            contentCoordinator.defaultFont = newValue ?? BSTextView._defaultFont
            state.typingAttributesOnce = false
            _typingAttributesHolder._bs_setAllFont(newValue)
            _innerText._bs_setAllFont(newValue)
            _recordCoordinatorMutation(editedRange: nil, preserveUnscaledBaseline: false)
            if adjustsFontForContentSizeCategory && _innerText.length > 0 {
                _applyDynamicTypeScalingIfNeeded()
            }
            _resetUndoAndRedoStack()
            _commitUpdate()
        }
        get {
            return _font
        }
    }
    
    internal var _textColor: UIColor? = UIColor.black
    /**
     The color of the text. Default is black.
     Set a new value to this property also causes the new color to be applied to the entire `attributedText`.
     Get the value returns the color at the head of `attributedText`.
     */
    @objc public var textColor: UIColor? {
        set {
            if _textColor == newValue {
                return
            }
            _setTextColor(newValue)
            
            contentCoordinator.defaultTextColor = newValue ?? .black
            state.typingAttributesOnce = false
            _typingAttributesHolder._bs_setAllColor(newValue)
            _innerText._bs_setAllColor(newValue)
            _recordCoordinatorMutation(editedRange: nil, preserveUnscaledBaseline: false)
            _resetUndoAndRedoStack()
            _commitUpdate()
        }
        get {
            return _textColor
        }
    }
    
    internal var _textAlignment = NSTextAlignment.natural
    /**
     The technique to use for aligning the text. Default is NSTextAlignmentNatural.
     Set a new value to this property also causes the new alignment to be applied to the entire `attributedText`.
     Get the value returns the alignment at the head of `attributedText`.
     */
    @objc public var textAlignment: NSTextAlignment {
        set {
            if _textAlignment == newValue {
                return
            }
            _setTextAlignment(newValue)
            
            contentCoordinator.textAlignment = newValue
            _typingAttributesHolder._bs_setAllAlignment(newValue)
            _innerText._bs_setAllAlignment(newValue)
            _recordCoordinatorMutation(editedRange: nil, preserveUnscaledBaseline: false)
            _resetUndoAndRedoStack()
            _commitUpdate()
        }
        get {
            return _textAlignment
        }
    }
    
    internal var _textVerticalAlignment = TextVerticalAlignment.top
    /**
     The text vertical aligmnent in container. Default is TextVerticalAlignmentTop.
     */
    @objc public var textVerticalAlignment: TextVerticalAlignment {
        set {
            if _textVerticalAlignment == newValue {
                return
            }
            willChangeValue(forKey: "textVerticalAlignment")
            _textVerticalAlignment = newValue
            didChangeValue(forKey: "textVerticalAlignment")
            _containerView.textVerticalAlignment = newValue
            _commitUpdate()
        }
        get {
            return _textVerticalAlignment
        }
    }
    
    internal var _dataDetectorTypes = UIDataDetectorTypes.init(rawValue: 0)
    /**
     The types of data converted to clickable URLs in the text view. Default is UIDataDetectorTypeNone.
     The tap or long press action should be handled by delegate.
     */
    @objc public var dataDetectorTypes: UIDataDetectorTypes {
        set {
            if _dataDetectorTypes == newValue {
                return
            }
            _setDataDetectorTypes(newValue)
            let type = TextUtilities.textCheckingType(from: newValue)
            _dataDetector = type.rawValue != 0 ? try? NSDataDetector(types: type.rawValue) : nil
            _resetUndoAndRedoStack()
            _commitUpdate()
        }
        get {
            return _dataDetectorTypes
        }
    }
    
    internal var _linkTextAttributes: [NSAttributedString.Key : Any]?
    /**
     The attributes to apply to links at normal state. Default is light blue color.
     When a range of text is detected by the `dataDetectorTypes`, this value would be
     used to modify the original attributes in the range.
     */
    @objc public var linkTextAttributes: [NSAttributedString.Key : Any]? {
        set {
            let dic1 = _linkTextAttributes as NSDictionary?, dic2 = newValue as NSDictionary?
            if dic1 == dic2 || dic1?.isEqual(dic2) ?? false {
                return
            }
            _setLinkTextAttributes(newValue)
            if _dataDetector != nil {
                _commitUpdate()
            }
        }
        get {
            return _linkTextAttributes
        }
    }
    
    internal var _highlightTextAttributes: [NSAttributedString.Key : Any]?
    /**
     The attributes to apply to links at highlight state. Default is a gray border.
     When a range of text is detected by the `dataDetectorTypes` and the range was touched by user,
     this value would be used to modify the original attributes in the range.
     */
    @objc public var highlightTextAttributes: [NSAttributedString.Key : Any]? {
        set {
            let dic1 = _highlightTextAttributes as NSDictionary?, dic2 = newValue as NSDictionary?
            if dic1 == dic2 || dic1?.isEqual(dic2) ?? false {
                return
            }
            _setHighlightTextAttributes(newValue)
            if _dataDetector != nil {
                _commitUpdate()
            }
        }
        get {
            return _highlightTextAttributes
        }
    }
    
    internal var _typingAttributes: [NSAttributedString.Key : Any]?
    /**
     The attributes to apply to new text being entered by the user.
     When the text view's selection changes, this value is reset automatically.
     */
    @objc public var typingAttributes: [NSAttributedString.Key : Any]? {
        set {
            _setTypingAttributes(newValue)
            state.typingAttributesOnce = true
            for (key, obj) in newValue ?? [:] {
                self._typingAttributesHolder._bs_set(attribute: key, value: obj)
            }
            _commitUpdate()
        }
        get {
            return _typingAttributes
        }
    }
    
    
    internal var _attributedText = NSAttributedString()
    /**
     The styled text displayed by the text view.
     Set a new value to this property also replaces the value of the `text`, `font`, `textColor`,
     `textAlignment` and other properties in text view.
     
     @discussion It only support the attributes declared in CoreText and TextAttribute.
     See `NSAttributedStringExtension.swift` for more convenience methods to set the attributes.
     */
    @objc public var attributedText: NSAttributedString? {
        get {
            return _attributedText
        }
        set {
            if _attributedText == newValue {
                return
            }
            _setAttributedText(newValue)
            state.typingAttributesOnce = false
            
            let text = _attributedText.mutableCopy() as? NSMutableAttributedString
            if text?.length ?? 0 == 0 {
                _replaceRangeWithUndo(TextRange(range: NSRange(location: 0, length: _innerText.length)), withText: "", kind: .programmatic)
                if !state.insideUndoBlock {
                    _undoCoordinator.reset(baseline: _innerText, selectedRange: _selectedTextRange.asRange)
                    _lastTypeRange = _selectedTextRange.asRange
                }
                return
            }
            let fullOldRange = NSRange(location: 0, length: _innerText.length)
            if let should = _outerDelegate?.textView?(self, shouldChangeTextIn: fullOldRange, replacementText: text?.string ?? "") {
                if !should {
                    return
                }
            }
            if let ed = editorDelegate, !ed.textEditor(self, shouldChangeTextIn: fullOldRange, replacementText: text?.string ?? "") {
                return
            }
            
            state.selectedWithoutEdit = false
            state.deleteConfirm = false
            _endTouchTracking()
            _hideMenu()
            
            _inputDelegate?.selectionWillChange(self)
            _inputDelegate?.textWillChange(self)
            _innerText = text!
            _invalidateIncrementalLayout()
            _recordCoordinatorMutation(editedRange: nil, preserveUnscaledBaseline: false)
            if _markedTextRange == nil {
                _parseText(dirtyRanges: nil)
            }
            if adjustsFontForContentSizeCategory {
                _applyDynamicTypeScalingIfNeeded()
            }
            _selectedTextRange = TextRange(range: NSRange(location: 0, length: _innerText.length))
            _inputDelegate?.textDidChange(self)
            _inputDelegate?.selectionDidChange(self)
            
            _setAttributedText(_innerText)
            if _innerText.length > 0 {
                _typingAttributesHolder._bs_setAllAttributes(_innerText._bs_attributes(at: _innerText.length - 1))
            }
            
            _updateOuterProperties()
            _updateLayout()
            _updateSelectionView()
            
            if isFirstResponder {
                _scrollRangeToVisible(_selectedTextRange)
            }
            
            _notifyTextDidChange()
            
            if !state.insideUndoBlock {
                _undoCoordinator.reset(baseline: _innerText, selectedRange: _selectedTextRange.asRange)
                _lastTypeRange = _selectedTextRange.asRange
            }
        }
    }
    
    internal var _textParser: TextParser?
    /**
     When `text` or `attributedText` is changed, the parser will be called to modify the text.
     It can be used to add code highlighting or emoticon replacement to text view.
     The default value is nil.
     
     See `TextParser` protocol for more information.
     */
    @objc public var textParser: TextParser? {
        set {
            if _textParser === newValue || _textParser?.isEqual(newValue) ?? false {
                return
            }
            _setTextParser(newValue)
            _legacyParserAdapter = newValue.map { BSLegacyParserAdapter($0) }
            if _markedTextRange == nil && _activeIncrementalParser != nil && _innerText.length > 0 {
                _parseText(dirtyRanges: nil)
                _updateOuterProperties()
            }
            _resetUndoAndRedoStack()
            _commitUpdate()
        }
        get {
            return _textParser
        }
    }
    
    /**
     The current text layout in text view (readonly).
     It can be used to query the text layout information.
     */
    @objc public private(set) var textLayout: TextLayout? {
        set {
            
        }
        get {
            _updateIfNeeded()
            return _innerLayout
        }
    }
    
    
    // MARK: - Configuring the Placeholder
    ///*****************************************************************************
    /// @name Configuring the Placeholder
    ///*****************************************************************************
    
    internal var _placeholderText: String?
    /**
     The placeholder text displayed by the text view (when the text view is empty).
     Set a new value to this property also replaces the text in `placeholderAttributedText`.
     Get the value returns the plain text in `placeholderAttributedText`.
     */
    @objc public var placeholderText: String? {
        set {
            if _placeholderAttributedText?.length ?? 0 > 0 {
                
                (_placeholderAttributedText as? NSMutableAttributedString)?.replaceCharacters(in: NSRange(location: 0, length: _placeholderAttributedText!.length), with: newValue ?? "")
                
                (_placeholderAttributedText as? NSMutableAttributedString)?._bs_setAllFont(placeholderFont)
                (_placeholderAttributedText as? NSMutableAttributedString)?._bs_setAllColor(placeholderTextColor)
            } else {
                if (newValue?.utf16.count ?? 0) > 0 {
                    let atr = NSMutableAttributedString(string: newValue!)
                    if _placeholderFont == nil {
                        _placeholderFont = _font ?? BSTextView._defaultFont
                    }
                    if _placeholderTextColor == nil {
                        _placeholderTextColor = BSTextView._defaultPlaceholderColor
                    }
                    atr._bs_setAllFont(_placeholderFont)
                    atr._bs_setAllColor(_placeholderTextColor)
                    _placeholderAttributedText = atr
                }
            }
            _placeholderText = _placeholderAttributedText?._bs_plainText(for: NSRange(location: 0, length: _placeholderAttributedText!.length))
            _commitPlaceholderUpdate()
        }
        get {
            return _placeholderText
        }
    }
    
    internal var _placeholderFont: UIFont?
    /**
     The font of the placeholder text. Default is same as `font` property.
     Set a new value to this property also causes the new font to be applied to the entire `placeholderAttributedText`.
     Get the value returns the font at the head of `placeholderAttributedText`.
     */
    @objc public var placeholderFont: UIFont? {
        set {
            _placeholderFont = newValue
            (_placeholderAttributedText as? NSMutableAttributedString)?._bs_setAllFont(_placeholderFont)
            _commitPlaceholderUpdate()
        }
        get {
            return _placeholderFont
        }
    }
    
    internal var _placeholderTextColor: UIColor?
    /**
     The color of the placeholder text. Default is gray.
     Set a new value to this property also causes the new color to be applied to the entire `placeholderAttributedText`.
     Get the value returns the color at the head of `placeholderAttributedText`.
     */
    @objc public var placeholderTextColor: UIColor? {
        set {
            _placeholderTextColor = newValue
            (_placeholderAttributedText as? NSMutableAttributedString)?._bs_setAllColor(_placeholderTextColor)
            _commitPlaceholderUpdate()
        }
        get {
            return _placeholderTextColor
        }
    }
    
    internal var _placeholderAttributedText: NSAttributedString?
    /**
     The styled placeholder text displayed by the text view (when the text view is empty).
     Set a new value to this property also replaces the value of the `placeholderText`,
     `placeholderFont`, `placeholderTextColor`.
     
     @discussion It only support the attributes declared in CoreText and TextAttribute.
     See `NSAttributedStringExtension.swift` for more convenience methods to set the attributes.
     */
    @objc public var placeholderAttributedText: NSAttributedString? {
        set {
            _placeholderAttributedText = newValue
            _placeholderText = placeholderAttributedText?._bs_plainText(for: NSRange(location: 0, length: _placeholderAttributedText!.length))
            _placeholderFont = _placeholderAttributedText?._bs_font
            _placeholderTextColor = _placeholderAttributedText?._bs_color
            _commitPlaceholderUpdate()
        }
        get {
            return _placeholderAttributedText
        }
    }
    
    
    // MARK: - Configuring the Text Container
    ///*****************************************************************************
    /// @name Configuring the Text Container
    ///*****************************************************************************
    
    internal var _textContainerInset = kDefaultInset
    /**
     The inset of the text container's layout area within the text view's content area.
     */
    @objc public var textContainerInset: UIEdgeInsets {
        get {
            return _textContainerInset
        }
        set {
            if _textContainerInset == newValue {
                return
            }
            _setTextContainerInset(newValue)
            _innerContainer.insets = newValue
            _commitUpdate()
        }
    }
    
    internal var _exclusionPaths: [UIBezierPath]?
    /**
     An array of UIBezierPath objects representing the exclusion paths inside the
     receiver's bounding rectangle. Default value is nil.
     */
    @objc public var exclusionPaths: [UIBezierPath]? {
        get {
            return _exclusionPaths
        }
        set {
            if _exclusionPaths == newValue {
                return
            }
            _setExclusionPaths(newValue)
            _innerContainer.exclusionPaths = newValue
            
            if _innerContainer.isVerticalForm {
                let trans = CGAffineTransform(translationX: _innerContainer.size.width - bounds.size.width, y: 0)
                (_innerContainer.exclusionPaths as NSArray?)?.enumerateObjects({ path, idx, stop in
                    (path as! UIBezierPath).apply(trans)
                })
            }
            _commitUpdate()
        }
    }
    
    internal var _verticalForm = false
    /**
     Whether the receiver's layout orientation is vertical form. Default is NO.
     It may used to edit/display CJK text.
     */
    @objc public var isVerticalForm: Bool {
        get {
            return _verticalForm
        }
        set {
            if _verticalForm == newValue {
                return
            }
            _setVerticalForm(newValue)
            _innerContainer.isVerticalForm = newValue
            _interactionController.fallbackSelectionView.verticalForm = newValue
            
            _updateInnerContainerSize()
            
            if isVerticalForm {
                if _innerContainer.insets == kDefaultInset {
                    _innerContainer.insets = kDefaultVerticalInset
                    _setTextContainerInset(kDefaultVerticalInset)
                }
            } else {
                if _innerContainer.insets == kDefaultVerticalInset {
                    _innerContainer.insets = kDefaultInset
                    _setTextContainerInset(kDefaultInset)
                }
            }
            
            _innerContainer.exclusionPaths = exclusionPaths
            if newValue {
                let trans = CGAffineTransform(translationX: _innerContainer.size.width - bounds.size.width, y: 0)
                for path in _innerContainer.exclusionPaths ?? [] {
                    path.apply(trans)
                }
            }
            
            _keyboardChanged()
            _commitUpdate()
        }
    }
    
    internal var _linePositionModifier: TextLinePositionModifier?
    /**
     The text line position modifier used to modify the lines' position in layout.
     See `TextLinePositionModifier` protocol for more information.
     */
    @objc public var linePositionModifier: TextLinePositionModifier? {
        set {
            if _linePositionModifier === newValue || _linePositionModifier?.isEqual(newValue) ?? false {
                return
            }
            let copied = newValue?.copy() as? TextLinePositionModifier
            _setLinePositionModifier(copied)
            _innerContainer.linePositionModifier = copied
            _commitUpdate()
        }
        get {
            return _linePositionModifier
        }
    }
    
    /**
     The debug option to display CoreText layout result.
     The default value is [TextDebugOption sharedDebugOption].
     */
    @objc public var debugOption: TextDebugOption? { // = TextDebugOption.shared {
        set {
            _containerView.debugOption = newValue
        }
        get {
            return _containerView.debugOption
        }
    }
    
    
    // MARK: - Working with the Selection and Menu
    ///*****************************************************************************
    /// @name Working with the Selection and Menu
    ///*****************************************************************************
    
    /**
     Scrolls the receiver until the text in the specified range is visible.
     */
    @objc public func scrollRangeToVisible(_ range: NSRange) {
        var textRange = TextRange(range: range)
        textRange = _correctedTextRange(textRange)!
        _scrollRangeToVisible(textRange)
    }
    
    internal var _selectedRange = NSRange(location: 0, length: 0)
    /**
     The current selection range of the receiver.
     */
    @objc public var selectedRange: NSRange {
        get {
            return _selectedRange
        }
        set {
            if NSEqualRanges(_selectedRange, newValue) {
                return
            }
            if (_markedTextRange != nil) {
                return
            }
            state.typingAttributesOnce = false
            
            var range = TextRange(range: newValue)
            range = _correctedTextRange(range)!
            _endTouchTracking()
            _selectedTextRange = range
            _updateSelectionView()
            
            _setSelectedRange(range.asRange)
            
            if !state.insideUndoBlock {
                _saveToUndoStack()
            }
        }
    }
    
    /**
     A Boolean value indicating whether inserting text replaces the previous contents.
     The default value is NO.
     */
    @objc public var clearsOnInsertion = false {
        didSet {
            if clearsOnInsertion == oldValue {
                return
            }
            if clearsOnInsertion {
                if isFirstResponder {
                    selectedRange = NSRange(location: 0, length: _attributedText.length)
                } else {
                    state.clearsOnInsertionOnce = true
                }
            }
        }
    }
    
    /**
     A Boolean value indicating whether the receiver is isSelectable. Default is YES.
     When the value of this property is NO, user cannot select content or edit text.
     */
    @objc public var isSelectable = true {
        didSet {
            if isSelectable == oldValue {
                return
            }
            if !isSelectable {
                if isFirstResponder {
                    resignFirstResponder()
                } else {
                    state.selectedWithoutEdit = false
                    _endTouchTracking()
                    _hideMenu()
                    _updateSelectionView()
                }
            }
            _interactionController.syncConfiguration(
                isEditable: isEditable,
                isSelectable: isSelectable,
                keyboardAvoidanceMode: keyboardAvoidanceMode
            )
            _updateAccessibilityModeIfNeeded()
        }
    }
    
    /**
     A Boolean value indicating whether the receiver is isHighlightable. Default is YES.
     When the value of this property is NO, user cannot interact with the highlight range of text.
     */
    @objc public var isHighlightable = true {
        didSet {
            if isHighlightable == oldValue {
                return
            }
            _commitUpdate()
        }
    }
    
    /**
     A Boolean value indicating whether the receiver is isEditable. Default is YES.
     When the value of this property is NO, user cannot edit text.
     */
    @objc public var isEditable = true {
        didSet {
            if isEditable == oldValue {
                return
            }
            if !isEditable {
                resignFirstResponder()
            }
            _interactionController.syncConfiguration(
                isEditable: isEditable,
                isSelectable: isSelectable,
                keyboardAvoidanceMode: keyboardAvoidanceMode
            )
            _updateAccessibilityModeIfNeeded()
        }
    }
    
    
    /**
     A Boolean value indicating whether the receiver can paste image from pasteboard. Default is NO.
     When the value of this property is YES, user can paste image from pasteboard via "paste" menu.
     */
    @objc public var allowsPasteImage = false
    
    /**
     A Boolean value indicating whether the receiver can paste attributed text from pasteboard. Default is NO.
     When the value of this property is YES, user can paste attributed text from pasteboard via "paste" menu.
     */
    @objc public var allowsPasteAttributedString = false
    
    /**
     A Boolean value indicating whether the receiver can copy attributed text to pasteboard. Default is YES.
     When the value of this property is YES, user can copy attributed text (with attachment image)
     from text view to pasteboard via "copy" menu.
     */
    @objc public var allowsCopyAttributedString = true
    
    // MARK: - Manage the undo and redo
    ///*****************************************************************************
    /// @name Manage the undo and redo
    ///*****************************************************************************
    
    /**
     A Boolean value indicating whether the receiver can undo and redo typing with
     shake gesture. The default value is YES.
     */
    @objc public var allowsUndoAndRedo = true
    
    /**
     The maximum undo/redo level. The default value is 20.
     */
    @objc public var maximumUndoLevel: Int = kDefaultUndoLevelMax {
        didSet {
            _undoCoordinator.maximumUndoLevel = max(1, maximumUndoLevel)
        }
    }
    
    
    // MARK: - Replacing the System Input Views
    ///*****************************************************************************
    /// @name Replacing the System Input Views
    ///*****************************************************************************
    
    internal var _inputView: UIView?
    /**
     The custom input view to display when the text view becomes the first responder.
     It can be used to replace system keyboard.
     
     @discussion If set the value while first responder, it will not take effect until
     'reloadInputViews' is called.
     */
    open override var inputView: UIView? {      // kind of UIView
        set {
            _inputView = newValue
        }
        get {
            return _inputView
        }
    }
    
    internal var _inputAccessoryView: UIView?
    /**
     The custom accessory view to display when the text view becomes the first responder.
     It can be used to add a toolbar at the top of keyboard.
     
     @discussion If set the value while first responder, it will not take effect until
     'reloadInputViews' is called.
     */
    open override var inputAccessoryView: UIView? {      // kind of UIView
        set {
            _inputAccessoryView = newValue
        }
        get {
            return _inputAccessoryView
        }
    }
    /**
     If you use an custom accessory view without "inputAccessoryView" property,
     you may set the accessory view's height. It may used by auto scroll calculation.
     */
    @objc public var extraAccessoryViewHeight: CGFloat = 0
    
    
    internal lazy var _selectedTextRange = TextRange.default() /// nonnull
    package var _markedTextRange: TextRange?
    
    internal weak var _outerDelegate: TextViewDelegate?
    internal weak var _scrollDelegate: UIScrollViewDelegate?
    
    internal var _placeHolderView = UIImageView()
    
    internal lazy var _innerText = NSMutableAttributedString() ///< nonnull, inner attributed text
    internal var _delectedText: NSMutableAttributedString? ///< detected text for display
    internal lazy var _innerContainer = TextContainer() ///< nonnull, inner text container
    internal var _innerLayout: TextLayout? ///< inner text layout, the text in this layout is longer than `_innerText` by appending '\n'
    
    /// Single source of truth for document versioning, dirty paragraph calculation, and Dynamic Type baselines.
    public let contentCoordinator = BSTextContentCoordinator(
        defaultFont: BSTextView._defaultFont,
        defaultTextColor: .black
    )

    /// Coalescing delta-based undo/redo coordinator bridged to `UIResponder.undoManager`.
    internal let _undoCoordinator = BSIncrementalUndoCoordinator(maximumUndoLevel: kDefaultUndoLevelMax)

    /// Coordinates modern UIKit interactions (`UITextInteraction`, `UIEditMenuInteraction`, `UIScribbleInteraction`,
    /// iOS 17+ `UITextSelectionDisplayInteraction`, and `UIView.keyboardLayoutGuide`).
    internal let _interactionController = BSTextInteractionController()

    /// Optional paragraph-scoped incremental parser (takes precedence over legacy `textParser`).
    public var incrementalParser: (any BSTextIncrementalParser)?

    internal var _legacyParserAdapter: BSLegacyParserAdapter?

    /// Swift-native delegate receiving lifecycle and value-type highlight action callbacks.
    public weak var editorDelegate: (any BSTextEditorDelegate)?

    private var _isSyncingEditorConfiguration = false

    /// Consolidated value-type editor configuration.
    public var editorConfiguration: BSTextEditorConfiguration = .init() {
        didSet {
            guard !_isSyncingEditorConfiguration else { return }
            _isSyncingEditorConfiguration = true
            defer { _isSyncingEditorConfiguration = false }

            let maxChanged = oldValue.maximumDynamicTypePointSize != editorConfiguration.maximumDynamicTypePointSize
            contentCoordinator.maximumDynamicTypePointSize = editorConfiguration.maximumDynamicTypePointSize
            _undoCoordinator.coalesceInterval = max(0, editorConfiguration.undoCoalesceInterval)

            if adjustsFontForContentSizeCategory != editorConfiguration.adjustsFontForContentSizeCategory {
                adjustsFontForContentSizeCategory = editorConfiguration.adjustsFontForContentSizeCategory
            } else if maxChanged && adjustsFontForContentSizeCategory {
                _applyDynamicTypeScalingIfNeeded()
                _commitUpdate()
            }

            _interactionController.syncConfiguration(
                isEditable: isEditable,
                isSelectable: isSelectable,
                keyboardAvoidanceMode: editorConfiguration.keyboardAvoidanceMode
            )
            _updateAccessibilityModeIfNeeded()
        }
    }

    public var keyboardAvoidanceMode: BSKeyboardAvoidanceMode {
        get { editorConfiguration.keyboardAvoidanceMode }
        set {
            var updated = editorConfiguration
            updated.keyboardAvoidanceMode = newValue
            editorConfiguration = updated
        }
    }

    public var undoCoalesceInterval: TimeInterval {
        get { editorConfiguration.undoCoalesceInterval }
        set {
            var updated = editorConfiguration
            updated.undoCoalesceInterval = newValue
            editorConfiguration = updated
        }
    }

    public var accessibilityConfiguration: BSTextAccessibilityConfiguration {
        get { editorConfiguration.accessibility }
        set {
            var updated = editorConfiguration
            updated.accessibility = newValue
            editorConfiguration = updated
        }
    }

    public var accessibilityMode: BSAccessibilityMode {
        get { editorConfiguration.accessibility.mode }
        set {
            var updated = editorConfiguration
            updated.accessibility.mode = newValue
            editorConfiguration = updated
        }
    }

    public var enableLinkCustomRotor: Bool {
        get { editorConfiguration.accessibility.enableLinkCustomRotor }
        set {
            var updated = editorConfiguration
            updated.accessibility.enableLinkCustomRotor = newValue
            editorConfiguration = updated
        }
    }

    public var maximumDynamicTypePointSize: CGFloat? {
        get { editorConfiguration.maximumDynamicTypePointSize }
        set {
            var updated = editorConfiguration
            updated.maximumDynamicTypePointSize = newValue
            editorConfiguration = updated
        }
    }

    open override var undoManager: UndoManager? {
        return _undoCoordinator.systemUndoManager
    }

    open override var keyCommands: [UIKeyCommand]? {
        var commands: [UIKeyCommand] = []
        if allowsUndoAndRedo && isEditable {
            commands.append(UIKeyCommand(title: "Undo", action: #selector(_keyCommandUndo), input: "z", modifierFlags: [.command]))
            commands.append(UIKeyCommand(title: "Redo", action: #selector(_keyCommandRedo), input: "z", modifierFlags: [.command, .shift]))
        }
        if isEditable {
            commands.append(UIKeyCommand(title: "Bold", action: #selector(_keyCommandToggleBold), input: "b", modifierFlags: [.command]))
            commands.append(UIKeyCommand(title: "Italic", action: #selector(_keyCommandToggleItalic), input: "i", modifierFlags: [.command]))
            commands.append(UIKeyCommand(title: "Underline", action: #selector(_keyCommandToggleUnderline), input: "u", modifierFlags: [.command]))
        }
        return commands
    }

    @objc internal func _keyCommandUndo() {
        _undo()
    }

    @objc internal func _keyCommandRedo() {
        _redo()
    }

    @objc internal func _keyCommandToggleBold() {
        bs.toggleFontTrait(.traitBold)
    }

    @objc internal func _keyCommandToggleItalic() {
        bs.toggleFontTrait(.traitItalic)
    }

    @objc internal func _keyCommandToggleUnderline() {
        bs.toggleUnderline()
    }

    private let _longPressTaskLock = OSAllocatedUnfairLock<Task<Void, Never>?>(initialState: nil)
    internal var _longPressTask: Task<Void, Never>? {
        get { _longPressTaskLock.withLock { $0 } }
        set { _longPressTaskLock.withLock { $0 = newValue } }
    }

    internal var _cachedAccessibilityElements: [BSTextVirtualAccessibilityElement]?
    internal var _cachedDocumentAttachments: [BSAttachmentID: BSAttachmentSpec] = [:]
    internal var _mountedProviderViews: [BSAttachmentID: UIView] = [:]

    /// Value-type document representation backed by `attributedText`.
    /// Setting a document replaces `attributedText` with `toNSAttributedString(traitCollection:)`
    /// and caches attachment specs so provider-backed custom views stay decoupled from the document.
    public var document: BSTextDocument? {
        get {
            var doc = BSTextDocument(nsAttributedString: _innerText)
            if !_cachedDocumentAttachments.isEmpty {
                var merged = doc.attachments
                for (id, spec) in _cachedDocumentAttachments where merged[id] == nil {
                    merged[id] = spec
                }
                doc.attachments = merged
            }
            return doc
        }
        set {
            if let doc = newValue {
                _cachedDocumentAttachments = doc.attachments
                attributedText = doc.toNSAttributedString(traitCollection: traitCollection)
            } else {
                _cachedDocumentAttachments.removeAll()
                attributedText = nil
            }
            _syncAttachmentProviderViews()
        }
    }

    /// Main-actor provider that creates, updates, and recycles `UIView` instances for `.bsAttachmentSpec` entries.
    public weak var attachmentViewProvider: (any BSAttachmentViewProvider)? {
        didSet {
            if oldValue !== attachmentViewProvider {
                if let oldProvider = oldValue {
                    for (id, view) in _mountedProviderViews {
                        oldProvider.recycleView(view, for: id)
                        if view.superview === _containerView {
                            view.removeFromSuperview()
                        }
                    }
                    _mountedProviderViews.removeAll()
                }
                _syncAttachmentProviderViews()
            }
        }
    }

    /// Unified value-type highlight action callback triggered on tap or long-press of `.bsHighlightSpec` ranges.
    public var onAction: ((BSHighlightAction, BSHighlightContext) -> Void)?

    internal func _dispatchHighlightAction(trigger: BSHighlightContext.Trigger, at range: NSRange, rect: CGRect) -> Bool {
        let sourceText = _delectedText ?? _innerText
        guard range.location != NSNotFound,
              range.location >= 0,
              range.length >= 0,
              range.location + range.length <= sourceText.length else {
            return false
        }
        guard let spec = sourceText.attribute(.bsHighlightSpec, at: range.location, effectiveRange: nil) as? BSHighlightSpec else {
            return false
        }
        let substring = (sourceText.string as NSString).substring(with: range)
        let context = BSHighlightContext(
            documentRange: BSTextUTF16Range(range),
            rect: rect,
            substring: substring,
            trigger: trigger,
            userInfo: nil
        )
        onAction?(spec.action, context)
        return onAction != nil
    }

    internal func _syncAttachmentProviderViews() {
        guard let provider = attachmentViewProvider, let layout = _innerLayout else {
            for (id, view) in _mountedProviderViews {
                attachmentViewProvider?.recycleView(view, for: id)
                if view.superview === _containerView {
                    view.removeFromSuperview()
                }
            }
            _mountedProviderViews.removeAll()
            return
        }

        let sourceText = _delectedText ?? _innerText
        let fullRange = NSRange(location: 0, length: sourceText.length)
        var seenIDs = Set<BSAttachmentID>()

        sourceText.enumerateAttribute(.bsAttachmentSpec, in: fullRange, options: []) { value, range, _ in
            guard let spec = value as? BSAttachmentSpec else { return }
            seenIDs.insert(spec.id)
            let rawRect = layout.rect(for: TextRange(range: range))
            let viewRect = rawRect.isNull ? .zero : _convertRect(fromLayout: rawRect)
            let view: UIView
            if let existing = _mountedProviderViews[spec.id] {
                provider.updateView(existing, for: spec)
                view = existing
            } else {
                view = provider.makeView(for: spec)
                _mountedProviderViews[spec.id] = view
            }
            if view.superview !== _containerView {
                _containerView.addSubview(view)
            }
            view.frame = viewRect
        }

        let staleIDs = _mountedProviderViews.keys.filter { !seenIDs.contains($0) }
        for id in staleIDs {
            if let view = _mountedProviderViews.removeValue(forKey: id) {
                provider.recycleView(view, for: id)
                if view.superview === _containerView {
                    view.removeFromSuperview()
                }
            }
        }
    }

    internal lazy var _containerView = TextContainerView() ///< nonnull
    
    internal lazy var _typingAttributesHolder = NSMutableAttributedString(string: " ") ///< nonnull, typing attributes
    internal var _dataDetector: NSDataDetector?
    
    internal lazy var _highlightRange = NSRange(location: 0, length: 0) ///< current highlight range
    internal var _highlight: TextHighlight? ///< highlight attribute in `_highlightRange`
    internal var _highlightLayout: TextLayout? ///< when _state.showingHighlight=YES, this layout should be displayed
    internal var _trackingRange: TextRange? ///< the range in _innerLayout, may out of _innerText.
    
    internal var _insetModifiedByKeyboard = false ///< text is covered by keyboard, and the contentInset is modified
    internal var _originalContentInset = UIEdgeInsets.zero ///< the original contentInset before modified
    internal var _originalScrollIndicatorInsets = UIEdgeInsets.zero ///< the original scrollIndicatorInsets before modified
    
    internal var _touchBeganPoint = CGPoint.zero
    internal var _trackingPoint = CGPoint.zero
    internal var _touchBeganTime: TimeInterval = 0
    internal var _trackingTime: TimeInterval = 0
    public var markedTextStyle: [NSAttributedString.Key : Any]?
    internal weak var _inputDelegate: UITextInputDelegate?
    /// The immutable paragraph-based layout snapshot for the current layout, if available.
    public var layoutSnapshot: BSLayoutSnapshot? {
        return _innerLayout?.snapshot
    }

    /// Requests extended-range (HDR/10-bit) rendering when supported by the backing pipeline.
    public var prefersExtendedRange: Bool = false {
        didSet {
            guard prefersExtendedRange != oldValue else { return }
            (_containerView.layer as? TextAsyncLayer)?.prefersExtendedRange = prefersExtendedRange
            _invalidateIncrementalLayout()
            _containerView.setNeedsDisplay()
            _commitUpdate()
        }
    }

    package internal(set) var lastIncrementalDirtyParagraphCount: Int = 0
    package internal(set) var lastIncrementalReusedParagraphCount: Int = 0

    internal var _lastIncrementalSnapshot: BSLayoutSnapshot?
    internal var _pendingEditDelta: BSLayoutEditDelta?
    internal var _lastLayoutContainerSpec: BSContainerSpec?
    internal var _lastLayoutTextLength: Int = 0

    internal func _recordEditDelta(editedRangeBefore: NSRange, replacementLength: Int) {
        let delta = BSLayoutEditDelta(
            editedRangeBefore: editedRangeBefore,
            replacementLength: replacementLength
        )
        if let existing = _pendingEditDelta {
            _pendingEditDelta = existing.merged(with: delta)
        } else {
            _pendingEditDelta = delta
        }
    }

    internal func _invalidateIncrementalLayout() {
        _lastIncrementalSnapshot = nil
        _pendingEditDelta = nil
        _lastLayoutContainerSpec = nil
        _lastLayoutTextLength = 0
    }

    internal func _updateVisibleViewportForTiling() {
        let viewport = CGRect(origin: contentOffset, size: bounds.size)
        _containerView.updateVisibleViewport(viewport)
    }

    internal var _lastTypeRange: NSRange?
    
    internal lazy var state = State()
    
    internal struct State {
        ///< TextGrabberDirection, current tracking grabber
        var trackingGrabber = TextGrabberDirection.none
        ///< track the caret
        var trackingCaret = false
        ///< track pre-select
        var trackingPreSelect = false
        ///< is in touch phase
        var trackingTouch = false
        ///< don't forward event to next responder
        var swallowTouch = false
        ///< TextMoveDirection, move direction after touch began
        var touchMoved = TextMoveDirection.none
        ///< show selected range but not first responder
        var selectedWithoutEdit = false
        ///< delete a binding text range
        var deleteConfirm = false
        ///< ignore become first responder temporary
        var ignoreFirstResponder = false
        ///< ignore begin tracking touch temporary
        var ignoreTouchBegan = false
        
        var showingMenu = false
        var showingHighlight = false
        
        ///< apply the typing attributes once
        var typingAttributesOnce = false
        ///< select all once when become first responder
        var clearsOnInsertionOnce = false
        ///< the layout or selection view is 'dirty' and need update
        var needUpdate = false
        ///< the placeholder need update it's contents
        var placeholderNeedUpdate = false
        
        var insideUndoBlock = false
    }
    
    
    // UITextInputTraits
    public var autocapitalizationType = UITextAutocapitalizationType.sentences
    public var autocorrectionType = UITextAutocorrectionType.default
    public var spellCheckingType = UITextSpellCheckingType.default
    public var keyboardType = UIKeyboardType.default
    public var keyboardAppearance = UIKeyboardAppearance.default
    public var returnKeyType = UIReturnKeyType.default
    public var enablesReturnKeyAutomatically = false
    public var isSecureTextEntry = false
    
    

    /// Returns the default tint color for text view (used for caret and select range background).
    internal static let _defaultTintColor = UIColor(red: 69 / 255.0, green: 111 / 255.0, blue: 238 / 255.0, alpha: 1)
    
    /// Returns the default placeholder color for text view (same as UITextField).
    internal static let _defaultPlaceholderColor = UIColor(red: 0, green: 0, blue: 25 / 255.0, alpha: 44 / 255.0)
    
    // MARK: - Private Setter
    
    internal func _setText(_ text: String?) {
        if _text == text {
            return
        }
        willChangeValue(forKey: "text")
        _text = text ?? ""
        didChangeValue(forKey: "text")
        accessibilityLabel = _text
    }
    
    internal func _setFont(_ font: UIFont?) {
        if _font == font {
            return
        }
        willChangeValue(forKey: "font")
        _font = font ?? BSTextView._defaultFont
        didChangeValue(forKey: "font")
    }
    
    internal func _setTextColor(_ textColor: UIColor?) {
        if _textColor === textColor {
            return
        }
        if _textColor != nil && textColor != nil {
            if CFGetTypeID(_textColor!.cgColor) == CFGetTypeID(textColor!.cgColor) && CFGetTypeID(_textColor!.cgColor) == CGColor.typeID {
                if _textColor == textColor {
                    return
                }
            }
        }
        willChangeValue(forKey: "textColor")
        _textColor = textColor
        didChangeValue(forKey: "textColor")
    }
    
    internal func _setTextAlignment(_ textAlignment: NSTextAlignment) {
        if _textAlignment == textAlignment {
            return
        }
        willChangeValue(forKey: "textAlignment")
        _textAlignment = textAlignment
        didChangeValue(forKey: "textAlignment")
    }
    
    internal func _setDataDetectorTypes(_ dataDetectorTypes: UIDataDetectorTypes) {
        if _dataDetectorTypes == dataDetectorTypes {
            return
        }
        willChangeValue(forKey: "dataDetectorTypes")
        _dataDetectorTypes = dataDetectorTypes
        didChangeValue(forKey: "dataDetectorTypes")
    }
    
    internal func _setLinkTextAttributes(_ linkTextAttributes: [NSAttributedString.Key : Any]?) {
        let dic1 = _linkTextAttributes as NSDictionary?, dic2 = linkTextAttributes as NSDictionary?
        if dic1 == dic2 || dic1?.isEqual(dic2) ?? false {
            return
        }
        willChangeValue(forKey: "linkTextAttributes")
        _linkTextAttributes = linkTextAttributes
        didChangeValue(forKey: "linkTextAttributes")
    }
    
    internal func _setHighlightTextAttributes(_ highlightTextAttributes: [NSAttributedString.Key : Any]?) {
        let dic1 = _highlightTextAttributes as NSDictionary?, dic2 = highlightTextAttributes as NSDictionary?
        if dic1 == dic2 || dic1?.isEqual(dic2) ?? false {
            return
        }
        willChangeValue(forKey: "highlightTextAttributes")
        _highlightTextAttributes = highlightTextAttributes
        didChangeValue(forKey: "highlightTextAttributes")
    }
    
    internal func _setTextParser(_ textParser: TextParser?) {
        if _textParser === textParser || _textParser?.isEqual(textParser) ?? false {
            return
        }
        willChangeValue(forKey: "textParser")
        _textParser = textParser
        didChangeValue(forKey: "textParser")
    }
    
    /// When true, `BSTextView` scales fonts dynamically when the user's preferred content size category changes.
    /// Defaults to `false` to preserve existing layouts.
    @objc open var adjustsFontForContentSizeCategory: Bool = false {
        didSet {
            contentCoordinator.adjustsFontForContentSizeCategory = adjustsFontForContentSizeCategory
            if !_isSyncingEditorConfiguration && editorConfiguration.adjustsFontForContentSizeCategory != adjustsFontForContentSizeCategory {
                _isSyncingEditorConfiguration = true
                editorConfiguration.adjustsFontForContentSizeCategory = adjustsFontForContentSizeCategory
                _isSyncingEditorConfiguration = false
            }
            guard adjustsFontForContentSizeCategory != oldValue else { return }
            if adjustsFontForContentSizeCategory {
                _applyDynamicTypeScalingIfNeeded()
            } else if let original = contentCoordinator.unscaledBaselineText {
                _innerText = (original.mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString(attributedString: original)
                _invalidateIncrementalLayout()
                _updateOuterProperties()
            }
            _commitUpdate()
        }
    }
    
    internal func _applyDynamicTypeScalingIfNeeded() {
        guard adjustsFontForContentSizeCategory else { return }
        guard _markedTextRange == nil else { return }
        if contentCoordinator.unscaledBaselineText == nil, _innerText.length > 0 {
            contentCoordinator.recordMutation(attributedText: _innerText, editedRange: nil, preserveUnscaledBaseline: false)
        }
        guard let source = contentCoordinator.unscaledBaselineText, source.length > 0 else { return }
        let scaled = BSDynamicTypeScaler.scaledAttributedString(
            source,
            traitCollection: traitCollection,
            defaultFont: _font ?? BSTextView._defaultFont,
            maximumPointSize: maximumDynamicTypePointSize
        )
        _innerText = (scaled.mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString(attributedString: scaled)
        _invalidateIncrementalLayout()
        _updateOuterProperties()
    }
    
    internal func _setAttributedText(_ attributedText: NSAttributedString?) {
        if let incoming = attributedText {
            if _attributedText.isEqual(to: incoming) {
                return
            }
        } else if _attributedText.length == 0 {
            return
        }
        willChangeValue(forKey: "attributedText")
        _attributedText = (attributedText?.copy() as? NSAttributedString) ?? NSAttributedString()
        didChangeValue(forKey: "attributedText")
    }
    
    internal func _setTextContainerInset(_ textContainerInset: UIEdgeInsets) {
        if _textContainerInset == textContainerInset {
            return
        }
        willChangeValue(forKey: "textContainerInset")
        _textContainerInset = textContainerInset
        didChangeValue(forKey: "textContainerInset")
    }
    
    internal func _setExclusionPaths(_ exclusionPaths: [UIBezierPath]?) {
        if _exclusionPaths == exclusionPaths {
            return
        }
        willChangeValue(forKey: "exclusionPaths")
        _exclusionPaths = exclusionPaths
        didChangeValue(forKey: "exclusionPaths")
    }
    
    internal func _setVerticalForm(_ verticalForm: Bool) {
        if _verticalForm == verticalForm {
            return
        }
        willChangeValue(forKey: "isVerticalForm")
        _verticalForm = verticalForm
        didChangeValue(forKey: "isVerticalForm")
    }
    
    internal func _setLinePositionModifier(_ linePositionModifier: TextLinePositionModifier?) {
        if _linePositionModifier === linePositionModifier {
            return
        }
        willChangeValue(forKey: "linePositionModifier")
        _linePositionModifier = linePositionModifier
        didChangeValue(forKey: "linePositionModifier")
    }
    
    internal func _setSelectedRange(_ selectedRange: NSRange) {
        if NSEqualRanges(_selectedRange, selectedRange) {
            return
        }
        willChangeValue(forKey: "selectedRange")
        _selectedRange = selectedRange
        didChangeValue(forKey: "selectedRange")
        
        _notifySelectionDidChange()
    }
    
    internal func _setTypingAttributes(_ typingAttributes: [NSAttributedString.Key : Any]?) {
        let dic1 = _typingAttributes as NSDictionary?, dic2 = typingAttributes as NSDictionary?
        if dic1 == dic2 || dic1?.isEqual(dic2) ?? false {
            return
        }
        willChangeValue(forKey: "typingAttributes")
        _typingAttributes = typingAttributes
        didChangeValue(forKey: "typingAttributes")
    }
    
    // MARK: - Private Init
    internal func _initTextView() {
        BSTextRenderArchiveBootstrap.ensureRegistered()
        BSTextCoreArchiverRegistry.registerAllowedClass(BSTextView.self)
        delaysContentTouches = false
        canCancelContentTouches = true
        clipsToBounds = true
        if #available(iOS 11.0, *) {
            contentInsetAdjustmentBehavior = .never
        }
        super.delegate = self
        
        _innerContainer.insets = kDefaultInset
        
        let name = NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String)
        let c = BSTextView._defaultTintColor.cgColor
        _linkTextAttributes = [NSAttributedString.Key.foregroundColor: BSTextView._defaultTintColor, name: c]
        
        
        let highlight = TextHighlight()
        let border = TextBorder()
        border.insets = UIEdgeInsets(top: -2, left: -2, bottom: -2, right: -2)
        border.fillColor = UIColor(white: 0.1, alpha: 0.2)
        border.cornerRadius = 3
        highlight.border = border
        _highlightTextAttributes = highlight.attributes
        
        _placeHolderView.isUserInteractionEnabled = false
        _placeHolderView.isHidden = true
        
        _containerView = TextContainerView()
        _containerView.hostView = self
        
        addSubview(_placeHolderView)
        addSubview(_containerView)
        
        _undoCoordinator.onSystemUndo = { [weak self] in
            self?._undo()
        }
        _undoCoordinator.onSystemRedo = { [weak self] in
            self?._redo()
        }
        _undoCoordinator.reset(baseline: _innerText, selectedRange: _selectedTextRange.asRange)
        _interactionController.install(on: self)
        
        self.debugOption = TextDebugOption.shared
        TextDebugOption.add(self)
        
        _updateInnerContainerSize()
        _containerView.layer.contentsScale = TextUtilities.resolvedDisplayScale(for: self)
        _update()
        
        NotificationCenter.default.addObserver(self, selector: #selector(self._pasteboardChanged), name: UIPasteboard.changedNotification, object: nil)
        
        if #available(iOS 17.0, *) {
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (textView: BSTextView, _) in
                textView._containerView.setNeedsDisplay()
                textView._placeHolderView.setNeedsDisplay()
            }
            registerForTraitChanges([UITraitDisplayScale.self]) { (textView: BSTextView, _) in
                textView._containerView.layer.contentsScale = TextUtilities.resolvedDisplayScale(for: textView)
                textView._containerView.setNeedsDisplay()
            }
            registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (textView: BSTextView, _) in
                guard textView.adjustsFontForContentSizeCategory else { return }
                textView._applyDynamicTypeScalingIfNeeded()
                textView._commitUpdate()
            }
        }
        
        _updateAccessibilityModeIfNeeded()
    }
    
    // MARK: - Public
    
    public override init(frame: CGRect) {
        super.init(frame: frame)
        
        tokenizer = UITextInputStringTokenizer(textInput: self)
        _initTextView()
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self, name: UIPasteboard.changedNotification, object: nil)
        TextDebugOption.remove(self)
        _longPressTaskLock.withLock { task in
            task?.cancel()
            task = nil
        }
    }
    
    // MARK: - Override For Protect
    
    open override var isMultipleTouchEnabled: Bool {
        get {
            return super.isMultipleTouchEnabled
        }
        set {
            super.isMultipleTouchEnabled = false // must not enabled
        }
    }
    
    open override var contentInset: UIEdgeInsets {
        get {
            return super.contentInset
        }
        set {
            let oldInsets = self.contentInset
            if _insetModifiedByKeyboard {
                _originalContentInset = newValue
            } else {
                super.contentInset = newValue
                if oldInsets != newValue { // changed
                    _updateInnerContainerSize()
                    _commitUpdate()
                    _commitPlaceholderUpdate()
                }
            }
        }
    }
    
    open override func layoutSubviews() {
        super.layoutSubviews()
        _updateVisibleViewportForTiling()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            _containerView.layer.contentsScale = TextUtilities.resolvedDisplayScale(for: self)
        }
        _interactionController.didMoveToWindow()
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard #unavailable(iOS 17.0) else { return }
        guard let previous = previousTraitCollection else { return }
        if traitCollection.displayScale != previous.displayScale {
            _containerView.layer.contentsScale = TextUtilities.resolvedDisplayScale(for: self)
            _containerView.setNeedsDisplay()
        }
        if traitCollection.hasDifferentColorAppearance(comparedTo: previous) {
            _containerView.setNeedsDisplay()
            _placeHolderView.setNeedsDisplay()
        }
        if adjustsFontForContentSizeCategory && traitCollection.preferredContentSizeCategory != previous.preferredContentSizeCategory {
            _applyDynamicTypeScalingIfNeeded()
            _commitUpdate()
        }
    }
    
    internal func _hasInteractiveHighlights() -> Bool {
        let sourceText = _delectedText ?? _innerText
        guard sourceText.length > 0 else { return false }
        var found = false
        let fullRange = NSRange(location: 0, length: sourceText.length)
        sourceText.enumerateAttributes(in: fullRange, options: []) { attrs, _, stop in
            if attrs[.bsHighlightSpec] != nil || attrs[.bsHighlight] != nil {
                found = true
                stop.pointee = true
            }
        }
        return found
    }

    internal func _hasAccessibleAttachments() -> Bool {
        let sourceText = _delectedText ?? _innerText
        guard sourceText.length > 0 else { return false }
        var found = false
        let fullRange = NSRange(location: 0, length: sourceText.length)
        sourceText.enumerateAttributes(in: fullRange, options: []) { attrs, _, stop in
            if attrs[.bsAttachmentSpec] != nil || attrs[.bsAttachment] != nil {
                found = true
                stop.pointee = true
            }
        }
        return found
    }

    internal func _usesSegmentedAccessibilityTree() -> Bool {
        return BSAccessibilityContainer.shouldUseSegmentedTree(
            mode: accessibilityMode,
            isEditableInput: isEditable,
            hasInteractiveHighlights: _hasInteractiveHighlights(),
            hasAccessibleAttachments: _hasAccessibleAttachments()
        )
    }

    internal func _updateAccessibilityModeIfNeeded() {
        _cachedAccessibilityElements = nil
        isAccessibilityElement = !_usesSegmentedAccessibilityTree()
    }

    internal func _resolveAccessibilityElements() -> [BSTextVirtualAccessibilityElement] {
        if let cached = _cachedAccessibilityElements {
            return cached
        }
        let sourceText = _delectedText ?? _innerText
        let elements = BSAccessibilityContainer.buildElements(
            container: self,
            sourceText: sourceText,
            snapshot: _innerLayout?.snapshot,
            layoutDirection: effectiveUserInterfaceLayoutDirection,
            convertRectFromLayout: { [weak self] rect in
                guard let self = self else { return rect }
                return self._convertRect(fromLayout: rect)
            },
            activateHighlight: { [weak self] range, rect in
                guard let self = self else { return false }
                let handledBySpec = self._dispatchHighlightAction(trigger: .tap, at: range, rect: rect)
                let currentText = self._delectedText ?? self._innerText
                if range.location != NSNotFound,
                   range.location >= 0,
                   range.location < currentText.length,
                   let highlight = currentText.attribute(.bsHighlight, at: range.location, effectiveRange: nil) as? TextHighlight {
                    if let tapAction = highlight.tapAction {
                        tapAction(self, self._innerText, range, rect)
                        return true
                    } else if !handledBySpec {
                        self._outerDelegate?.textView?(self, didTap: highlight, in: range, rect: rect)
                        return true
                    }
                }
                return handledBySpec
            }
        )
        _cachedAccessibilityElements = elements
        return elements
    }

    open override var accessibilityElements: [Any]? {
        get {
            guard _usesSegmentedAccessibilityTree() else {
                return super.accessibilityElements
            }
            return _resolveAccessibilityElements()
        }
        set {
            super.accessibilityElements = newValue
        }
    }

    open override var accessibilityCustomRotors: [UIAccessibilityCustomRotor]? {
        get {
            guard _usesSegmentedAccessibilityTree() else {
                return super.accessibilityCustomRotors
            }
            let elements = _resolveAccessibilityElements()
            let built = BSAccessibilityContainer.buildCustomRotors(
                elements: elements,
                enableLinkRotor: editorConfiguration.accessibility.enableLinkCustomRotor,
                attachmentRotorTitle: editorConfiguration.accessibility.attachmentRotorTitle
            ) { [weak self] target in
                guard let self = self else { return }
                let converted = self._convertRect(fromLayout: target.layoutRect)
                let targetRect = self.convert(converted, from: self._containerView)
                if !targetRect.isNull && !targetRect.isEmpty {
                    self.scrollRectToVisible(targetRect, animated: true)
                }
            }
            var combined = super.accessibilityCustomRotors ?? []
            combined.append(contentsOf: built)
            return combined.isEmpty ? nil : combined
        }
        set {
            super.accessibilityCustomRotors = newValue
        }
    }

    open override var accessibilityValue: String? {
        get { return _text }
        set { super.accessibilityValue = newValue }
    }
    
    open override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
        get {
            let sourceText = _delectedText ?? _innerText
            guard sourceText.length > 0 else { return super.accessibilityCustomActions }
            var actions = super.accessibilityCustomActions ?? []
            let fullRange = NSRange(location: 0, length: sourceText.length)
            sourceText.enumerateAttribute(.bsHighlight, in: fullRange, options: []) { [weak self] value, range, _ in
                guard let self = self,
                      let highlight = value as? TextHighlight else {
                    return
                }
                let rawTitle = (sourceText.string as NSString).substring(with: range)
                    .replacingOccurrences(of: "\u{FFFC}", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let fallbackTitle = (highlight.userInfo?["accessibilityLabel"] as? String) ?? ""
                let title = !rawTitle.isEmpty ? rawTitle : fallbackTitle
                guard !title.isEmpty else { return }
                let custom = UIAccessibilityCustomAction(name: title) { [weak self] _ in
                    guard let self = self else { return false }
                    let rawRect = self._innerLayout?.rect(for: TextRange(range: range)) ?? self.bounds
                    let rect = self._innerLayout != nil ? self._convertRect(fromLayout: rawRect) : rawRect
                    if let tapAction = highlight.tapAction {
                        tapAction(self, self._innerText, range, rect)
                    } else {
                        self._outerDelegate?.textView?(self, didTap: highlight, in: range, rect: rect)
                    }
                    return true
                }
                actions.append(custom)
            }
            return actions.isEmpty ? nil : actions
        }
        set {
            super.accessibilityCustomActions = newValue
        }
    }

    open override var scrollIndicatorInsets: UIEdgeInsets {
        get {
            return super.verticalScrollIndicatorInsets
        }
        set {
            if _insetModifiedByKeyboard {
                _originalScrollIndicatorInsets = newValue
            } else {
                super.verticalScrollIndicatorInsets = newValue
                super.horizontalScrollIndicatorInsets = newValue
            }
        }
    }
    
    open override var frame: CGRect {
        set {
            let oldSize: CGSize = bounds.size
            super.frame = newValue
            let newSize: CGSize = bounds.size
            let changed: Bool = _innerContainer.isVerticalForm ? (oldSize.height != newSize.height) : (oldSize.width != newSize.width)
            if changed {
                _updateInnerContainerSize()
                _commitUpdate()
            }
            if !oldSize.equalTo(newSize) {
                _commitPlaceholderUpdate()
            }
        }
        get {
            return super.frame
        }
    }
    
    open override var bounds: CGRect {
        set {
            let oldSize: CGSize = self.bounds.size
            super.bounds = newValue
            let newSize: CGSize = self.bounds.size
            let changed: Bool = _innerContainer.isVerticalForm ? (oldSize.height != newSize.height) : (oldSize.width != newSize.width)
            if changed {
                _updateInnerContainerSize()
                _commitUpdate()
            }
            if !oldSize.equalTo(newSize) {
                _commitPlaceholderUpdate()
            }
        }
        get {
            return super.bounds
        }
    }
    
    open override func tintColorDidChange() {
        if responds(to: #selector(setter: self.tintColor)) {
            let color: UIColor? = tintColor
            var attrs = _highlightTextAttributes
            var linkAttrs = _linkTextAttributes ?? [NSAttributedString.Key : Any]()
            
            if color == nil {
                attrs?.removeValue(forKey: .foregroundColor)
                attrs?.removeValue(forKey: NSAttributedString.Key(kCTForegroundColorAttributeName as String))
                linkAttrs[.foregroundColor] = BSTextView._defaultTintColor
                linkAttrs[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = BSTextView._defaultTintColor.cgColor
            } else {
                attrs?[.foregroundColor] = color
                attrs?[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = color?.cgColor
                linkAttrs[.foregroundColor] = color
                linkAttrs[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = color?.cgColor
            }
            highlightTextAttributes = attrs
            _interactionController.fallbackSelectionView.color = color != nil ? color! : BSTextView._defaultTintColor
            linkTextAttributes = linkAttrs
            _commitUpdate()
        }
    }
    
    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        var size = size
        if !isVerticalForm && size.width <= 0 {
            size.width = TextContainer.textContainerMaxSize.width
        }
        if isVerticalForm && size.height <= 0 {
            size.height = TextContainer.textContainerMaxSize.height
        }
        
        if (!isVerticalForm && size.width == bounds.size.width) || (isVerticalForm && size.height == bounds.size.height) {
            _updateIfNeeded()
            if !isVerticalForm {
                if _containerView.bounds.size.height <= size.height {
                    return _containerView.bounds.size
                }
            } else {
                if _containerView.bounds.size.width <= size.width {
                    return _containerView.bounds.size
                }
            }
        }
        
        if !isVerticalForm {
            size.height = TextContainer.textContainerMaxSize.height
        } else {
            size.width = TextContainer.textContainerMaxSize.width
        }
        
        let container: TextContainer? = _innerContainer.copy() as? TextContainer
        container?.size = size
        
        let layout = TextLayout(container: container, text: _innerText)
        return layout?.textBoundingSize ?? .zero
    }
    
    // MARK: - Override UIResponder
    
    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        _updateIfNeeded()
        guard let touch = touches.first else {
            super.touchesBegan(touches, with: event)
            return
        }
        let point = touch.location(in: _containerView)
        
        _trackingTime = touch.timestamp
        _touchBeganTime = _trackingTime
        _trackingPoint = point
        _touchBeganPoint = _trackingPoint
        _trackingRange = _selectedTextRange
        
        state.trackingGrabber = .none
        state.trackingCaret = false
        state.trackingPreSelect = false
        state.touchMoved = .none
        state.trackingTouch = false
        state.swallowTouch = false
        
        if !isFirstResponder && !state.selectedWithoutEdit && isHighlightable && !state.ignoreTouchBegan {
            _highlight = _getHighlight(at: point, range: &_highlightRange)
            _highlightLayout = nil
            if _highlight != nil {
                state.trackingTouch = true
                state.swallowTouch = true
                _startLongPressTimer()
                _showHighlight(animated: false)
                return
            }
        }
        
        super.touchesBegan(touches, with: event)
    }
    
    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard state.trackingTouch, let touch = touches.first else {
            super.touchesMoved(touches, with: event)
            return
        }
        _updateIfNeeded()
        let point = touch.location(in: _containerView)
        
        _trackingTime = touch.timestamp
        _trackingPoint = point
        
        if state.touchMoved == .none {
            state.touchMoved = _getMoveDirection()
            if state.touchMoved != .none {
                _endLongPressTimer()
            }
        }
        
        if let currentHighlight = _highlight {
            let hitHighlight = _getHighlight(at: _trackingPoint, range: nil)
            if hitHighlight == currentHighlight {
                _showHighlight(animated: true)
            } else {
                _hideHighlight(animated: true)
            }
        }
        
        if !state.swallowTouch {
            super.touchesMoved(touches, with: event)
        }
    }
    
    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard state.trackingTouch, let touch = touches.first else {
            super.touchesEnded(touches, with: event)
            return
        }
        _updateIfNeeded()
        let point = touch.location(in: _containerView)
        
        _trackingTime = touch.timestamp
        _trackingPoint = point
        
        if state.touchMoved == .none {
            state.touchMoved = _getMoveDirection()
        }
        
        if let highlight = _highlight, state.showingHighlight, let layout = _innerLayout {
            var rect = layout.rect(for: TextRange(range: _highlightRange))
            rect = _convertRect(fromLayout: rect)
            let handledBySpec = _dispatchHighlightAction(trigger: .tap, at: _highlightRange, rect: rect)
            if let tapAction = highlight.tapAction {
                tapAction(self, _innerText, _highlightRange, rect)
            } else if !handledBySpec {
                let shouldTap = _outerDelegate?.textView?(self, shouldTap: highlight, in: _highlightRange) ?? true
                if shouldTap {
                    _outerDelegate?.textView?(self, didTap: highlight, in: _highlightRange, rect: rect)
                }
            }
            _removeHighlight(animated: true)
        }
        
        let shouldForward = !state.swallowTouch
        _endTouchTracking()
        if shouldForward {
            super.touchesEnded(touches, with: event)
        }
    }
    
    open override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        let shouldForward = !state.swallowTouch
        _endTouchTracking()
        _hideMenu()
        if shouldForward {
            super.touchesCancelled(touches, with: event)
        }
    }
    
    override open var canBecomeFirstResponder: Bool {
        if !isSelectable {
            return false
        }
        if !isEditable {
            return false
        }
        if state.ignoreFirstResponder {
            return false
        }
        if let should = _outerDelegate?.textViewShouldBeginEditing?(self) {
            if !should {
                return false
            }
        }
        if let ed = editorDelegate, !ed.textEditorShouldBeginEditing(self) {
            return false
        }
        return true
    }
    
    @discardableResult
    open override func becomeFirstResponder() -> Bool {
        let isFirstResponder: Bool = self.isFirstResponder
        if isFirstResponder {
            return true
        }
        let shouldDetectData = _shouldDetectText()
        let become: Bool = super.becomeFirstResponder()
        if !isFirstResponder && become {
            _endTouchTracking()
            _hideMenu()
            
            state.selectedWithoutEdit = false
            if shouldDetectData != _shouldDetectText() {
                _update()
            }
            _updateIfNeeded()
            _updateSelectionView()
            perform(#selector(self._scrollSelectedRangeToVisible), with: nil, afterDelay: 0)
            
            _outerDelegate?.textViewDidBeginEditing?(self)
            editorDelegate?.textEditorDidBeginEditing(self)
                
            NotificationCenter.default.post(name: NSNotification.Name(rawValue: BSTextView.textViewTextDidBeginEditingNotification), object: self)
        }
        return become
    }
    
    open override var canResignFirstResponder: Bool {
        if !isFirstResponder {
            return true
        }
        if let should = _outerDelegate?.textViewShouldEndEditing?(self) {
            return should
        }
        if let ed = editorDelegate, !ed.textEditorShouldEndEditing(self) {
            return false
        }
        return true
    }
    
    @discardableResult
    override open func resignFirstResponder() -> Bool {
        let isFirstResponder: Bool = self.isFirstResponder
        if !isFirstResponder {
            return true
        }
        let resign: Bool = super.resignFirstResponder()
        if resign {
            if _markedTextRange != nil {
                let markedRange = _markedTextRange?.asRange
                _markedTextRange = nil
                contentCoordinator.updateMarkedTextRange(nil)
                _parseText(dirtyRanges: markedRange.map { [$0] })
                if allowsUndoAndRedo {
                    _undoCoordinator.commitMarkedComposition(currentText: _innerText, selectedRange: _selectedTextRange.asRange)
                }
                _setText(_innerText._bs_plainText(for: NSRange(location: 0, length: _innerText.length)))
            }
            state.selectedWithoutEdit = false
            if _shouldDetectText() {
                _update()
            }
            _endTouchTracking()
            _hideMenu()
            _updateIfNeeded()
            _updateSelectionView()
            _restoreInsets(animated: true)
            
            _outerDelegate?.textViewDidEndEditing?(self)
            editorDelegate?.textEditorDidEndEditing(self)
            
            NotificationCenter.default.post(name: NSNotification.Name(rawValue: BSTextView.textViewTextDidEndEditingNotification), object: self)
        }
        return resign
    }
    
    override open func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        /*
         ------------------------------------------------------
         Default menu actions list:
         cut:                                   Cut
         copy:                                  Copy
         select:                                Select
         selectAll:                             Select All
         paste:                                 Paste
         delete:                                Delete
         _promptForReplace:                     Replace...
         _transliterateChinese:                 简⇄繁
         _showTextStyleOptions:                 𝐁𝐼𝐔
         _define:                               Define
         _addShortcut:                          Add...
         _accessibilitySpeak:                   Speak
         _accessibilitySpeakLanguageSelection:  Speak...
         _accessibilityPauseSpeaking:           Pause Speak
         makeTextWritingDirectionRightToLeft:   ⇋
         makeTextWritingDirectionLeftToRight:   ⇌
         
         ------------------------------------------------------
         Default attribute modifier list:
         toggleBoldface:
         toggleItalics:
         toggleUnderline:
         increaseSize:
         decreaseSize:
         */
        
        if action == #selector(_keyCommandUndo) {
            return allowsUndoAndRedo && isEditable && _canUndo()
        }
        if action == #selector(_keyCommandRedo) {
            return allowsUndoAndRedo && isEditable && _canRedo()
        }
        if action == #selector(_keyCommandToggleBold)
            || action == #selector(_keyCommandToggleItalic)
            || action == #selector(_keyCommandToggleUnderline) {
            return isEditable && _selectedTextRange.asRange.length > 0
        }
        if _selectedTextRange.asRange.length == 0 {
            if action == #selector(self.select(_:)) || action == #selector(self.selectAll(_:)) {
                return _innerText.length > 0
            }
            if action == #selector(self.paste(_:)) {
                return _isPasteboardContainsValidValue()
            }
        } else {
            if action == #selector(self.cut(_:)) {
                return isFirstResponder && isEditable
            }
            if action == #selector(self.copy(_:)) {
                return true
            }
            if action == #selector(self.selectAll(_:)) {
                return _selectedTextRange.asRange.length < _innerText.length
            }
            if action == #selector(self.paste(_:)) {
                return isFirstResponder && isEditable && _isPasteboardContainsValidValue()
            }
            let selString = NSStringFromSelector(action)
            if selString.hasSuffix("define:") && selString.hasPrefix("_") {
                return _getRootViewController() != nil
            }
        }
        return false
    }
    
    override open func reloadInputViews() {
        super.reloadInputViews()
        if (markedTextRange != nil) {
            unmarkText()
        }
    }
    
    // MARK: - Override NSObject(UIResponderStandardEditActions)
    
    override open func cut(_ sender: Any?) {
        _endTouchTracking()
        if _selectedTextRange.asRange.length == 0 {
            return
        }
        
        _copySelectedTextToPasteboard()
        _undoCoordinator.sealCurrentGroup()
        _replaceRangeWithUndo(_selectedTextRange, withText: "", kind: .delete)
    }
    
    override open func copy(_ sender: Any?) {
        _endTouchTracking()
        _copySelectedTextToPasteboard()
    }
    
    override open func paste(_ sender: Any?) {
        _paste(from: UIPasteboard.general)
    }

    package func _paste(from p: UIPasteboard) {
        _endTouchTracking()
        var atr: NSAttributedString? = nil
        
        if allowsPasteAttributedString {
            if let doc = p.bs_Document {
                for (id, spec) in doc.attachments {
                    _cachedDocumentAttachments[id] = spec
                }
                let converted = doc.toNSAttributedString(traitCollection: traitCollection)
                if converted.length > 0 {
                    atr = converted
                }
            }
            if atr == nil {
                atr = p.bs_AttributedString
                if atr?.length ?? 0 == 0 {
                    atr = nil
                }
            }
        }
        if atr == nil && allowsPasteImage {
            let scale: CGFloat = TextUtilities.textScreenScale
            let loader = BSTextImagePipeline.shared.loader
            var loaded: BSTextLoadedImage? = nil
            if let d = p.bs_GIFData {
                loaded = loader.decodeImage(data: d, scale: scale)
            }
            if loaded == nil, let d = p.bs_PNGData {
                loaded = loader.decodeImage(data: d, scale: scale)
            }
            if loaded == nil, let d = p.bs_WEBPData {
                loaded = loader.decodeImage(data: d, scale: scale)
            }
            var img: UIImage? = loaded?.image
            if img == nil {
                img = p.image
            }
            if img == nil, let d = p.bs_ImageData {
                loaded = loader.decodeImage(data: d, scale: scale)
                img = loaded?.image ?? UIImage(data: d, scale: scale)
            }
            if let tmpimg = img, tmpimg.size.width > 1, tmpimg.size.height > 1 {
                var content: Any = tmpimg
                if loaded?.isAnimated == true || loader.isAnimatedImage(tmpimg) {
                    let imgView = loader.makeImageView(for: tmpimg)
                    imgView.frame = CGRect(x: 0, y: 0, width: tmpimg.size.width, height: tmpimg.size.height)
                    content = imgView
                }
                
                let attText = NSAttributedString._bs_attachmentString(with: content, contentMode: UIView.ContentMode.scaleToFill, width: tmpimg.size.width, ascent: tmpimg.size.height, descent: 0)
                
                if let attrs = _typingAttributesHolder._bs_attributes {
                    attText.addAttributes(attrs, range: NSRange(location: 0, length: attText.length))
                }
                atr = attText
            }
        }
        if let atr = atr {
            let insertRange = _selectedTextRange.asRange
            let endPosition: Int = insertRange.location + atr.length
            performIncrementalEdit(selectedRange: NSRange(location: endPosition, length: 0)) { mutable in
                mutable.replaceCharacters(in: insertRange, with: atr)
            }
            let pos = _correctedTextPosition(TextPosition(offset: endPosition))
            let range = _innerLayout?.textRange(byExtending: pos)
            if let range = _correctedTextRange(range) {
                selectedRange = NSRange(location: range.end.offset, length: 0)
            }
        } else {
            let string = p.string
            if let s = string, s != "" {
                _undoCoordinator.sealCurrentGroup()
                _replaceRangeWithUndo(_selectedTextRange, withText: s, kind: .paste)
            }
        }
    }
    
    override open func select(_ sender: Any?) {
        _endTouchTracking()
        
        if _selectedTextRange.asRange.length > 0 || _innerText.length == 0 {
            return
        }
        
        if let newRange = _getClosestTokenRange(at: _selectedTextRange.start), newRange.asRange.length > 0 {
            _inputDelegate?.selectionWillChange(self)
            _selectedTextRange = newRange
            _inputDelegate?.selectionDidChange(self)
        }
        
        _updateIfNeeded()
        _updateOuterProperties()
        _updateSelectionView()
        _hideMenu()
        _showMenu()
    }
    
    override open func selectAll(_ sender: Any?) {
        _trackingRange = nil
        _inputDelegate?.selectionWillChange(self)
        _selectedTextRange = TextRange(range: NSRange(location: 0, length: _innerText.length))
        _inputDelegate?.selectionDidChange(self)
        
        _updateIfNeeded()
        _updateOuterProperties()
        _updateSelectionView()
        _hideMenu()
        _showMenu()
    }
    
    @objc func _define(_ sender: Any?) {
        _hideMenu()
        
        guard let string = _innerText._bs_plainText(for: _selectedTextRange.asRange), string != "" else {
            return
        }
        let resign: Bool = resignFirstResponder()
        if !resign {
            return
        }
        
        let ref = UIReferenceLibraryViewController(term: string)
        ref.view.backgroundColor = UIColor.white
        _getRootViewController()?.present(ref, animated: true) {
        }
    }
    
    // MARK: - Overrice NSObject(NSKeyValueObservingCustomization)
    
    nonisolated private static let automaticallyNotifiesObserversKeys: Set<String> = [
        "text", "font", "textColor", "textAlignment", "dataDetectorTypes", "linkTextAttributes",
        "highlightTextAttributes", "textParser", "attributedText", "textVerticalAlignment",
        "textContainerInset", "exclusionPaths", "isVerticalForm", "linePositionModifier",
        "selectedRange", "typingAttributes"
    ]
    
    override open class func automaticallyNotifiesObservers(forKey key: String) -> Bool {
        if automaticallyNotifiesObserversKeys.contains(key) {
            return false
        }
        return super.automaticallyNotifiesObservers(forKey: key)
    }
    
    // MARK: - @protocol NSCoding
    
    required public init?(coder aDecoder: NSCoder) {
        if aDecoder.requiresSecureCoding && aDecoder.decodeBool(forKey: "bs_secureEncoded") {
            let decodedFrame = aDecoder.decodeCGRect(forKey: "bs_frame")
            super.init(frame: decodedFrame)
            let decodedBounds = aDecoder.decodeCGRect(forKey: "bs_bounds")
            if !decodedBounds.isEmpty && !decodedBounds.equalTo(bounds) {
                bounds = decodedBounds
            }
        } else {
            super.init(coder: aDecoder)
        }
        _initTextView()
        attributedText = aDecoder.decodeObject(of: BSTextCoreArchiverRegistry.allowedClassesSnapshot(), forKey: "attributedText") as? NSAttributedString
        if let decode = aDecoder.decodeObject(of: NSValue.self, forKey: "selectedRange")?.rangeValue {
            selectedRange = decode
        }
        textVerticalAlignment = TextVerticalAlignment(rawValue: aDecoder.decodeInteger(forKey: "textVerticalAlignment")) ?? .top
        dataDetectorTypes = UIDataDetectorTypes(rawValue: UInt(bitPattern: aDecoder.decodeInteger(forKey: "dataDetectorTypes")))
        textContainerInset = aDecoder.decodeUIEdgeInsets(forKey: "textContainerInset")
        if let decode = aDecoder.decodeObject(of: [NSArray.self, UIBezierPath.self], forKey: "exclusionPaths") as? [UIBezierPath] {
            exclusionPaths = decode
        }
        isVerticalForm = aDecoder.decodeBool(forKey: "isVerticalForm")
    }
    
    open override func encode(with aCoder: NSCoder) {
        if aCoder.requiresSecureCoding {
            // Skip UIScrollView/UIView super.encode(with:) to avoid archiving internal
            // UIImageView subviews (_placeHolderView / scroll indicators), which do not
            // conform to NSSecureCoding.
            aCoder.encode(true, forKey: "bs_secureEncoded")
            aCoder.encode(frame, forKey: "bs_frame")
            aCoder.encode(bounds, forKey: "bs_bounds")
        } else {
            super.encode(with: aCoder)
        }
        aCoder.encode(attributedText, forKey: "attributedText")
        aCoder.encode(NSValue(range: selectedRange), forKey: "selectedRange")
        aCoder.encode(textVerticalAlignment.rawValue, forKey: "textVerticalAlignment")
        aCoder.encode(Int(bitPattern: dataDetectorTypes.rawValue), forKey: "dataDetectorTypes")
        aCoder.encode(textContainerInset, forKey: "textContainerInset")
        aCoder.encode(exclusionPaths, forKey: "exclusionPaths")
        aCoder.encode(isVerticalForm, forKey: "isVerticalForm")
    }
    
    // MARK: - NSSecureCoding
    nonisolated public static var supportsSecureCoding: Bool {
        return true
    }
    
}
