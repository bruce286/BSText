//
//  TextAttribute+UIKit.swift
//  BSTextRender
//
//  UIKit-dependent text attribute models and callback types.
//  Core enums, TextAttribute keys, TextBackedString, and TextBinding live in BSTextCore.
//

import BSTextCore
import UIKit
import CoreText
import os

/**
 The tap/long press action callback defined in Text.
 
 @param containerView The text container view (such as Label/TextView).
 @param text          The whole text.
 @param range         The text range in `text` (if no range, the range.location is NSNotFound).
 @param rect          The text frame in `containerView` (if no data, the rect is CGRectNull).
 */
public typealias TextAction = (_ containerView: UIView?, _ text: NSAttributedString?, _ range: NSRange, _ rect: CGRect) -> Void


/**
 TextShadow objects are used by the NSAttributedString class cluster
 as the values for shadow attributes (stored in the attributed string under
 the key named TextShadowAttributeName or TextInnerShadowAttributeName).
 
 It's similar to `NSShadow`, but offers more options.
 */
public final class TextShadow: NSObject, NSCoding, NSCopying, NSSecureCoding, Sendable {

    private struct Storage {
        var color: UIColor?
        var offset: CGSize = .zero
        var radius: CGFloat = 0
        var blendMode: CGBlendMode = .normal
        var subShadow: TextShadow?
    }

    private let storage = OSAllocatedUnfairLock<Storage>(uncheckedState: Storage())

    /*/< shadow color */
    @objc public var color: UIColor? {
        get { storage.withLockUnchecked { $0.color } }
        set { storage.withLockUnchecked { $0.color = newValue } }
    }

    /*/< shadow offset */
    @objc public var offset: CGSize {
        get { storage.withLockUnchecked { $0.offset } }
        set { storage.withLockUnchecked { $0.offset = newValue } }
    }

    /*/< shadow blur radius */
    @objc public var radius: CGFloat {
        get { storage.withLockUnchecked { $0.radius } }
        set { storage.withLockUnchecked { $0.radius = newValue } }
    }

    /*/< shadow blend mode */
    @objc public var blendMode: CGBlendMode {
        get { storage.withLockUnchecked { $0.blendMode } }
        set { storage.withLockUnchecked { $0.blendMode = newValue } }
    }

    ///< a sub shadow which will be added above the parent shadow
    @objc public var subShadow: TextShadow? {
        get { storage.withLockUnchecked { $0.subShadow } }
        set { storage.withLockUnchecked { $0.subShadow = newValue } }
    }

    public override init() {
        super.init()
    }

    @objc public class func shadowWithColor(_ color: UIColor?, offset: CGSize, radius: CGFloat) -> TextShadow {
        let one = TextShadow()
        one.color = color
        one.offset = offset
        one.radius = radius
        return one
    }

    ///< convert NSShadow to TextShadow
    @objc(shadowWithNSShadow:)
    public class func shadow(with nsShadow: NSShadow?) -> TextShadow? {
        guard let nsShadow = nsShadow else {
            return nil
        }
        let shadow = TextShadow()
        shadow.offset = nsShadow.shadowOffset
        shadow.radius = nsShadow.shadowBlurRadius
        if let color = nsShadow.shadowColor {
            if let uiColor = color as? UIColor {
                shadow.color = uiColor
            } else if CFGetTypeID(color as CFTypeRef) == CGColor.typeID {
                shadow.color = UIColor(cgColor: color as! CGColor)
            }
        }
        return shadow
    }

    ///< convert TextShadow to NSShadow
    @objc public func nsShadow() -> NSShadow? {
        let s = storage.withLockUnchecked { $0 }
        let shadow = NSShadow()
        shadow.shadowOffset = s.offset
        shadow.shadowBlurRadius = s.radius
        shadow.shadowColor = s.color
        return shadow
    }

    // MARK: - NSCoding
    public func encode(with aCoder: NSCoder) {
        let s = storage.withLockUnchecked { $0 }
        aCoder.encode(s.color, forKey: "color")
        aCoder.encode(Float(s.radius), forKey: "radius")
        aCoder.encode(s.offset, forKey: "offset")
        aCoder.encode(Int(s.blendMode.rawValue), forKey: "blendMode")
        aCoder.encode(s.subShadow, forKey: "subShadow")
    }

    required public init?(coder aDecoder: NSCoder) {
        super.init()
        var s = Storage()
        s.color = aDecoder.decodeObject(of: UIColor.self, forKey: "color")
        s.radius = CGFloat(aDecoder.decodeFloat(forKey: "radius"))
        s.offset = aDecoder.decodeCGSize(forKey: "offset")
        if aDecoder.containsValue(forKey: "blendMode"),
           let mode = CGBlendMode(rawValue: Int32(truncatingIfNeeded: aDecoder.decodeInteger(forKey: "blendMode"))) {
            s.blendMode = mode
        }
        s.subShadow = aDecoder.decodeObject(of: TextShadow.self, forKey: "subShadow")
        storage.withLockUnchecked { $0 = s }
    }

    // MARK: - NSCopying
    public func copy(with zone: NSZone? = nil) -> Any {
        let s = storage.withLockUnchecked { $0 }
        let one = TextShadow()
        let copied = Storage(
            color: s.color,
            offset: s.offset,
            radius: s.radius,
            blendMode: s.blendMode,
            subShadow: s.subShadow?.copy(with: zone) as? TextShadow
        )
        one.storage.withLockUnchecked { $0 = copied }
        return one
    }

    // MARK: - NSSecureCoding
    public static var supportsSecureCoding: Bool {
        return true
    }

    // MARK: - Equality
    public override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? TextShadow else { return false }
        if self === other { return true }
        let lhs = storage.withLockUnchecked { $0 }
        let rhs = other.storage.withLockUnchecked { $0 }
        return lhs.color == rhs.color &&
            lhs.offset == rhs.offset &&
            lhs.radius == rhs.radius &&
            lhs.blendMode == rhs.blendMode &&
            lhs.subShadow == rhs.subShadow
    }

    public override var hash: Int {
        let s = storage.withLockUnchecked { $0 }
        var hasher = Hasher()
        hasher.combine(s.color)
        hasher.combine(s.offset.width)
        hasher.combine(s.offset.height)
        hasher.combine(s.radius)
        hasher.combine(s.blendMode.rawValue)
        hasher.combine(s.subShadow)
        return hasher.finalize()
    }
}

/**
 TextDecorationLine objects are used by the NSAttributedString class cluster
 as the values for decoration line attributes (stored in the attributed string under
 the key named TextUnderlineAttributeName or TextStrikethroughAttributeName).
 
 When it's used as underline, the line is drawn below text glyphs;
 when it's used as strikethrough, the line is drawn above text glyphs.
 */
public final class TextDecoration: NSObject, NSCoding, NSCopying, NSSecureCoding, Sendable {

    private struct Storage {
        var styleRawValue: Int = TextLineStyle.single.rawValue
        var width: NSNumber?
        var color: UIColor?
        var shadow: TextShadow?
    }

    private let storage = OSAllocatedUnfairLock<Storage>(uncheckedState: Storage())

    /// Raw bitmask combining base line style (0xFF) and dash pattern (0xF00).
    public var styleRawValue: Int {
        get { storage.withLockUnchecked { $0.styleRawValue } }
        set { storage.withLockUnchecked { $0.styleRawValue = newValue } }
    }

    /*/< line style (for ObjC compatibility; prefer `styleOptions` in Swift for combined patterns) */
    @objc public var style: TextLineStyle {
        get {
            let raw = styleRawValue
            return TextLineStyle(rawValue: raw) ?? TextLineStyle(rawValue: raw & 0xff) ?? .none
        }
        set {
            storage.withLockUnchecked { s in
                if (newValue.rawValue & 0xf00) == 0 && newValue != .none {
                    s.styleRawValue = (s.styleRawValue & 0xf00) | (newValue.rawValue & 0xff)
                } else {
                    s.styleRawValue = newValue.rawValue
                }
            }
        }
    }

    /// Composable line style flags preserving both base style and pattern bits.
    public var styleOptions: BSTextLineStyleOptions {
        get { BSTextLineStyleOptions(rawValue: styleRawValue) }
        set { styleRawValue = newValue.rawValue }
    }

    /*/< line width (nil means automatic width) */
    @objc public var width: NSNumber? {
        get { storage.withLockUnchecked { $0.width } }
        set { storage.withLockUnchecked { $0.width = newValue } }
    }

    /*/< line color (nil means automatic color) */
    @objc public var color: UIColor? {
        get { storage.withLockUnchecked { $0.color } }
        set { storage.withLockUnchecked { $0.color = newValue } }
    }

    ///< line shadow
    @objc public var shadow: TextShadow? {
        get { storage.withLockUnchecked { $0.shadow } }
        set { storage.withLockUnchecked { $0.shadow = newValue } }
    }

    @objc(decorationWithStyle:)
    public class func decoration(with style: TextLineStyle) -> TextDecoration {
        let one = TextDecoration()
        one.style = style
        return one
    }

    @objc(decorationWithStyle:width:color:)
    public class func decoration(with style: TextLineStyle, width: NSNumber?, color: UIColor?) -> TextDecoration {
        let one = TextDecoration()
        one.style = style
        one.width = width
        one.color = color
        return one
    }

    public override init() {
        super.init()
    }

    // MARK: - NSCoding
    public func encode(with aCoder: NSCoder) {
        let s = storage.withLockUnchecked { $0 }
        aCoder.encode(s.styleRawValue, forKey: "style")
        aCoder.encode(s.width, forKey: "width")
        aCoder.encode(s.color, forKey: "color")
        aCoder.encode(s.shadow, forKey: "shadow")
    }

    public required init?(coder aDecoder: NSCoder) {
        super.init()
        var s = Storage()
        s.styleRawValue = aDecoder.decodeInteger(forKey: "style")
        s.width = aDecoder.decodeObject(of: NSNumber.self, forKey: "width")
        s.color = aDecoder.decodeObject(of: UIColor.self, forKey: "color")
        s.shadow = aDecoder.decodeObject(of: TextShadow.self, forKey: "shadow")
        storage.withLockUnchecked { $0 = s }
    }

    // MARK: - NSCopying
    public func copy(with zone: NSZone? = nil) -> Any {
        let s = storage.withLockUnchecked { $0 }
        let one = TextDecoration()
        let copied = Storage(
            styleRawValue: s.styleRawValue,
            width: s.width,
            color: s.color,
            shadow: s.shadow?.copy(with: zone) as? TextShadow
        )
        one.storage.withLockUnchecked { $0 = copied }
        return one
    }

    // MARK: - NSSecureCoding
    public static var supportsSecureCoding: Bool {
        return true
    }

    // MARK: - Equality
    public override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? TextDecoration else { return false }
        if self === other { return true }
        let lhs = storage.withLockUnchecked { $0 }
        let rhs = other.storage.withLockUnchecked { $0 }
        return lhs.styleRawValue == rhs.styleRawValue &&
            lhs.width == rhs.width &&
            lhs.color == rhs.color &&
            lhs.shadow == rhs.shadow
    }

    public override var hash: Int {
        let s = storage.withLockUnchecked { $0 }
        var hasher = Hasher()
        hasher.combine(s.styleRawValue)
        hasher.combine(s.width)
        hasher.combine(s.color)
        hasher.combine(s.shadow)
        return hasher.finalize()
    }
}


/**
 TextBorder objects are used by the NSAttributedString class cluster
 as the values for border attributes (stored in the attributed string under
 the key named TextBorderAttributeName or TextBackgroundBorderAttributeName).
 
 It can be used to draw a border around a range of text, or draw a background
 to a range of text.
 
 Example:
 ╭──────╮
 │ Text │
 ╰──────╯
 */
public final class TextBorder: NSObject, NSCoding, NSCopying, NSSecureCoding, Sendable {

    private struct Storage {
        var lineStyleRawValue: Int = TextLineStyle.single.rawValue
        var strokeWidth: CGFloat = 0
        var strokeColor: UIColor?
        var lineJoin: CGLineJoin = .miter
        var insets: UIEdgeInsets = .zero
        var cornerRadius: CGFloat = 0
        var shadow: TextShadow?
        var fillColor: UIColor?
    }

    private let storage = OSAllocatedUnfairLock<Storage>(uncheckedState: Storage())

    /// Raw bitmask combining base line style (0xFF) and dash pattern (0xF00).
    public var lineStyleRawValue: Int {
        get { storage.withLockUnchecked { $0.lineStyleRawValue } }
        set { storage.withLockUnchecked { $0.lineStyleRawValue = newValue } }
    }

    /*/< border line style (for ObjC compatibility; prefer `lineStyleOptions` in Swift for combined patterns) */
    @objc public var lineStyle: TextLineStyle {
        get {
            let raw = lineStyleRawValue
            return TextLineStyle(rawValue: raw) ?? TextLineStyle(rawValue: raw & 0xff) ?? .single
        }
        set {
            storage.withLockUnchecked { s in
                if (newValue.rawValue & 0xf00) == 0 && newValue != .none {
                    s.lineStyleRawValue = (s.lineStyleRawValue & 0xf00) | (newValue.rawValue & 0xff)
                } else {
                    s.lineStyleRawValue = newValue.rawValue
                }
            }
        }
    }

    /// Composable border line style flags preserving both base style and pattern bits.
    public var lineStyleOptions: BSTextLineStyleOptions {
        get { BSTextLineStyleOptions(rawValue: lineStyleRawValue) }
        set { lineStyleRawValue = newValue.rawValue }
    }

    /*/< border line width */
    @objc public var strokeWidth: CGFloat {
        get { storage.withLockUnchecked { $0.strokeWidth } }
        set { storage.withLockUnchecked { $0.strokeWidth = newValue } }
    }

    /*/< border line color */
    @objc public var strokeColor: UIColor? {
        get { storage.withLockUnchecked { $0.strokeColor } }
        set { storage.withLockUnchecked { $0.strokeColor = newValue } }
    }

    /*/< border line join : CGLineJoin */
    @objc public var lineJoin: CGLineJoin {
        get { storage.withLockUnchecked { $0.lineJoin } }
        set { storage.withLockUnchecked { $0.lineJoin = newValue } }
    }

    /*/< border insets for text bounds */
    @objc public var insets: UIEdgeInsets {
        get { storage.withLockUnchecked { $0.insets } }
        set { storage.withLockUnchecked { $0.insets = newValue } }
    }

    /*/< border corder radius */
    @objc public var cornerRadius: CGFloat {
        get { storage.withLockUnchecked { $0.cornerRadius } }
        set { storage.withLockUnchecked { $0.cornerRadius = newValue } }
    }

    /*/< border shadow */
    @objc public var shadow: TextShadow? {
        get { storage.withLockUnchecked { $0.shadow } }
        set { storage.withLockUnchecked { $0.shadow = newValue } }
    }

    ///< inner fill color
    @objc public var fillColor: UIColor? {
        get { storage.withLockUnchecked { $0.fillColor } }
        set { storage.withLockUnchecked { $0.fillColor = newValue } }
    }

    @objc(borderWithLineStyle:lineWidth:strokeColor:)
    public class func border(with lineStyle: TextLineStyle, lineWidth: CGFloat, strokeColor: UIColor?) -> TextBorder {
        let one = TextBorder()
        one.lineStyle = lineStyle
        one.strokeWidth = lineWidth
        one.strokeColor = strokeColor
        return one
    }

    @objc(borderWithFillColor:cornerRadius:)
    public class func border(with fillColor: UIColor?, cornerRadius: CGFloat) -> TextBorder {
        let one = TextBorder()
        one.fillColor = fillColor
        one.cornerRadius = cornerRadius
        one.insets = UIEdgeInsets(top: -2, left: 0, bottom: 0, right: -2)
        return one
    }

    override public init() {
        super.init()
    }

    // MARK: - NSSecureCoding
    public static var supportsSecureCoding: Bool {
        return true
    }

    // MARK: - NSCoding
    public func encode(with aCoder: NSCoder) {
        let s = storage.withLockUnchecked { $0 }
        aCoder.encode(s.lineStyleRawValue, forKey: "lineStyle")
        aCoder.encode(Float(s.strokeWidth), forKey: "strokeWidth")
        aCoder.encode(s.strokeColor, forKey: "strokeColor")
        aCoder.encode(s.lineJoin.rawValue, forKey: "lineJoin")
        aCoder.encode(s.insets, forKey: "insets")
        aCoder.encode(Float(s.cornerRadius), forKey: "cornerRadius")
        aCoder.encode(s.shadow, forKey: "shadow")
        aCoder.encode(s.fillColor, forKey: "fillColor")
    }

    public required init?(coder aDecoder: NSCoder) {
        super.init()
        var s = Storage()
        s.lineStyleRawValue = aDecoder.decodeInteger(forKey: "lineStyle")
        s.strokeWidth = CGFloat(aDecoder.decodeFloat(forKey: "strokeWidth"))
        s.strokeColor = aDecoder.decodeObject(of: UIColor.self, forKey: "strokeColor")
        s.lineJoin = CGLineJoin(rawValue: aDecoder.decodeInt32(forKey: "lineJoin")) ?? .miter
        s.insets = aDecoder.decodeUIEdgeInsets(forKey: "insets")
        s.cornerRadius = CGFloat(aDecoder.decodeFloat(forKey: "cornerRadius"))
        s.shadow = aDecoder.decodeObject(of: TextShadow.self, forKey: "shadow")
        s.fillColor = aDecoder.decodeObject(of: UIColor.self, forKey: "fillColor")
        storage.withLockUnchecked { $0 = s }
    }

    // MARK: - NSCopying
    public func copy(with zone: NSZone? = nil) -> Any {
        let s = storage.withLockUnchecked { $0 }
        let one = TextBorder()
        let copied = Storage(
            lineStyleRawValue: s.lineStyleRawValue,
            strokeWidth: s.strokeWidth,
            strokeColor: s.strokeColor,
            lineJoin: s.lineJoin,
            insets: s.insets,
            cornerRadius: s.cornerRadius,
            shadow: s.shadow?.copy(with: zone) as? TextShadow,
            fillColor: s.fillColor
        )
        one.storage.withLockUnchecked { $0 = copied }
        return one
    }

    // MARK: - Equality
    public override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? TextBorder else { return false }
        if self === other { return true }
        let lhs = storage.withLockUnchecked { $0 }
        let rhs = other.storage.withLockUnchecked { $0 }
        return lhs.lineStyleRawValue == rhs.lineStyleRawValue &&
            lhs.strokeWidth == rhs.strokeWidth &&
            lhs.strokeColor == rhs.strokeColor &&
            lhs.lineJoin == rhs.lineJoin &&
            lhs.insets == rhs.insets &&
            lhs.cornerRadius == rhs.cornerRadius &&
            lhs.shadow == rhs.shadow &&
            lhs.fillColor == rhs.fillColor
    }

    public override var hash: Int {
        let s = storage.withLockUnchecked { $0 }
        var hasher = Hasher()
        hasher.combine(s.lineStyleRawValue)
        hasher.combine(s.strokeWidth)
        hasher.combine(s.strokeColor)
        hasher.combine(s.lineJoin.rawValue)
        hasher.combine(s.insets.top)
        hasher.combine(s.insets.left)
        hasher.combine(s.insets.bottom)
        hasher.combine(s.insets.right)
        hasher.combine(s.cornerRadius)
        hasher.combine(s.shadow)
        hasher.combine(s.fillColor)
        return hasher.finalize()
    }
}

/**
 TextAttachment objects are used by the NSAttributedString class cluster
 as the values for attachment attributes (stored in the attributed string under
 the key named TextAttachmentAttributeName).
 
 When display an attributed string which contains `TextAttachment` object,
 the content will be placed in text metric. If the content is `UIImage`,
 then it will be drawn to CGContext; if the content is `UIView` or `CALayer`,
 then it will be added to the text container's view or layer.
 */
public final class TextAttachment: NSObject, NSCoding, NSCopying, NSSecureCoding, Sendable {

    private struct Storage {
        var content: Any?
        var contentMode: UIView.ContentMode = .scaleToFill
        var contentInsets: UIEdgeInsets = .zero
        var userInfo: NSDictionary?
    }

    private let storage = OSAllocatedUnfairLock<Storage>(uncheckedState: Storage())

    /*/< Supported type: UIImage, UIView, CALayer */
    @objc public var content: Any? {
        get { storage.withLockUnchecked { $0.content } }
        set { storage.withLockUnchecked { $0.content = newValue } }
    }

    /*/< Content display mode. */
    @objc public var contentMode: UIView.ContentMode {
        get { storage.withLockUnchecked { $0.contentMode } }
        set { storage.withLockUnchecked { $0.contentMode = newValue } }
    }

    /*/< The insets when drawing content. */
    @objc public var contentInsets: UIEdgeInsets {
        get { storage.withLockUnchecked { $0.contentInsets } }
        set { storage.withLockUnchecked { $0.contentInsets = newValue } }
    }

    ///< The user information dictionary.
    @objc public var userInfo: NSDictionary? {
        get { storage.withLockUnchecked { $0.userInfo } }
        set { storage.withLockUnchecked { $0.userInfo = newValue } }
    }

    public override init() {
        super.init()
    }

    @objc public class func attachmentWithContent(content: Any?) -> TextAttachment {
        let one = TextAttachment()
        one.content = content
        return one
    }

    // MARK: - NSCoding
    public func encode(with aCoder: NSCoder) {
        let s = storage.withLockUnchecked { $0 }
        if aCoder.requiresSecureCoding {
            if let obj = s.content,
               let secure = obj as? NSSecureCoding,
               type(of: secure).supportsSecureCoding {
                aCoder.encode(secure, forKey: "content")
            }
        } else {
            aCoder.encode(s.content, forKey: "content")
        }
        aCoder.encode(s.contentMode.rawValue, forKey: "contentMode")
        aCoder.encode(s.contentInsets, forKey: "contentInsets")
        aCoder.encode(s.userInfo, forKey: "userInfo")
    }

    required public init?(coder aDecoder: NSCoder) {
        super.init()
        BSTextRenderArchiveBootstrap.ensureRegistered()
        let allowed = BSTextCoreArchiverRegistry.allowedClassesSnapshot()
        var s = Storage()
        s.content = aDecoder.decodeObject(of: allowed, forKey: "content")
        if aDecoder.containsValue(forKey: "contentMode"),
           let mode = UIView.ContentMode(rawValue: aDecoder.decodeInteger(forKey: "contentMode")) {
            s.contentMode = mode
        }
        s.contentInsets = aDecoder.decodeUIEdgeInsets(forKey: "contentInsets")
        s.userInfo = aDecoder.decodeObject(of: allowed, forKey: "userInfo") as? NSDictionary
        storage.withLockUnchecked { $0 = s }
    }

    // MARK: - NSCopying
    public func copy(with zone: NSZone? = nil) -> Any {
        let s = storage.withLockUnchecked { $0 }
        let one = TextAttachment()
        let copiedContent: Any?
        if let c = (s.content as? NSObject), c.responds(to: #selector(NSObject.copy)) {
            copiedContent = c.copy()
        } else {
            copiedContent = s.content
        }
        let copied = Storage(
            content: copiedContent,
            contentMode: s.contentMode,
            contentInsets: s.contentInsets,
            userInfo: s.userInfo?.copy() as? NSDictionary
        )
        one.storage.withLockUnchecked { $0 = copied }
        return one
    }

    // MARK: - NSSecureCoding
    @objc public static var supportsSecureCoding: Bool {
        return true
    }
}

/**
 TextHighlight objects are used by the NSAttributedString class cluster
 as the values for touchable highlight attributes (stored in the attributed string
 under the key named TextHighlightAttributeName).
 
 When display an attributed string in `Label` or `TextView`, the range of
 highlight text can be toucheds down by users. If a range of text is turned into
 highlighted state, the `attributes` in `TextHighlight` will be used to modify
 (set or remove) the original attributes in the range for display.
 */
public final class TextHighlight: NSObject, NSCoding, NSCopying, NSSecureCoding, Sendable {

    private struct Storage {
        var attributes = [NSAttributedString.Key: Any]()
        var userInfo: NSDictionary?
        var tapAction: TextAction?
        var longPressAction: TextAction?
    }

    private let storage = OSAllocatedUnfairLock<Storage>(uncheckedState: Storage())

    /**
     Attributes that you can apply to text in an attributed string when highlight.
     Key:   Same as CoreText/Text Attribute Name.
     Value: Modify attribute value when highlight (nil for remove attribute).
     */
    @objc public internal(set) var attributes: [NSAttributedString.Key: Any] {
        get { storage.withLockUnchecked { $0.attributes } }
        set { storage.withLockUnchecked { $0.attributes = newValue } }
    }

    /**
     The user information dictionary, default is nil.
     */
    @objc public var userInfo: NSDictionary? {
        get { storage.withLockUnchecked { $0.userInfo } }
        set { storage.withLockUnchecked { $0.userInfo = newValue } }
    }

    /**
     Tap action when user tap the highlight, default is nil.
     If the value is nil, TextView or Label will ask it's delegate to handle the tap action.
     */
    @objc public var tapAction: TextAction? {
        get { storage.withLockUnchecked { $0.tapAction } }
        set { storage.withLockUnchecked { $0.tapAction = newValue } }
    }

    /**
     Long press action when user long press the highlight, default is nil.
     If the value is nil, TextView or Label will ask it's delegate to handle the long press action.
     */
    @objc public var longPressAction: TextAction? {
        get { storage.withLockUnchecked { $0.longPressAction } }
        set { storage.withLockUnchecked { $0.longPressAction = newValue } }
    }

    /**
     Creates a highlight object with specified attributes.
     
     @param attributes The attributes which will replace original attributes when highlight,
     If the value is NSNull, it will removed when highlight.
     */
    @objc(highlightWithAttributes:)
    public class func highlight(with attributes: [NSAttributedString.Key: Any]?) -> TextHighlight {
        let one = TextHighlight()
        if let attr = attributes {
            one.attributes = attr
        }
        return one
    }

    /**
     Convenience methods to create a default highlight with the specifeid background color.
     
     @param backgroundColor The background border color.
     */
    @objc(highlightWithBackgroundColor:)
    public class func highlight(with backgroundColor: UIColor?) -> TextHighlight {
        let highlightBorder = TextBorder()
        highlightBorder.insets = UIEdgeInsets(top: -2, left: -1, bottom: -2, right: -1)
        highlightBorder.cornerRadius = 3
        highlightBorder.fillColor = backgroundColor
        let one = TextHighlight()
        one.backgroundBorder = highlightBorder
        return one
    }

    override public init() {
        super.init()
    }

    public convenience init(attributes: [NSAttributedString.Key: Any]?) {
        self.init()
        if let attr = attributes {
            self.attributes = attr
        }
    }

    // MARK: - NSCoding
    public func encode(with aCoder: NSCoder) {
        let s = storage.withLockUnchecked { $0 }
        let data = TextArchiver.archivedData(withRootObject: s.attributes)
        aCoder.encode(data, forKey: "attributes")
        aCoder.encode(s.userInfo, forKey: "userInfo")
    }

    required public init?(coder aDecoder: NSCoder) {
        super.init()
        BSTextRenderArchiveBootstrap.ensureRegistered()
        let allowed = BSTextCoreArchiverRegistry.allowedClassesSnapshot()
        var s = Storage()
        if let data = aDecoder.decodeObject(of: NSData.self, forKey: "attributes") as Data?,
           let attr = TextUnarchiver.unarchiveObject(with: data) as? [NSAttributedString.Key: Any] {
            s.attributes = attr
        }
        s.userInfo = aDecoder.decodeObject(of: allowed, forKey: "userInfo") as? NSDictionary
        storage.withLockUnchecked { $0 = s }
    }

    // MARK: - NSCopying
    public func copy(with zone: NSZone? = nil) -> Any {
        let s = storage.withLockUnchecked { $0 }
        let one = TextHighlight()
        var copiedAttributes = [NSAttributedString.Key: Any](minimumCapacity: s.attributes.count)
        for (key, value) in s.attributes {
            if let copyable = value as? NSCopying {
                copiedAttributes[key] = copyable.copy(with: zone)
            } else {
                copiedAttributes[key] = value
            }
        }
        let copied = Storage(
            attributes: copiedAttributes,
            userInfo: s.userInfo?.copy(with: zone) as? NSDictionary,
            tapAction: s.tapAction,
            longPressAction: s.longPressAction
        )
        one.storage.withLockUnchecked { $0 = copied }
        return one
    }

    // MARK: - NSSecureCoding
    @objc public static var supportsSecureCoding: Bool {
        return true
    }

    // MARK: - Convenience methods below to set the `attributes`.

    @objc public func setTextAttribute(_ attribute: String, value: Any?) {
        storage.withLockUnchecked { $0.attributes[NSAttributedString.Key(rawValue: attribute)] = value }
    }

    @objc public var font: UIFont? {
        set(font) {
            storage.withLockUnchecked { s in
                if let f = font {
                    let ctFont = CTFontCreateWithName(f.fontName as CFString, f.pointSize, nil)
                    s.attributes[NSAttributedString.Key(rawValue: kCTFontAttributeName as String)] = ctFont
                } else {
                    s.attributes[NSAttributedString.Key(rawValue: kCTFontAttributeName as String)] = nil
                }
            }
        }
        get {
            storage.withLockUnchecked { $0.attributes[NSAttributedString.Key(rawValue: kCTFontAttributeName as String)] as? UIFont }
        }
    }

    @objc public var color: UIColor? {
        set(color) {
            storage.withLockUnchecked { s in
                s.attributes[NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String)] = color?.cgColor
                s.attributes[NSAttributedString.Key.foregroundColor] = color
            }
        }
        get {
            storage.withLockUnchecked { $0.attributes[NSAttributedString.Key.foregroundColor] as? UIColor }
        }
    }

    @objc public var strokeWidth: NSNumber? {
        set(width) {
            storage.withLockUnchecked { $0.attributes[NSAttributedString.Key(rawValue: kCTStrokeWidthAttributeName as String)] = width }
        }
        get {
            storage.withLockUnchecked { $0.attributes[NSAttributedString.Key(rawValue: kCTStrokeWidthAttributeName as String)] as? NSNumber }
        }
    }

    @objc public var strokeColor: UIColor? {
        set(color) {
            storage.withLockUnchecked { s in
                s.attributes[NSAttributedString.Key(rawValue: kCTStrokeColorAttributeName as String)] = color?.cgColor
                s.attributes[NSAttributedString.Key.strokeColor] = color
            }
        }
        get {
            storage.withLockUnchecked { $0.attributes[NSAttributedString.Key.strokeColor] as? UIColor }
        }
    }

    @objc public var shadow: TextShadow? {
        set(shadow) {
            setTextAttribute(TextAttribute.textShadowAttributeName, value: shadow)
        }
        get {
            storage.withLockUnchecked { $0.attributes[NSAttributedString.Key(rawValue: TextAttribute.textShadowAttributeName)] as? TextShadow }
        }
    }

    @objc public var innerShadow: TextShadow? {
        set(shadow) {
            setTextAttribute(TextAttribute.textInnerShadowAttributeName, value: shadow)
        }
        get {
            storage.withLockUnchecked { $0.attributes[NSAttributedString.Key(rawValue: TextAttribute.textInnerShadowAttributeName)] as? TextShadow }
        }
    }

    @objc public var underline: TextDecoration? {
        set(underline) {
            setTextAttribute(TextAttribute.textUnderlineAttributeName, value: underline)
        }
        get {
            storage.withLockUnchecked { $0.attributes[NSAttributedString.Key(rawValue: TextAttribute.textUnderlineAttributeName)] as? TextDecoration }
        }
    }

    @objc public var strikethrough: TextDecoration? {
        set(strikethrough) {
            setTextAttribute(TextAttribute.textStrikethroughAttributeName, value: strikethrough)
        }
        get {
            storage.withLockUnchecked { $0.attributes[NSAttributedString.Key(rawValue: TextAttribute.textStrikethroughAttributeName)] as? TextDecoration }
        }
    }

    @objc public var backgroundBorder: TextBorder? {
        set(border) {
            setTextAttribute(TextAttribute.textBackgroundBorderAttributeName, value: border)
        }
        get {
            storage.withLockUnchecked { $0.attributes[NSAttributedString.Key(rawValue: TextAttribute.textBackgroundBorderAttributeName)] as? TextBorder }
        }
    }

    @objc public var border: TextBorder? {
        set(border) {
            setTextAttribute(TextAttribute.textBorderAttributeName, value: border)
        }
        get {
            storage.withLockUnchecked { $0.attributes[NSAttributedString.Key(rawValue: TextAttribute.textBorderAttributeName)] as? TextBorder }
        }
    }

    @objc public var attachment: TextAttachment? {
        set(attachment) {
            setTextAttribute(TextAttribute.textAttachmentAttributeName, value: attachment)
        }
        get {
            storage.withLockUnchecked { $0.attributes[NSAttributedString.Key(rawValue: TextAttribute.textAttachmentAttributeName)] as? TextAttachment }
        }
    }
}
