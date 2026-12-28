//
//  BSLabel.swift
//  BSText
//
//  Created by BlueSky on 2018/12/19.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import BSTextCore
import UIKit
import os

private let BSLabelGetReleaseQueue = DispatchQueue.global(qos: .default)

/// Time in seconds the fingers must be held down for long press gesture.
fileprivate let kLongPressMinimumDuration = 0.5
/// Maximum movement in points allowed before the long press fails.
fileprivate let kLongPressAllowableMovement: Float = 9
/// Time in seconds for highlight fadeout animation.
fileprivate let kHighlightFadeDuration = 0.15
/// Time in seconds for async display fadeout animation.
fileprivate let kAsyncFadeDuration = 0.08


/**
 The BSLabel class implements a read-only text view.
 
 @discussion The API and behavior is similar to UILabel, but provides more features:
 
 * It supports asynchronous layout and rendering (to avoid blocking UI thread).
 * It extends the CoreText attributes to support more text effects.
 * It allows to add UIImage, UIView and CALayer as text attachments.
 * It allows to add 'highlight' link to some range of text to allow user interact with.
 * It allows to add container path and exclusion paths to control text container's shape.
 * It supports vertical form layout to display CJK text.
 
 See NSAttributedStringExtension.swift for more convenience methods to set the attributes.
 See TextAttribute.swift and TextLayout.swift for more information.
 */
open class BSLabel: UIView, TextDebugTarget, TextAsyncLayerDelegate, NSSecureCoding {
    
    // MARK: - Accessing the Text Attributes
    
    ///=============================================================================
    /// @name Accessing the Text Attributes
    ///=============================================================================
    
    private var _text: String?
    /**
     The text displayed by the label. Default is nil.
     Set a new value to this property also replaces the text in `attributedText`.
     Get the value returns the plain text in `attributedText`.
     */
    @objc open var text: String? {
        set {
            if (_text == newValue) {
                return
            }
            _text = newValue
            _document = nil
            _unscaledTextForDynamicType = nil
            let needAddAttributes = (innerText.length == 0 && (text?.utf16.count ?? 0) > 0)
            innerText.replaceCharacters(in: NSRange(location: 0, length: innerText.length), with: text != nil ? text! : "")
            innerText._bs_removeDiscontinuousAttributes(in: NSRange(location: 0, length: innerText.length))
            if needAddAttributes {
                innerText._bs_setAllFont(font)
                innerText._bs_setAllColor(textColor)
                innerText._bs_setAllShadow(_shadowFromProperties())
                innerText._bs_setAllAlignment(textAlignment)
                switch lineBreakMode {
                case NSLineBreakMode.byWordWrapping, NSLineBreakMode.byCharWrapping, NSLineBreakMode.byClipping:
                    innerText._bs_setAllLineBreakMode(lineBreakMode)
                case NSLineBreakMode.byTruncatingHead, NSLineBreakMode.byTruncatingTail, NSLineBreakMode.byTruncatingMiddle:
                    innerText._bs_setAllLineBreakMode(NSLineBreakMode.byWordWrapping)
                default:
                    break
                }
            }
            if let t = textParser, t.parseText(innerText, selectedRange: nil) {
                _updateOuterTextProperties()
            }
            if !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
                _endTouch()
                invalidateIntrinsicContentSize()
            }
        }
        get {
            return _text
        }
    }
    
    private lazy var _font = BSLabel._defaultFont
    /**
     The font of the text. Default is 17-point system font.
     Set a new value to this property also causes the new font to be applied to the entire `attributedText`.
     Get the value returns the font at the head of `attributedText`.
     */
    @objc open var font: UIFont? {
        set {
            let f = newValue ?? BSLabel._defaultFont
            if _font == f { return }
            _font = f
            _unscaledTextForDynamicType = nil
            innerText._bs_setAllFont(_font)
            if adjustsFontForContentSizeCategory && innerText.length > 0 {
                _applyDynamicTypeScalingIfNeeded()
            } else {
                _attributedText = (innerText.copy() as? NSAttributedString) ?? NSAttributedString(attributedString: innerText)
            }
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
                _endTouch()
                invalidateIntrinsicContentSize()
            }
        }
        get {
            return _font
        }
    }
    
    private var _textColor = UIColor.black
    
    /**
     The color of the text. Default is black.
     Set a new value to this property also causes the new color to be applied to the entire `attributedText`.
     Get the value returns the color at the head of `attributedText`.
     */
    @objc open var textColor: UIColor {
        set {
            if _textColor == newValue {
                return
            }
            _textColor = newValue
            innerText._bs_setAllColor(_textColor)
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
            }
        }
        get {
            return _textColor
        }
    }
    
    private var _shadowColor: UIColor?
    
    /**
     The shadow color of the text. Default is nil.
     Set a new value to this property also causes the shadow color to be applied to the entire `attributedText`.
     Get the value returns the shadow color at the head of `attributedText`.
     */
    @objc open var shadowColor: UIColor? {
        set {
            if (_shadowColor == newValue) {
                return
            }
            _shadowColor = newValue
            innerText._bs_setAllShadow(_shadowFromProperties())
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
            }
        }
        get {
            return _shadowColor
        }
    }
    
    private var _shadowOffset = CGSize.zero
    /**
     The shadow offset of the text. Default is CGSizeZero.
     Set a new value to this property also causes the shadow offset to be applied to the entire `attributedText`.
     Get the value returns the shadow offset at the head of `attributedText`.
     */
    @objc open var shadowOffset: CGSize {
        set {
            if _shadowOffset == newValue {
                return
            }
            _shadowOffset = newValue
            innerText._bs_setAllShadow(_shadowFromProperties())
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
            }
        }
        get {
            return _shadowOffset
        }
    }
    
    private var _shadowBlurRadius: CGFloat = 0
    /**
     The shadow blur of the text. Default is 0.
     Set a new value to this property also causes the shadow blur to be applied to the entire `attributedText`.
     Get the value returns the shadow blur at the head of `attributedText`.
     */
    @objc open var shadowBlurRadius: CGFloat {
        set {
            if _shadowBlurRadius == newValue {
                return
            }
            _shadowBlurRadius = newValue
            innerText._bs_setAllShadow(_shadowFromProperties())
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
            }
        }
        get {
            return _shadowBlurRadius
        }
    }
    
    private var _textAlignment = NSTextAlignment.natural
    /**
     The technique to use for aligning the text. Default is NSTextAlignmentNatural.
     Set a new value to this property also causes the new alignment to be applied to the entire `attributedText`.
     Get the value returns the alignment at the head of `attributedText`.
     */
    @objc open var textAlignment: NSTextAlignment {
        set {
            if _textAlignment == newValue {
                return
            }
            _textAlignment = newValue
            innerText._bs_setAllAlignment(_textAlignment)
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
                _endTouch()
                invalidateIntrinsicContentSize()
            }
        }
        get {
            return _textAlignment
        }
    }
    /**
     The text vertical aligmnent in container. Default is TextVerticalAlignment.center.
     */
    @objc open var textVerticalAlignment = TextVerticalAlignment.center {
        didSet {
            if self.textVerticalAlignment == oldValue {
                return
            }
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
                _endTouch()
                invalidateIntrinsicContentSize()
            }
        }
    }
    
    private var _attributedText: NSAttributedString?
    
    /**
     The styled text displayed by the label.
     Set a new value to this property also replaces the value of the `text`, `font`, `textColor`,
     `textAlignment` and other properties in label.
     
     @discussion It only support the attributes declared in CoreText and TextAttribute.
     See `NSAttributedStringExtension.swift` for more convenience methods to set the attributes.
     */
    @objc open var attributedText: NSAttributedString? {
        set {
            if let existing = _attributedText, let incoming = newValue, existing.isEqual(to: incoming) {
                return
            }
            if _attributedText == nil && newValue == nil {
                return
            }
            _document = nil
            _unscaledTextForDynamicType = nil
            if let n = newValue, n.length > 0 {
                innerText = NSMutableAttributedString(attributedString: n)
                switch lineBreakMode {
                case NSLineBreakMode.byWordWrapping, NSLineBreakMode.byCharWrapping, NSLineBreakMode.byClipping:
                    innerText._bs_setAllLineBreakMode(lineBreakMode)
                case NSLineBreakMode.byTruncatingHead, NSLineBreakMode.byTruncatingTail, NSLineBreakMode.byTruncatingMiddle:
                    innerText._bs_setAllLineBreakMode(NSLineBreakMode.byWordWrapping)
                default:
                    break
                }
            } else {
                innerText = NSMutableAttributedString()
            }
            textParser?.parseText(innerText, selectedRange: nil)
            if !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _updateOuterTextProperties()
                _setLayoutNeedUpdate()
                _endTouch()
                invalidateIntrinsicContentSize()
            }
        }
        get {
            return _attributedText
        }
    }
    
    private var _lineBreakMode = NSLineBreakMode.byTruncatingTail
    /**
     The technique to use for wrapping and truncating the label's text.
     Default is NSLineBreakByTruncatingTail.
     */
    @objc open var lineBreakMode: NSLineBreakMode {
        set {
            if _lineBreakMode == newValue {
                return
            }
            _lineBreakMode = newValue
            innerText._bs_setAllLineBreakMode(_lineBreakMode)
            // allow multi-line break
            switch _lineBreakMode {
            case .byWordWrapping, .byCharWrapping, .byClipping:
                innerContainer.truncationType = .none
                innerText._bs_setAllLineBreakMode(_lineBreakMode)
            case .byTruncatingHead:
                innerContainer.truncationType = .start
                innerText._bs_setAllLineBreakMode(NSLineBreakMode.byWordWrapping)
            case .byTruncatingTail:
                innerContainer.truncationType = .end
                innerText._bs_setAllLineBreakMode(NSLineBreakMode.byWordWrapping)
            case .byTruncatingMiddle:
                innerContainer.truncationType = .middle
                innerText._bs_setAllLineBreakMode(NSLineBreakMode.byWordWrapping)
            default:
                break
            }
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
                _endTouch()
                invalidateIntrinsicContentSize()
            }
        }
        get {
            return _lineBreakMode
        }
    }
    
    private var _truncationToken: NSAttributedString?
    /**
     The truncation token string used when text is truncated. Default is nil.
     When the value is nil, the label use "…" as default truncation token.
     */
    @objc open var truncationToken: NSAttributedString? {
        set {
            if _truncationToken == newValue {
                return
            }
            _truncationToken = newValue
            innerContainer.truncationToken = _truncationToken
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
                _endTouch()
                invalidateIntrinsicContentSize()
            }
        }
        get {
            return _truncationToken
        }
    }
    
    private var _numberOfLines: Int = 1
    /**
     The maximum number of lines to use for rendering text. Default value is 1.
     0 means no limit.
     */
    @objc open var numberOfLines: Int {
        set {
            if _numberOfLines == newValue {
                return
            }
            _numberOfLines = newValue
            innerContainer.maximumNumberOfRows = _numberOfLines
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
                _endTouch()
                invalidateIntrinsicContentSize()
            }
        }
        get {
            return _numberOfLines
        }
    }
    /**
     When `text` or `attributedText` is changed, the parser will be called to modify the text.
     It can be used to add code highlighting or emoticon replacement to text view.
     The default value is nil.
     
     See `TextParser` protocol for more information.
     */
    @objc open var textParser: TextParser? {
        didSet {
            if self.textParser === oldValue {
                return
            }
            if self.textParser?.parseText(innerText, selectedRange: nil) ?? false {
                _updateOuterTextProperties()
                if !ignoreCommonProperties {
                    if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                        _clearContents()
                    }
                    _setLayoutNeedUpdate()
                    _endTouch()
                    invalidateIntrinsicContentSize()
                }
            }
        }
    }
    /**
     The current text layout in text view. It can be used to query the text layout information.
     Set a new value to this property also replaces most properties in this label, such as `text`,
     `color`, `attributedText`, `lineBreakMode`, `textContainerPath`, `exclusionPaths` and so on.
     */
    @objc open var textLayout: TextLayout? {
        set {
            _document = nil
            innerLayout = newValue
            shrinkInnerLayout = nil
            
            if ignoreCommonProperties {
                innerText = newValue?.text as? NSMutableAttributedString ?? NSMutableAttributedString()
                if let container = newValue?.container.copy() as? TextContainer {
                    innerContainer = container
                }
            } else {
                innerText = (newValue?.text != nil) ? NSMutableAttributedString(attributedString: newValue!.text!) : NSMutableAttributedString()
                
                _updateOuterTextProperties()
                
                if let t = newValue?.container.copy() as? TextContainer {
                    innerContainer = t
                } else {
                    innerContainer = TextContainer()
                    innerContainer.size = bounds.size
                    innerContainer.insets = textContainerInset
                }
                _updateOuterContainerProperties()
            }
            
            if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                _clearContents()
            }
            state.layoutNeedUpdate = false
            _setLayoutNeedRedraw()
            _endTouch()
            invalidateIntrinsicContentSize()
        }
        get {
            _updateIfNeeded()
            return innerLayout
        }
    }
    // MARK: - Configuring the Text Container
    
    ///=============================================================================
    /// @name Configuring the Text Container
    ///=============================================================================
    
    private var _textContainerPath: UIBezierPath?
    /**
     A UIBezierPath object that specifies the shape of the text frame. Default value is nil.
     */
    @objc open var textContainerPath: UIBezierPath? {
        set {
            if _textContainerPath == newValue { return }
            
            _textContainerPath = newValue
            innerContainer.path = _textContainerPath
            if textContainerPath == nil {
                innerContainer.size = bounds.size
                innerContainer.insets = textContainerInset
            }
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
                _endTouch()
                invalidateIntrinsicContentSize()
            }
        }
        get {
            return _textContainerPath
        }
    }
    
    private var _exclusionPaths: [UIBezierPath]?
    /**
     An array of UIBezierPath objects representing the exclusion paths inside the
     receiver's bounding rectangle. Default value is nil.
     */
    @objc open var exclusionPaths: [UIBezierPath]? {
        set {
            if _exclusionPaths == newValue { return }
            
            _exclusionPaths = newValue
            if let aPaths = _exclusionPaths {
                innerContainer.exclusionPaths = aPaths
            }
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
                _endTouch()
                invalidateIntrinsicContentSize()
            }
        }
        get {
            return _exclusionPaths
        }
    }
    
    private var _textContainerInset = UIEdgeInsets.zero
    /**
     The inset of the text container's layout area within the text view's content area.
     Default value is UIEdgeInsetsZero.
     */
    @objc open var textContainerInset: UIEdgeInsets {
        set {
            if _textContainerInset == newValue { return }
            
            _textContainerInset = newValue
            innerContainer.insets = _textContainerInset
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
                _endTouch()
                invalidateIntrinsicContentSize()
            }
        }
        get {
            return _textContainerInset
        }
    }
    
    private var _verticalForm = false
    /**
     Whether the receiver's layout orientation is vertical form. Default is false.
     It may used to display CJK text.
     */
    @objc open var verticalForm: Bool {
        set {
            if _verticalForm == newValue { return }
            
            _verticalForm = newValue
            innerContainer.isVerticalForm = _verticalForm
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
                _endTouch()
                invalidateIntrinsicContentSize()
            }
        }
        get {
            return _verticalForm
        }
    }
    
    private var _linePositionModifier: TextLinePositionModifier?
    /**
     The text line position modifier used to modify the lines' position in layout.
     Default value is nil.
     See `TextLinePositionModifier` protocol for more information.
     */
    @objc open var linePositionModifier: TextLinePositionModifier? {
        set {
            if _linePositionModifier === newValue { return }
            
            _linePositionModifier = newValue?.copy() as? TextLinePositionModifier
            innerContainer.linePositionModifier = _linePositionModifier
            if innerText.length != 0 && !ignoreCommonProperties {
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedUpdate()
                _endTouch()
                invalidateIntrinsicContentSize()
            }
        }
        get {
            return _linePositionModifier
        }
    }
    
    private var _debugOption: TextDebugOption? = TextDebugOption.shared
    
    /**
     The debug option to display CoreText layout result.
     The default value is TextDebugOption.shared.
     */
    @objc open var debugOption: TextDebugOption? {
        set {
            let oldNeedDraw = _debugOption?.needDrawDebug ?? false
            _debugOption = newValue?.copy() as? TextDebugOption
            let newNeedDraw = _debugOption?.needDrawDebug ?? false
            if oldNeedDraw || newNeedDraw {
                _setLayoutNeedRedraw()
            }
        }
        get {
            return _debugOption
        }
    }
    // MARK: - Getting the Layout Constraints
    
    ///=============================================================================
    /// @name Getting the Layout Constraints
    ///=============================================================================
    
    /**
     The preferred maximum width (in points) for a multiline label.
     
     @discussion This property affects the size of the label when layout constraints
     are applied to it. During layout, if the text extends beyond the width
     specified by this property, the additional text is flowed to one or more new
     lines, thereby increasing the height of the label. If the text is vertical
     form, this value will match to text height.
     */
    @objc open var preferredMaxLayoutWidth: CGFloat = 0 {
        didSet {
            if self.preferredMaxLayoutWidth == oldValue {
                return
            }
            invalidateIntrinsicContentSize()
        }
    }
    // MARK: - Interacting with Text Data
    
    ///=============================================================================
    /// @name Interacting with Text Data
    ///=============================================================================
    
    /**
     When user tap the label, this action will be called (similar to tap gesture).
     The default value is nil.
     */
    @objc open var textTapAction: TextAction?
    /**
     When user long press the label, this action will be called (similar to long press gesture).
     The default value is nil.
     */
    @objc open var textLongPressAction: TextAction?
    /**
     When user tap the highlight range of text, this action will be called.
     The default value is nil.
     */
    @objc open var highlightTapAction: TextAction?
    /**
     When user long press the highlight range of text, this action will be called.
     The default value is nil.
     */
    @objc open var highlightLongPressAction: TextAction?
    // MARK: - Configuring the Display Mode
    
    ///=============================================================================
    /// @name Configuring the Display Mode
    ///=============================================================================
    
    /**
     A Boolean value indicating whether the layout and rendering codes are running
     asynchronously on background threads.
     
     The default value is `false`.
     */
    @objc open var displaysAsynchronously = false {
        didSet {
            (layer as? TextAsyncLayer)?.displaysAsynchronously = displaysAsynchronously
        }
    }
    
    /**
     If the value is true, and the layer is rendered asynchronously, then it will
     set label.layer.contents to nil before display.
     
     The default value is `true`.
     
     @discussion When the asynchronously display is enabled, the layer's content will
     be updated after the background render process finished. If the render process
     can not finished in a vsync time (1/60 second), the old content will be still kept
     for display. You may manually clear the content by set the layer.contents to nil
     after you update the label's properties, or you can just set this property to true.
     */
    @objc open var clearContentsBeforeAsynchronouslyDisplay = true
    
    /**
     If the value is true, and the layer is rendered asynchronously, then it will add
     a fade animation on layer when the contents of layer changed.
     
     The default value is `true`.
     */
    @objc open var fadeOnAsynchronouslyDisplay = true
    
    /**
     If the value is true, then it will add a fade animation on layer when some range
     of text become highlighted.
     
     The default value is `true`.
     */
    @objc open var fadeOnHighlight = true
    
    /**
     Ignore common properties (such as text, font, textColor, attributedText...) and
     only use "textLayout" to display content.
     
     The default value is `false`.
     
     @discussion If you control the label content only through "textLayout", then
     you may set this value to true for higher performance.
     */
    @objc open var ignoreCommonProperties = false
    
    /*
     Tips:
     
     1. If you only need a UILabel alternative to display rich text and receive link touch event,
     you do not need to adjust the display mode properties.
     
     2. If you have performance issues, you may enable the asynchronous display mode
     by setting the `displaysAsynchronously` to true.
     
     3. If you want to get the highest performance, you should do text layout with
     `TextLayout` class in background thread. Here's an example:
     
     let label = BSLabel()
     label.displaysAsynchronously = true
     label.ignoreCommonProperties = true
     
     DispatchQueue.global().async(execute: {
     
         // Create attributed string.
         let text = NSMutableAttributedString.init(string: "Some Text")
         text._bs_setAllFont(UIFont.systemFont(ofSize: 16))
         text._bs_setAllColor(.gray)
         text._bs_set(color: .red, range: NSRange(location: 0, length: 4))
     
         // Create text container
         let container = TextContainer()
         container.size = CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude)
         container.maximumNumberOfRows = 0
     
         // Generate a text layout.
         let layout = TextLayout(container: container, text: text)
     
         DispatchQueue.main.async(execute: {
     
             label.size = layout.textBoundingSize
             label.textLayout = layout
         })
     })
     
     */

    private var _document: BSTextDocument?
    /**
     Cross-platform value-type document (RFC-02). Setting this renders via
     `toNSAttributedString(traitCollection:)` without embedding `UIView` or closures.
     */
    open var document: BSTextDocument? {
        get {
            if let doc = _document {
                return doc
            }
            guard let attr = _attributedText else { return nil }
            return BSTextDocument(nsAttributedString: attr)
        }
        set {
            if _document == newValue {
                return
            }
            let oldIDs = Set(_document?.attachments.keys.map { $0 } ?? [])
            let newIDs = Set(newValue?.attachments.keys.map { $0 } ?? [])
            let removedIDs = oldIDs.subtracting(newIDs)
            if !removedIDs.isEmpty {
                for id in removedIDs {
                    if let view = _mountedProviderViews.removeValue(forKey: id) {
                        attachmentViewProvider?.recycleView(view, for: id)
                        if view.superview === self {
                            view.removeFromSuperview()
                        }
                    }
                }
            }
            if let doc = newValue {
                attributedText = doc.toNSAttributedString(traitCollection: traitCollection)
                _document = doc
            } else {
                _recycleAllProviderViews()
                attributedText = nil
                _document = nil
            }
        }
    }

    /**
     Main-actor provider that creates, updates, and recycles `UIView` instances for `.bsAttachmentSpec` entries.
     Views are never stored inside `BSTextDocument`, `NSAttributedString`, or `TextLayout`.
     */
    public weak var attachmentViewProvider: (any BSAttachmentViewProvider)? {
        didSet {
            if oldValue !== attachmentViewProvider {
                for (id, view) in _mountedProviderViews {
                    oldValue?.recycleView(view, for: id)
                    if view.superview === self {
                        view.removeFromSuperview()
                    }
                }
                _mountedProviderViews.removeAll()
                _syncAttachmentProviderViews()
            }
        }
    }

    /**
     Unified value-type highlight action callback triggered on tap or long-press of `.bsHighlightSpec` ranges.
     */
    public var onAction: ((BSHighlightAction, BSHighlightContext) -> Void)?

    private var _mountedProviderViews = [BSAttachmentID: UIView]()

    private func _recycleAllProviderViews() {
        for (id, view) in _mountedProviderViews {
            attachmentViewProvider?.recycleView(view, for: id)
            if view.superview === self {
                view.removeFromSuperview()
            }
        }
        _mountedProviderViews.removeAll()
    }

    private func _syncAttachmentProviderViews(using targetLayout: TextLayout? = nil) {
        guard let provider = attachmentViewProvider,
              let layout = targetLayout ?? _innerLayout() else {
            _recycleAllProviderViews()
            return
        }

        let sourceText = layout.text ?? innerText
        let fullRange = NSRange(location: 0, length: sourceText.length)
        guard fullRange.length > 0 else {
            _recycleAllProviderViews()
            return
        }

        var seenIDs = Set<BSAttachmentID>()
        let size = layer.bounds.size
        let boundingSize = layout.textBoundingSize
        var offset = CGPoint.zero
        if textVerticalAlignment == .center {
            if layout.container.isVerticalForm {
                offset.x = -(size.width - boundingSize.width) * 0.5
            } else {
                offset.y = (size.height - boundingSize.height) * 0.5
            }
        } else if textVerticalAlignment == .bottom {
            if layout.container.isVerticalForm {
                offset.x = -(size.width - boundingSize.width)
            } else {
                offset.y = size.height - boundingSize.height
            }
        }
        offset = TextUtilities.TextCGPoint(pixelRound: offset)

        sourceText.enumerateAttribute(.bsAttachmentSpec, in: fullRange, options: []) { value, range, _ in
            guard let spec = value as? BSAttachmentSpec else { return }
            seenIDs.insert(spec.id)
            let rawRect = layout.rect(for: TextRange(range: range))
            let viewRect: CGRect
            if rawRect.isNull {
                viewRect = .zero
            } else {
                viewRect = rawRect.offsetBy(dx: offset.x, dy: offset.y)
            }
            let view: UIView
            if let existing = _mountedProviderViews[spec.id] {
                provider.updateView(existing, for: spec)
                view = existing
            } else {
                view = provider.makeView(for: spec)
                _mountedProviderViews[spec.id] = view
            }
            if view.superview !== self {
                addSubview(view)
            }
            view.frame = viewRect
        }

        let staleIDs = _mountedProviderViews.keys.filter { !seenIDs.contains($0) }
        for id in staleIDs {
            if let view = _mountedProviderViews.removeValue(forKey: id) {
                provider.recycleView(view, for: id)
                if view.superview === self {
                    view.removeFromSuperview()
                }
            }
        }
    }

    private func _dispatchHighlightAction(trigger: BSHighlightContext.Trigger, at range: NSRange, rect: CGRect) -> Bool {
        let sourceText = innerLayout?.text ?? innerText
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

    private lazy var innerText = NSMutableAttributedString() ///< nonnull
    package var innerLayout: TextLayout?
    package var _expandState: AnyObject?
    package var _asyncLayoutToken: UInt64 = 0
    private var _tiledHost: BSTiledLayerHost?

    /// Single source of truth for document version, dirty paragraphs, and Dynamic Type baselines (RFC-04).
    public let contentCoordinator = BSTextContentCoordinator()

    /// VoiceOver accessibility tree and custom rotor configuration (RFC-04).
    public var accessibilityConfiguration = BSTextAccessibilityConfiguration() {
        didSet {
            super.isAccessibilityElement = !_usesSegmentedAccessibilityTree()
        }
    }

    /// Convenience accessor mapping to `accessibilityConfiguration.mode`.
    public var accessibilityMode: BSAccessibilityMode {
        get { accessibilityConfiguration.mode }
        set { accessibilityConfiguration.mode = newValue }
    }

    /// Convenience accessor mapping to `accessibilityConfiguration.enableLinkCustomRotor`.
    public var enableLinkCustomRotor: Bool {
        get { accessibilityConfiguration.enableLinkCustomRotor }
        set { accessibilityConfiguration.enableLinkCustomRotor = newValue }
    }

    /// Optional upper bound (in points) for Dynamic Type font scaling.
    public var maximumDynamicTypePointSize: CGFloat? {
        didSet {
            contentCoordinator.maximumDynamicTypePointSize = maximumDynamicTypePointSize
            if adjustsFontForContentSizeCategory && maximumDynamicTypePointSize != oldValue {
                _applyDynamicTypeScalingIfNeeded()
                _setLayoutNeedUpdate()
                invalidateIntrinsicContentSize()
            }
        }
    }

    /// Distance from the top of the label to the first visible line's baseline (RFC-04).
    public var firstLineBaselineOffsetFromTop: CGFloat? {
        _updateIfNeeded()
        return innerLayout?.firstLineBaselineOffset
    }

    /// Distance from the top of the label to the last visible line's baseline (RFC-04).
    public var lastLineBaselineOffsetFromTop: CGFloat? {
        _updateIfNeeded()
        return innerLayout?.lastLineBaselineOffset
    }

    /// Immutable layout snapshot backing this label (RFC-03).
    public var layoutSnapshot: BSLayoutSnapshot? {
        _updateIfNeeded()
        return innerLayout?.snapshot
    }

    /// Optional visible viewport rect in label coordinates for native-scale band tiling.
    public var visibleViewportRect: CGRect?

    /// Updates the visible viewport rectangle used to mount and cancel tile bands on oversized labels.
    public func updateVisibleViewport(_ rect: CGRect) {
        visibleViewportRect = rect
        let renderContext = _currentRenderContext()
        if case .viewportTiled = BSViewportTiledRenderer.resolveMode(for: bounds.size, context: renderContext) {
            _updateIfNeeded()
            _renderTiled(context: renderContext)
        }
    }

    private func _currentRenderContext() -> BSTextRenderContext {
        let base = traitCollection.bs_renderContext
        let extended = (layer as? TextAsyncLayer)?.prefersExtendedRange ?? BSRenderConfiguration.prefersExtendedRange
        return BSTextRenderContext(
            displayScale: TextUtilities.resolvedDisplayScale(for: self),
            colorScheme: base.colorScheme,
            contrast: base.contrast,
            layoutDirection: base.layoutDirection,
            contentSizeCategory: base.contentSizeCategory,
            pixelSnapPolicy: base.pixelSnapPolicy,
            prefersExtendedRange: extended
        )
    }

    private func _renderTiled(context renderContext: BSTextRenderContext) {
        let drawLayout = (state.showingHighlight && (highlightLayout != nil)) ? _highlightLayout() : _innerLayout()
        guard let currentLayout = drawLayout, bounds.width >= 1, bounds.height >= 1 else {
            _tiledHost?.clear()
            return
        }
        guard case let .viewportTiled(tileW, tileH) = BSViewportTiledRenderer.resolveMode(for: bounds.size, context: renderContext) else {
            _tiledHost?.clear()
            return
        }
        let host = _tiledHost ?? {
            let created = BSTiledLayerHost(hostLayer: layer)
            _tiledHost = created
            return created
        }()
        let visible = visibleViewportRect ?? CGRect(origin: .zero, size: CGSize(width: bounds.width, height: min(bounds.height, 1_024)))
        let boundingSize = currentLayout.textBoundingSize
        var point = CGPoint.zero
        if textVerticalAlignment == .center {
            if currentLayout.container.isVerticalForm {
                point.x = -(bounds.width - boundingSize.width) * 0.5
            } else {
                point.y = (bounds.height - boundingSize.height) * 0.5
            }
        } else if textVerticalAlignment == .bottom {
            if currentLayout.container.isVerticalForm {
                point.x = -(bounds.width - boundingSize.width)
            } else {
                point.y = bounds.height - boundingSize.height
            }
        }
        point = TextUtilities.TextCGPoint(pixelRound: point)
        _syncAttachmentProviderViews(using: currentLayout)
        host.update(
            containerSize: bounds.size,
            visibleRect: visible,
            tileSize: CGSize(width: tileW, height: tileH),
            layout: currentLayout,
            renderContext: renderContext,
            backgroundColor: isOpaque ? backgroundColor?.cgColor : nil,
            isOpaque: isOpaque,
            layoutOrigin: point,
            debugOption: _debugOption
        )
    }
    private var _unscaledTextForDynamicType: NSAttributedString?
    private lazy var innerContainer = TextContainer() ///< nonnull
    private lazy var attachmentViews = [UIView]()
    private lazy var attachmentLayers = [CALayer]()
    private lazy var highlightRange = NSRange(location: 0, length: 0) ///< current highlight range
    private var highlight: TextHighlight? ///< highlight attribute in `_highlightRange`
    private var highlightLayout: TextLayout? ///< when _state.showingHighlight=YES, this layout should be displayed
    private var shrinkInnerLayout: TextLayout?
    private var shrinkHighlightLayout: TextLayout?
    private let longPressTimerStorage = OSAllocatedUnfairLock<Timer?>(uncheckedState: nil)
    private var longPressTimer: Timer? {
        get { longPressTimerStorage.withLockUnchecked { $0 } }
        set { longPressTimerStorage.withLockUnchecked { $0 = newValue } }
    }
    private var touchBeganPoint = CGPoint.zero
    
    private lazy var state = State()
    
    private struct State {
        var layoutNeedUpdate : Bool = false
        var showingHighlight : Bool = false
        
        var trackingTouch : Bool = false
        var swallowTouch : Bool = false
        var touchMoved : Bool = false
        
        var hasTapAction : Bool = false
        var hasLongPressAction : Bool = false
        
        var contentsNeedFade : Bool = false
    }
    
    // MARK: - Private
    private func _updateIfNeeded() {
        if state.layoutNeedUpdate {
            state.layoutNeedUpdate = false
            _updateLayout()
            layer.setNeedsDisplay()
        }
    }
    
    private func _updateLayout() {
        innerLayout = TextLayout(container: innerContainer, text: innerText)
        shrinkInnerLayout = BSLabel._shrinkLayout(with: innerLayout)
    }
    
    private func _setLayoutNeedUpdate() {
        state.layoutNeedUpdate = true
        _clearInnerLayout()
        _setLayoutNeedRedraw()
    }
    
    private func _setLayoutNeedRedraw() {
        layer.setNeedsDisplay()
    }
    
    private func _clearInnerLayout() {
        if innerLayout == nil && shrinkInnerLayout == nil {
            return
        }
        let oldLayout = innerLayout
        let oldShrink = shrinkInnerLayout
        innerLayout = nil
        shrinkInnerLayout = nil
        let box = OSAllocatedUnfairLock<(TextLayout?, TextLayout?)>(uncheckedState: (oldLayout, oldShrink))
        DispatchQueue.main.async {
            _ = box.withLockUnchecked { $0 }
        }
    }
    
    private func _innerLayout() -> TextLayout? {
        return (shrinkInnerLayout != nil) ? shrinkInnerLayout : innerLayout
    }
    
    private func _highlightLayout() -> TextLayout? {
        return (shrinkHighlightLayout != nil) ? shrinkHighlightLayout : highlightLayout
    }
    
    private class func _shrinkLayout(with layout: TextLayout?) -> TextLayout? {
        guard let layout = layout else {
            return nil
        }
        guard let t = layout.text, t.length > 0, layout.lines.count == 0 else {
            return nil
        }
        
        guard let container = layout.container.copy() as? TextContainer else {
            return nil
        }
        container.maximumNumberOfRows = 1
        var containerSize = container.size
        if container.isVerticalForm == false {
            containerSize.height = TextContainer.textContainerMaxSize.height
        } else {
            containerSize.width = TextContainer.textContainerMaxSize.width
        }
        container.size = containerSize
        return TextLayout(container: container, text: layout.text)
    }
    
    private func _startLongPressTimer() {
        longPressTimer?.invalidate()

        let timer = Timer(timeInterval: kLongPressMinimumDuration, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?._trackDidLongPress()
            }
        }
        longPressTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    
    private func _endLongPressTimer() {
        longPressTimer?.invalidate()
        longPressTimer = nil
    }
    
    @objc private func _trackDidLongPress() {
        _endLongPressTimer()
        if state.hasLongPressAction && (textLongPressAction != nil) {
            var range = NSRange(location: NSNotFound, length: 0)
            var rect = CGRect.null
            let point: CGPoint = _convertPoint(toLayout: touchBeganPoint)
            let textRange: TextRange? = innerLayout?.textRange(at: point)
            var textRect: CGRect = innerLayout?.rect(for: textRange) ?? CGRect.zero
            textRect = _convertRect(fromLayout: textRect)
            if textRange != nil {
                if let aRange = textRange?.asRange {
                    range = aRange
                }
                rect = textRect
            }
            textLongPressAction?(self, innerText, range, rect)
        }
        if (highlight != nil) {
            let start = TextPosition.position(with: highlightRange.location)
            let end = TextPosition.position(with: highlightRange.location + highlightRange.length, affinity: TextAffinity.backward)
            let range = TextRange.range(with: start, end: end)
            var rect: CGRect = innerLayout!.rect(for: range)
            rect = _convertRect(fromLayout: rect)
            let didDispatch = _dispatchHighlightAction(trigger: .longPress, at: highlightRange, rect: rect)
            let longPressAction: TextAction? = (highlight!.longPressAction != nil) ? highlight!.longPressAction : highlightLongPressAction
            if let longPressAction = longPressAction {
                longPressAction(self, innerText, highlightRange, rect)
            }
            if didDispatch || longPressAction != nil {
                _removeHighlight(animated: true)
                state.trackingTouch = false
            }
        }
    }
    
    private func _getHighlight(at point: CGPoint, range: NSRangePointer?) -> TextHighlight? {
        var point = point
        
        guard let c = innerLayout?.containsHighlight, c else {
            return nil
        }
        point = _convertPoint(toLayout: point)
        
        guard let textRange = innerLayout?.textRange(at: point) else {
            return nil
        }
        
        var startIndex = textRange.start.offset
        if startIndex == innerText.length {
            if startIndex > 0 {
                startIndex = startIndex - 1
            }
        }
        let highlightRange = NSRangePointer.allocate(capacity: 1)
        defer {
            highlightRange.deallocate()
        }
        
        guard let highlight = innerText.attribute(NSAttributedString.Key(rawValue: TextAttribute.textHighlightAttributeName), at: startIndex, longestEffectiveRange: highlightRange, in: NSRange(location: 0, length: innerText.length)) as? TextHighlight else {
            return nil
        }
        
        range?.pointee = highlightRange.pointee
        
        return highlight
    }
    
    private func _showHighlight(animated: Bool) {
        if highlight == nil { return }
        if highlightLayout == nil {
            let hiText = innerText.mutableCopy() as! NSMutableAttributedString
            let newAttrs = highlight?.attributes
            for (key, value) in newAttrs ?? [:] {
                hiText._bs_set(attribute: key, value: value, range: highlightRange)
            }
            highlightLayout = TextLayout(container: innerContainer, text: hiText)
            shrinkHighlightLayout = BSLabel._shrinkLayout(with: highlightLayout)
            if highlightLayout == nil {
                highlight = nil
            }
        }
        
        if (highlightLayout != nil) && !state.showingHighlight {
            state.showingHighlight = true
            state.contentsNeedFade = animated
            _setLayoutNeedRedraw()
        }
    }
    
    private func _hideHighlight(animated: Bool) {
        if state.showingHighlight {
            state.showingHighlight = false
            state.contentsNeedFade = animated
            _setLayoutNeedRedraw()
        }
    }
    
    private func _removeHighlight(animated: Bool) {
        _hideHighlight(animated: animated)
        highlight = nil
        highlightLayout = nil
        shrinkHighlightLayout = nil
    }
    
    private func _endTouch() {
        _endLongPressTimer()
        _removeHighlight(animated: true)
        state.trackingTouch = false
    }

    package static func _shouldInvokeHighlightTap(wasTouchCancelled: Bool, touchMoved: Bool, touchStillInsideHighlight: Bool) -> Bool {
        if wasTouchCancelled {
            return false
        }
        return !touchMoved || touchStillInsideHighlight
    }

    private func _endTrackedTouch(_ touch: UITouch?, wasTouchCancelled: Bool) {
        guard state.trackingTouch else { return }

        _endLongPressTimer()

        if !state.touchMoved && (textTapAction != nil) {
            var range = NSRange(location: NSNotFound, length: 0)
            var rect = CGRect.null
            let point: CGPoint = _convertPoint(toLayout: touchBeganPoint)
            let textRange: TextRange? = innerLayout?.textRange(at: point)
            var textRect: CGRect = innerLayout!.rect(for: textRange)
            textRect = _convertRect(fromLayout: textRect)
            if textRange != nil {
                if let aRange = textRange?.asRange {
                    range = aRange
                }
                rect = textRect
            }
            textTapAction?(self, innerText, range, rect)
        }

        if highlight != nil {
            let touchStillInsideHighlight: Bool
            if let touch = touch {
                touchStillInsideHighlight = _getHighlight(at: touch.location(in: self), range: nil) == highlight
            } else {
                touchStillInsideHighlight = false
            }

            if BSLabel._shouldInvokeHighlightTap(
                wasTouchCancelled: wasTouchCancelled,
                touchMoved: state.touchMoved,
                touchStillInsideHighlight: touchStillInsideHighlight
            ) {
                let start = TextPosition.position(with: highlightRange.location)
                let end = TextPosition.position(with: highlightRange.location + highlightRange.length, affinity: .backward)
                let range = TextRange.range(with: start, end: end)
                var rect: CGRect = innerLayout!.rect(for: range)
                rect = _convertRect(fromLayout: rect)
                _ = _dispatchHighlightAction(trigger: .tap, at: highlightRange, rect: rect)
                if let tapAction = highlight?.tapAction != nil ? highlight!.tapAction : highlightTapAction {
                    tapAction(self, innerText, highlightRange, rect)
                }
            }
            _removeHighlight(animated: fadeOnHighlight)
        }

        state.trackingTouch = false
    }
    
    private func _convertPoint(toLayout point: CGPoint) -> CGPoint {
        var point = point
        let boundingSize: CGSize = innerLayout!.textBoundingSize
        if let v = innerLayout?.container.isVerticalForm, v {
            var w = innerLayout!.textBoundingSize.width
            if w < bounds.size.width {
                w = bounds.size.width
            }
            point.x += innerLayout!.container.size.width - w
            if textVerticalAlignment == TextVerticalAlignment.center {
                point.x += (bounds.size.width - boundingSize.width) * 0.5
            } else if textVerticalAlignment == TextVerticalAlignment.bottom {
                point.x += bounds.size.width - boundingSize.width
            }
            return point
        } else {
            if textVerticalAlignment == TextVerticalAlignment.center {
                point.y -= (bounds.size.height - boundingSize.height) * 0.5
            } else if textVerticalAlignment == TextVerticalAlignment.bottom {
                point.y -= bounds.size.height - boundingSize.height
            }
            return point
        }
    }
    
    private func _convertPoint(fromLayout point: CGPoint) -> CGPoint {
        var point = point
        let boundingSize: CGSize = innerLayout!.textBoundingSize
        if let v = innerLayout?.container.isVerticalForm, v {
            var w = innerLayout!.textBoundingSize.width
            if w < bounds.size.width {
                w = bounds.size.width
            }
            point.x -= innerLayout!.container.size.width - w
            if boundingSize.width < bounds.size.width {
                if textVerticalAlignment == TextVerticalAlignment.center {
                    point.x -= (bounds.size.width - boundingSize.width) * 0.5
                } else if textVerticalAlignment == TextVerticalAlignment.bottom {
                    point.x -= bounds.size.width - boundingSize.width
                }
            }
            return point
        } else {
            if boundingSize.height < bounds.size.height {
                if textVerticalAlignment == TextVerticalAlignment.center {
                    point.y += (bounds.size.height - boundingSize.height) * 0.5
                } else if textVerticalAlignment == TextVerticalAlignment.bottom {
                    point.y += bounds.size.height - boundingSize.height
                }
            }
            return point
        }
    }
    
    private func _convertRect(toLayout rect: CGRect) -> CGRect {
        var rect = rect
        rect.origin = _convertPoint(toLayout: rect.origin)
        return rect
    }
    
    private func _convertRect(fromLayout rect: CGRect) -> CGRect {
        var rect = rect
        rect.origin = _convertPoint(fromLayout: rect.origin)
        return rect
    }
    
    private static let _defaultFont = UIFont.systemFont(ofSize: 17)
    
    private func _shadowFromProperties() -> NSShadow? {
        if !(shadowColor != nil) || shadowBlurRadius < 0 {
            return nil
        }
        let shadow = NSShadow()
        shadow.shadowColor = shadowColor
        #if !TARGET_INTERFACE_BUILDER
        shadow.shadowOffset = shadowOffset
        #else
        shadow.shadowOffset = CGSize(width: shadowOffset.x, height: shadowOffset.y)
        #endif
        shadow.shadowBlurRadius = shadowBlurRadius
        return shadow
    }
    
    private func _updateOuterLineBreakMode() {
        if innerContainer.truncationType != .none {
            switch innerContainer.truncationType {
            case .start:
                _lineBreakMode = NSLineBreakMode.byTruncatingHead
            case .end:
                _lineBreakMode = NSLineBreakMode.byTruncatingTail
            case .middle:
                _lineBreakMode = NSLineBreakMode.byTruncatingMiddle
            default:
                break
            }
        } else {
            _lineBreakMode = innerText._bs_lineBreakMode
        }
    }
    
    private func _updateOuterTextProperties() {
        
        _text = innerText._bs_plainText(for: NSRange(location: 0, length: innerText.length))
        _font = innerText._bs_font ?? BSLabel._defaultFont
        _textColor = innerText._bs_color ?? UIColor.black
        
        _textAlignment = innerText._bs_alignment
        _lineBreakMode = innerText._bs_lineBreakMode
        let shadow: NSShadow? = innerText._bs_shadow
        _shadowColor = shadow?.shadowColor as? UIColor
        // TARGET_INTERFACE_BUILDER
        _shadowOffset = shadow?.shadowOffset ?? .zero
        
        _shadowBlurRadius = shadow?.shadowBlurRadius ?? 0
        _attributedText = (innerText.copy() as? NSAttributedString) ?? NSAttributedString(attributedString: innerText)
        _updateOuterLineBreakMode()
    }
    
    private func _updateOuterContainerProperties() {
        _truncationToken = innerContainer.truncationToken
        _numberOfLines = innerContainer.maximumNumberOfRows
        _textContainerPath = innerContainer.path
        _exclusionPaths = innerContainer.exclusionPaths
        _textContainerInset = innerContainer.insets
        _verticalForm = innerContainer.isVerticalForm
        _linePositionModifier = innerContainer.linePositionModifier
        _updateOuterLineBreakMode()
    }
    
    private func _clearContents() {
        guard let image = layer.contents as AnyObject? else {
            return
        }
        layer.contents = nil
        let box = OSAllocatedUnfairLock<AnyObject>(uncheckedState: image)
        BSLabelGetReleaseQueue.async {
            _ = box.withLockUnchecked { $0 }
        }
    }
    
    /// When true, `BSLabel` scales fonts dynamically when the user's preferred content size category changes.
    /// Defaults to `false` to preserve existing layouts.
    @objc open var adjustsFontForContentSizeCategory: Bool = false {
        didSet {
            contentCoordinator.adjustsFontForContentSizeCategory = adjustsFontForContentSizeCategory
            if adjustsFontForContentSizeCategory != oldValue {
                if adjustsFontForContentSizeCategory {
                    _applyDynamicTypeScalingIfNeeded()
                } else if let original = _unscaledTextForDynamicType {
                    innerText = (original.mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString(attributedString: original)
                    _unscaledTextForDynamicType = nil
                    _updateOuterTextProperties()
                }
                _setLayoutNeedUpdate()
                invalidateIntrinsicContentSize()
            }
        }
    }
    
    /// Legacy compatibility flag mapped to `accessibilityMode` (`.segmented` vs `.singleElement`).
    @objc open var prefersSegmentedAccessibility: Bool {
        get { accessibilityMode == .segmented }
        set { accessibilityMode = newValue ? .segmented : .singleElement }
    }
    
    /// Number of times a redraw-only update (e.g. Dark Mode trait change) was requested without invalidating layout.
    package var _layoutInvalidationCount: Int = 0
    package var _redrawRequestCount: Int = 0
    
    private func _initLabel() {
        (layer as? TextAsyncLayer)?.displaysAsynchronously = false
        layer.contentsScale = TextUtilities.resolvedDisplayScale(for: self)
        contentMode = .redraw
        
        TextDebugOption.add(self)
        
        innerContainer.truncationType = .end
        innerContainer.maximumNumberOfRows = numberOfLines
        
        super.isAccessibilityElement = !_usesSegmentedAccessibilityTree()
        
        if #available(iOS 17.0, *) {
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (label: BSLabel, _) in
                // Dark Mode does not alter glyph metrics or line breaks: redraw only.
                label._redrawRequestCount += 1
                label._setLayoutNeedRedraw()
            }
            registerForTraitChanges([UITraitDisplayScale.self]) { (label: BSLabel, _) in
                label.layer.contentsScale = TextUtilities.resolvedDisplayScale(for: label)
                label._setLayoutNeedRedraw()
            }
            registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (label: BSLabel, _) in
                guard label.adjustsFontForContentSizeCategory else { return }
                label._applyDynamicTypeScalingIfNeeded()
                label._layoutInvalidationCount += 1
                label._setLayoutNeedUpdate()
                label.invalidateIntrinsicContentSize()
            }
        }
    }
    
    package func _applyDynamicTypeScalingIfNeeded() {
        guard adjustsFontForContentSizeCategory else { return }
        if _unscaledTextForDynamicType == nil, innerText.length > 0 {
            _unscaledTextForDynamicType = innerText.copy() as? NSAttributedString
        }
        guard let source = _unscaledTextForDynamicType, source.length > 0 else { return }
        contentCoordinator.adjustsFontForContentSizeCategory = true
        contentCoordinator.maximumDynamicTypePointSize = maximumDynamicTypePointSize
        contentCoordinator.defaultFont = _font
        let scaled = BSDynamicTypeScaler.scaledAttributedString(
            source,
            traitCollection: traitCollection,
            defaultFont: _font,
            maximumPointSize: maximumDynamicTypePointSize
        )
        innerText = (scaled.mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString(attributedString: scaled)
        _updateOuterTextProperties()
    }
    
    open override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            layer.contentsScale = TextUtilities.resolvedDisplayScale(for: self)
        }
    }
    
    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard #unavailable(iOS 17.0) else { return }
        guard let previous = previousTraitCollection else { return }
        if traitCollection.displayScale != previous.displayScale {
            layer.contentsScale = TextUtilities.resolvedDisplayScale(for: self)
            _setLayoutNeedRedraw()
        }
        if traitCollection.hasDifferentColorAppearance(comparedTo: previous) {
            _redrawRequestCount += 1
            _setLayoutNeedRedraw()
        }
        if adjustsFontForContentSizeCategory && traitCollection.preferredContentSizeCategory != previous.preferredContentSizeCategory {
            _applyDynamicTypeScalingIfNeeded()
            _layoutInvalidationCount += 1
            _setLayoutNeedUpdate()
            invalidateIntrinsicContentSize()
        }
    }

    // MARK: - Override
    
    override public init(frame: CGRect) {
        super.init(frame: CGRect.zero)
        backgroundColor = UIColor.clear
        isOpaque = false
        _initLabel()
        self.frame = frame
    }
    
    deinit {
        TextDebugOption.remove(self)
        longPressTimerStorage.withLockUnchecked { timer in
            timer?.invalidate()
            timer = nil
        }
    }

    /// Prepares the label for reuse in a cell.
    /// Call this method when the label is being reused in a table view or collection view cell.
    open func prepareForReuse() {
        // Cancel any pending async display operations without permanently disabling async display.
        (layer as? TextAsyncLayer)?.cancelAsyncDisplay()
        _clearContents()
        _tiledHost?.clear()
        _recycleAllProviderViews()
        for view in attachmentViews {
            if view.superview == self {
                view.removeFromSuperview()
            }
        }
        for attachmentLayer in attachmentLayers {
            if attachmentLayer.superlayer == self.layer {
                attachmentLayer.removeFromSuperlayer()
            }
        }
        attachmentViews.removeAll()
        attachmentLayers.removeAll()
        _document = nil
        innerLayout = nil
        shrinkInnerLayout = nil
        highlightLayout = nil
        state.layoutNeedUpdate = true
        state.showingHighlight = false
        layer.setNeedsDisplay()
    }
    
    override open class var layerClass: AnyClass {
        return TextAsyncLayer.self
    }
    
    open override var frame: CGRect {
        set {
            let oldSize: CGSize = bounds.size
            super.frame = newValue
            let newSize: CGSize = bounds.size
            if oldSize != newSize {
                innerContainer.size = bounds.size
                if !ignoreCommonProperties {
                    state.layoutNeedUpdate = true
                }
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedRedraw()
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
            if oldSize != newSize {
                innerContainer.size = self.bounds.size
                if !ignoreCommonProperties {
                    state.layoutNeedUpdate = true
                }
                if displaysAsynchronously && clearContentsBeforeAsynchronouslyDisplay {
                    _clearContents()
                }
                _setLayoutNeedRedraw()
            }
        }
        get {
            return super.bounds
        }
    }
    
    override open func sizeThatFits(_ size: CGSize) -> CGSize {
        var size = size
        if ignoreCommonProperties {
            return innerLayout?.textBoundingSize ?? .zero
        }
        
        if !verticalForm && size.width <= 0 {
            size.width = TextContainer.textContainerMaxSize.width
        } else if verticalForm && size.height <= 0 {
            size.height = TextContainer.textContainerMaxSize.height
        }
        
        if (!verticalForm && size.width == bounds.size.width) || (verticalForm && size.height == bounds.size.height) {
            _updateIfNeeded()
            let layout: TextLayout? = innerLayout
            var contains = false
            if layout?.container.maximumNumberOfRows == 0 {
                if layout?.needTruncation == false {
                    contains = true
                }
            } else {
                if layout?.rowCount ?? 0 <= (layout?.container.maximumNumberOfRows ?? 0) {
                    contains = true
                }
            }
            if contains {
                return layout?.textBoundingSize ?? CGSize.zero
            }
        }
        
        if !verticalForm {
            size.height = TextContainer.textContainerMaxSize.height
        } else {
            size.width = TextContainer.textContainerMaxSize.width
        }
        
        let container = innerContainer.copy() as? TextContainer
        container?.size = size
        
        let layout = TextLayout(container: container, text: innerText)
        return layout?.textBoundingSize ?? .zero
    }
    
    override open var accessibilityLabel: String? {
        get {
            if let explicit = super.accessibilityLabel, !explicit.isEmpty {
                return explicit
            }
            if let layoutText = innerLayout?.text, layoutText.length > 0 {
                return layoutText._bs_plainText(for: layoutText._bs_rangeOfAll)
            }
            if innerText.length > 0 {
                return innerText._bs_plainText(for: innerText._bs_rangeOfAll)
            }
            return nil
        }
        set {
            super.accessibilityLabel = newValue
        }
    }
    
    private func _accessibleHighlightTitle(for highlight: TextHighlight, in sourceText: NSAttributedString, range: NSRange) -> String? {
        let raw = (sourceText.string as NSString).substring(with: range)
            .replacingOccurrences(of: "\u{FFFC}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !raw.isEmpty {
            return raw
        }
        if let plain = sourceText._bs_plainText(for: range)?
            .replacingOccurrences(of: "\u{FFFC}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines), !plain.isEmpty {
            return plain
        }
        if let userLabel = highlight.userInfo?["accessibilityLabel"] as? String, !userLabel.isEmpty {
            return userLabel
        }
        var attachmentLabel: String?
        sourceText.enumerateAttribute(NSAttributedString.Key(rawValue: TextAttribute.textAttachmentAttributeName), in: range, options: []) { value, _, stop in
            guard let attachment = value as? TextAttachment else { return }
            if let view = attachment.content as? UIView, let label = view.accessibilityLabel, !label.isEmpty {
                attachmentLabel = label
                stop.pointee = true
            } else if let obj = attachment.content as? NSObject, let label = obj.accessibilityLabel, !label.isEmpty {
                attachmentLabel = label
                stop.pointee = true
            }
        }
        return attachmentLabel
    }
    
    /// Exposes interactive `TextHighlight` and `BSHighlightSpec` ranges as VoiceOver custom actions.
    override open var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
        get {
            let sourceText = innerLayout?.text ?? innerText
            guard sourceText.length > 0 else { return super.accessibilityCustomActions }
            var actions = super.accessibilityCustomActions ?? []
            var specHandledRanges: [NSRange] = []
            let fullRange = NSRange(location: 0, length: sourceText.length)
            if self.onAction != nil {
                sourceText.enumerateAttribute(.bsHighlightSpec, in: fullRange, options: []) { [weak self] value, range, _ in
                    guard let self = self,
                          let spec = value as? BSHighlightSpec else {
                        return
                    }
                    let title: String?
                    if let explicit = spec.accessibilityLabel, !explicit.isEmpty {
                        title = explicit
                    } else {
                        let raw = (sourceText.string as NSString).substring(with: range)
                            .replacingOccurrences(of: "\u{FFFC}", with: "")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        title = raw.isEmpty ? nil : raw
                    }
                    guard let resolvedTitle = title else { return }
                    specHandledRanges.append(range)
                    let custom = UIAccessibilityCustomAction(name: resolvedTitle) { [weak self] _ in
                        guard let self = self else { return false }
                        let rect = self.innerLayout?.rect(for: TextRange.range(with: range)) ?? self.bounds
                        return self._dispatchHighlightAction(trigger: .tap, at: range, rect: rect)
                    }
                    actions.append(custom)
                }
            }
            sourceText.enumerateAttribute(.bsHighlight, in: fullRange, options: []) { [weak self] value, range, _ in
                guard let self = self,
                      let highlight = value as? TextHighlight,
                      let action = highlight.tapAction ?? self.highlightTapAction,
                      !specHandledRanges.contains(where: { NSEqualRanges($0, range) }),
                      let title = self._accessibleHighlightTitle(for: highlight, in: sourceText, range: range) else {
                    return
                }
                let custom = UIAccessibilityCustomAction(name: title) { [weak self] _ in
                    guard let self = self else { return false }
                    let rect = self.innerLayout?.rect(for: TextRange.range(with: range)) ?? self.bounds
                    action(self, sourceText, range, rect)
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
    
    private func _hasInteractiveHighlights(in sourceText: NSAttributedString) -> Bool {
        guard sourceText.length > 0 else { return false }
        var found = false
        let full = NSRange(location: 0, length: sourceText.length)
        sourceText.enumerateAttributes(in: full, options: []) { attrs, _, stop in
            if attrs[.bsHighlightSpec] != nil || attrs[.bsHighlight] != nil {
                found = true
                stop.pointee = true
            }
        }
        return found
    }

    private func _hasAccessibleAttachments(in sourceText: NSAttributedString) -> Bool {
        guard sourceText.length > 0 else { return false }
        var found = false
        let full = NSRange(location: 0, length: sourceText.length)
        sourceText.enumerateAttributes(in: full, options: []) { attrs, _, stop in
            if let spec = attrs[.bsAttachmentSpec] as? BSAttachmentSpec {
                if let backed = spec.backedText?.trimmingCharacters(in: .whitespacesAndNewlines), !backed.isEmpty {
                    found = true
                    stop.pointee = true
                    return
                }
                if case .string(let payloadLabel)? = spec.payload["accessibilityLabel"],
                   !payloadLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    found = true
                    stop.pointee = true
                    return
                }
            }
            if let att = attrs[.bsAttachment] as? TextAttachment {
                if let view = att.content as? UIView, let label = view.accessibilityLabel, !label.isEmpty {
                    found = true
                    stop.pointee = true
                } else if let obj = att.content as? NSObject, let label = obj.accessibilityLabel, !label.isEmpty {
                    found = true
                    stop.pointee = true
                } else if let label = att.userInfo?["accessibilityLabel"] as? String, !label.isEmpty {
                    found = true
                    stop.pointee = true
                }
            }
        }
        return found
    }

    private func _usesSegmentedAccessibilityTree() -> Bool {
        let sourceText = innerLayout?.text ?? innerText
        return BSAccessibilityContainer.shouldUseSegmentedTree(
            mode: accessibilityConfiguration.mode,
            isEditableInput: false,
            hasInteractiveHighlights: _hasInteractiveHighlights(in: sourceText),
            hasAccessibleAttachments: _hasAccessibleAttachments(in: sourceText)
        )
    }

    private func _buildVirtualAccessibilityElements() -> [BSTextVirtualAccessibilityElement] {
        let sourceText = innerLayout?.text ?? innerText
        guard sourceText.length > 0 else { return [] }
        return BSAccessibilityContainer.buildElements(
            container: self,
            sourceText: sourceText,
            snapshot: innerLayout?.snapshot,
            layoutDirection: effectiveUserInterfaceLayoutDirection,
            convertRectFromLayout: { [weak self] rect in
                guard let self = self, self.innerLayout != nil else { return rect }
                return self._convertRect(fromLayout: rect)
            },
            activateHighlight: { [weak self] range, rect in
                guard let self = self else { return false }
                let didDispatch = self._dispatchHighlightAction(trigger: .tap, at: range, rect: rect)
                let legacyHighlight = (range.location < sourceText.length)
                    ? sourceText.attribute(.bsHighlight, at: range.location, effectiveRange: nil) as? TextHighlight
                    : nil
                if let action = legacyHighlight?.tapAction ?? self.highlightTapAction {
                    action(self, sourceText, range, rect)
                    return true
                }
                return didDispatch
            }
        )
    }

    override open var isAccessibilityElement: Bool {
        get {
            return !_usesSegmentedAccessibilityTree()
        }
        set {
            super.isAccessibilityElement = newValue
        }
    }

    /// Exposes semantic plain-text, link, and attachment virtual elements when segmented or automatic mode activates.
    override open var accessibilityElements: [Any]? {
        get {
            guard _usesSegmentedAccessibilityTree() else {
                return super.accessibilityElements
            }
            return _buildVirtualAccessibilityElements()
        }
        set {
            super.accessibilityElements = newValue
        }
    }

    /// Exposes `.link` and attachment `UIAccessibilityCustomRotor` entries for VoiceOver navigation.
    override open var accessibilityCustomRotors: [UIAccessibilityCustomRotor]? {
        get {
            guard _usesSegmentedAccessibilityTree() else {
                return super.accessibilityCustomRotors
            }
            let elements = _buildVirtualAccessibilityElements()
            let built = BSAccessibilityContainer.buildCustomRotors(
                elements: elements,
                enableLinkRotor: accessibilityConfiguration.enableLinkCustomRotor,
                attachmentRotorTitle: accessibilityConfiguration.attachmentRotorTitle
            )
            if built.isEmpty {
                return super.accessibilityCustomRotors
            }
            return (super.accessibilityCustomRotors ?? []) + built
        }
        set {
            super.accessibilityCustomRotors = newValue
        }
    }
    
    // MARK: - NSCoding
    
    override open func encode(with aCoder: NSCoder) {
        super.encode(with: aCoder)
        aCoder.encode(_attributedText, forKey: "attributedText")
        aCoder.encode(innerContainer, forKey: "innerContainer")
    }
    
    public required init?(coder aDecoder: NSCoder) {
        BSTextRenderArchiveBootstrap.ensureRegistered()
        super.init(coder: aDecoder)
        _initLabel()
        
        if let innerContainer = aDecoder.decodeObject(of: TextContainer.self, forKey: "innerContainer") {
            self.innerContainer = innerContainer
        } else {
            self.innerContainer.size = bounds.size
        }
        _updateOuterContainerProperties()
        self.attributedText = aDecoder.decodeObject(of: BSTextCoreArchiverRegistry.allowedClassesSnapshot(), forKey: "attributedText") as? NSAttributedString
        _setLayoutNeedUpdate()
    }
    
    // MARK: - NSSecureCoding
    nonisolated public static var supportsSecureCoding: Bool {
        return true
    }
    
    // MARK: - Touches
    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        _updateIfNeeded()
        let touch = touches.first!
        let point = touch.location(in: self)
        
        highlight = _getHighlight(at: point, range: &highlightRange)
        highlightLayout = nil
        shrinkHighlightLayout = nil
        state.hasTapAction = (textTapAction != nil)
        state.hasLongPressAction = (textLongPressAction != nil)
        
        if (highlight != nil) || (textTapAction != nil) || (textLongPressAction != nil) {
            touchBeganPoint = point
            state.trackingTouch = true
            state.swallowTouch = true
            state.touchMoved = false
            _startLongPressTimer()
            if (highlight != nil) {
                _showHighlight(animated: false)
            }
        } else {
            state.trackingTouch = false
            state.swallowTouch = false
            state.touchMoved = false
        }
        if !state.swallowTouch {
            super.touchesBegan(touches, with: event)
        }
    }
    
    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        _updateIfNeeded()
        
        let touch = touches.first!
        let point = touch.location(in: self)
        
        if state.trackingTouch {
            if !state.touchMoved {
                let moveH = Float(point.x - touchBeganPoint.x)
                let moveV = Float(point.y - touchBeganPoint.y)
                if abs(moveH) > abs(moveV) {
                    if abs(moveH) > kLongPressAllowableMovement {
                        state.touchMoved = true
                    }
                } else {
                    if abs(moveV) > kLongPressAllowableMovement {
                        state.touchMoved = true
                    }
                }
                if state.touchMoved {
                    _endLongPressTimer()
                }
            }
            if state.touchMoved && self.highlight != nil {
                let highlight = _getHighlight(at: point, range: nil)
                if highlight == self.highlight {
                    _showHighlight(animated: fadeOnHighlight)
                } else {
                    _hideHighlight(animated: fadeOnHighlight)
                }
            }
        }
        
        if !state.swallowTouch {
            super.touchesMoved(touches, with: event)
        }
    }
    
    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        _endTrackedTouch(touches.first, wasTouchCancelled: false)
        
        if !state.swallowTouch {
            super.touchesEnded(touches, with: event)
        }
    }
    
    open override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        _endTrackedTouch(touches.first, wasTouchCancelled: true)
        if !state.swallowTouch {
            super.touchesCancelled(touches, with: event)
        }
    }
    
    // MARK: - AutoLayout
    
    override open var intrinsicContentSize: CGSize {
        if preferredMaxLayoutWidth == 0 {
            guard let container = innerContainer.copy() as? TextContainer else {
                return CGSize.zero
            }
            container.size = TextContainer.textContainerMaxSize
            
            guard let layout = TextLayout(container: container, text: innerText) else {
                return CGSize.zero
            }
            return layout.textBoundingSize
        }
        
        var containerSize: CGSize = innerContainer.size
        if !verticalForm {
            containerSize.height = TextContainer.textContainerMaxSize.height
            containerSize.width = preferredMaxLayoutWidth
            if containerSize.width == 0 {
                containerSize.width = bounds.size.width
            }
        } else {
            containerSize.width = TextContainer.textContainerMaxSize.width
            containerSize.height = preferredMaxLayoutWidth
            if containerSize.height == 0 {
                containerSize.height = bounds.size.height
            }
        }
        
        guard let container = innerContainer.copy() as? TextContainer else {
            return CGSize.zero
        }
        container.size = containerSize
        
        guard let layout = TextLayout(container: container, text: innerText) else {
            return CGSize.zero
        }
        return layout.textBoundingSize
    }
    
    // MARK: - TextAsyncLayerDelegate

    private struct AsyncDisplayLayoutState {
        var layout: TextLayout?
        var shrinkLayout: TextLayout?
        var layoutUpdated = false
    }

    public func newAsyncDisplayTask() -> TextAsyncLayerDisplayTask? {
        let renderContext = _currentRenderContext()
        if case .viewportTiled = BSViewportTiledRenderer.resolveMode(for: bounds.size, context: renderContext) {
            _updateIfNeeded()
            (layer as? TextAsyncLayer)?.cancelAsyncDisplay()
            layer.contents = nil
            _renderTiled(context: renderContext)
            return nil
        }
        _tiledHost?.clear()

        // capture current context
        let contentsNeedFade_ = state.contentsNeedFade
        var text_: NSAttributedString = innerText
        var container_: TextContainer? = innerContainer
        let verticalAlignment_: TextVerticalAlignment = textVerticalAlignment
        let debug_: TextDebugOption? = debugOption?.copy() as? TextDebugOption
        let traits_: UITraitCollection = traitCollection

        let layoutNeedUpdate_ = state.layoutNeedUpdate
        let fadeForAsync_: Bool = displaysAsynchronously && fadeOnAsynchronouslyDisplay
        let initialLayout: TextLayout? = (state.showingHighlight && (highlightLayout != nil)) ? _highlightLayout() : _innerLayout()
        let box = OSAllocatedUnfairLock<AsyncDisplayLayoutState>(
            uncheckedState: AsyncDisplayLayoutState(layout: initialLayout)
        )
        if layoutNeedUpdate_ {
            text_ = (text_.copy() as? NSAttributedString) ?? text_
            container_ = container_?.copy() as? TextContainer
        }
        let textBox = OSAllocatedUnfairLock<NSAttributedString>(uncheckedState: text_)

        // create display task
        let task = TextAsyncLayerDisplayTask()

        task.willDisplay = { [weak self] layer in
            layer?.removeAnimation(forKey: "contents")
            guard let self = self else { return }

            // If the attachment is not in new layout, or we don't know the new layout currently,
            // the attachment should be removed.
            let currentLayout = box.withLockUnchecked { $0.layout }
            for view: UIView in self.attachmentViews {
                if layoutNeedUpdate_ || !(currentLayout?.attachmentContentsSet?.contains(view) ?? false) {
                    if view.superview == self {
                        view.removeFromSuperview()
                    }
                }
            }
            for attachmentLayer: CALayer in self.attachmentLayers {
                if layoutNeedUpdate_ || !(currentLayout?.attachmentContentsSet?.contains(attachmentLayer) ?? false) {
                    if attachmentLayer.superlayer == self.layer {
                        attachmentLayer.removeFromSuperlayer()
                    }
                }
            }
            self.attachmentViews.removeAll()
            self.attachmentLayers.removeAll()
        }

        task.display = { context, size, isCancelled in
            if isCancelled() {
                return
            }
            let drawText = textBox.withLockUnchecked { $0 }
            guard drawText.length > 0 else {
                return
            }

            var drawLayout: TextLayout? = box.withLockUnchecked { $0.layout }
            if layoutNeedUpdate_ {
                let newLayout = TextLayout(container: container_, text: drawText)
                let newShrinkLayout = BSLabel._shrinkLayout(with: newLayout)
                if isCancelled() {
                    return
                }
                box.withLockUnchecked { state in
                    state.layout = newLayout
                    state.shrinkLayout = newShrinkLayout
                    state.layoutUpdated = true
                }
                drawLayout = (newShrinkLayout != nil) ? newShrinkLayout : newLayout
            }

            let boundingSize: CGSize = drawLayout?.textBoundingSize ?? .zero
            var point = CGPoint.zero
            if verticalAlignment_ == TextVerticalAlignment.center {
                if let v = drawLayout?.container.isVerticalForm, v {
                    point.x = -(size.width - boundingSize.width) * 0.5
                } else {
                    point.y = (size.height - boundingSize.height) * 0.5
                }
            } else if verticalAlignment_ == TextVerticalAlignment.bottom {
                if let v = drawLayout?.container.isVerticalForm, v {
                    point.x = -(size.width - boundingSize.width)
                } else {
                    point.y = size.height - boundingSize.height
                }
            }
            point = TextUtilities.TextCGPoint(pixelRound: point)
            traits_.performAsCurrent {
                drawLayout?.draw(in: context, size: size, point: point, view: nil, layer: nil, debug: debug_, cancel: isCancelled)
            }
        }

        task.didDisplay = { [weak self] layer, finished in
            let snapshot = box.withLockUnchecked { $0 }
            var drawLayout = snapshot.layout
            if snapshot.layoutUpdated && (snapshot.shrinkLayout != nil) {
                drawLayout = snapshot.shrinkLayout
            }
            if !finished {
                // If the display task is cancelled, we should clear the attachments.
                for a: TextAttachment in drawLayout?.attachments ?? [] {
                    if let contentView = a.content as? UIView {
                        if contentView.superview === layer.delegate {
                            contentView.removeFromSuperview()
                        }
                    } else if let contentLayer = a.content as? CALayer {
                        if contentLayer.superlayer == layer {
                            contentLayer.removeFromSuperlayer()
                        }
                    }
                }
                return
            }
            layer.removeAnimation(forKey: "contents")

            guard let view = self, layer.delegate === view else {
                return
            }
            if view.state.layoutNeedUpdate && snapshot.layoutUpdated {
                view.innerLayout = snapshot.layout
                view.shrinkInnerLayout = snapshot.shrinkLayout
                view.state.layoutNeedUpdate = false
            }

            let size = layer.bounds.size
            let boundingSize: CGSize = drawLayout?.textBoundingSize ?? .zero
            var point = CGPoint.zero
            if verticalAlignment_ == TextVerticalAlignment.center {
                if let v = drawLayout?.container.isVerticalForm, v {
                    point.x = -(size.width - boundingSize.width) * 0.5
                } else {
                    point.y = (size.height - boundingSize.height) * 0.5
                }
            } else if verticalAlignment_ == TextVerticalAlignment.bottom {
                if let v = drawLayout?.container.isVerticalForm, v {
                    point.x = -(size.width - boundingSize.width)
                } else {
                    point.y = size.height - boundingSize.height
                }
            }
            point = TextUtilities.TextCGPoint(pixelRound: point)
            drawLayout?.draw(in: nil, size: size, point: point, view: view, layer: layer, debug: nil, cancel: nil)
            for a in drawLayout?.attachments ?? [] {
                if let contentView = a.content as? UIView {
                    view.attachmentViews.append(contentView)
                } else if let contentLayer = a.content as? CALayer {
                    view.attachmentLayers.append(contentLayer)
                }
            }
            view._syncAttachmentProviderViews(using: drawLayout)
            
            if contentsNeedFade_ {
                let transition = CATransition()
                transition.duration = kHighlightFadeDuration
                transition.timingFunction = CAMediaTimingFunction(name: .easeOut)
                transition.type = .fade
                layer.add(transition, forKey: "contents")
            } else if fadeForAsync_ {
                let transition = CATransition()
                transition.duration = kAsyncFadeDuration
                transition.timingFunction = CAMediaTimingFunction(name: .easeOut)
                transition.type = .fade
                layer.add(transition, forKey: "contents")
            }
        }
        
        return task
    }
}
