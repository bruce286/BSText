//
//  BSTextCoreAttributes.swift
//  BSTextCore
//
//  Platform-independent attribute enums, constants, and core NSCoding models (zero UIKit dependency).
//

import Foundation
import CoreText
import os

// MARK: - Enum Define

/// The attribute type.
@objc public enum TextAttributeType: Int, Sendable {
    case none = 0
    /// UIKit attributes, such as UILabel/UITextField/drawInRect.
    case uiKit = 1
    /// CoreText attributes, used by CoreText.
    case coreText = 2
    /// UIKit + CoreText attributes.
    case uiKitAndCoreText = 3
    /// Text attributes, used by BSText.
    case bsText = 4
    /// UIKit + BSText attributes.
    case uiKitAndBSText = 5
    /// CoreText + BSText attributes.
    case coreTextAndBSText = 6
    /// UIKit + CoreText + BSText attributes.
    case all = 7
}

/// Line style in Text (similar to NSUnderlineStyle).
@objc public enum TextLineStyle: Int, Sendable {
    // basic style (bitmask: 0xFF)
    case none = 0x00
    case single = 0x01
    case thick = 0x02
    case double = 0x09

    // style pattern (bitmask: 0xF00)
    case patternDot = 0x100
    case patternDash = 0x200
    case patternDashDot = 0x300
    case patternDashDotDot = 0x400
    case patternCircleDot = 0x900
}

/// Text vertical alignment.
@objc public enum TextVerticalAlignment: Int, Sendable {
    case top = 0
    case center = 1
    case bottom = 2
}

/// Direction flags defined in Text.
@objc public enum TextDirection: Int, Sendable {
    case none = 0
    case top = 1
    case right = 2
    case bottom = 4
    case left = 8
}

/// Truncation type requested from the layout engine.
@objc public enum TextTruncationType: Int, Sendable {
    case none = 0
    case start = 1
    case end = 2
    case middle = 3
}

// MARK: - Attribute Name Constants

public final class TextAttribute: NSObject, Sendable {
    /// Original plain text backed behind a replacement (such as an attachment).
    @objc public static let textBackedStringAttributeName = "TextBackedString"
    /// Binds a range of text together as a single editing unit.
    @objc public static let textBindingAttributeName = "TextBinding"
    /// Shadow drawn below glyphs.
    @objc public static let textShadowAttributeName = "TextShadow"
    /// Inner shadow drawn above glyphs.
    @objc public static let textInnerShadowAttributeName = "TextInnerShadow"
    /// Underline decoration drawn below glyphs.
    @objc public static let textUnderlineAttributeName = "TextUnderline"
    /// Strikethrough decoration drawn above glyphs.
    @objc public static let textStrikethroughAttributeName = "TextStrikethrough"
    /// Border drawn above glyphs.
    @objc public static let textBorderAttributeName = "TextBorder"
    /// Background border drawn below glyphs.
    @objc public static let textBackgroundBorderAttributeName = "TextBackgroundBorder"
    /// Block border drawn behind one or more lines.
    @objc public static let textBlockBorderAttributeName = "TextBlockBorder"
    /// Inline text attachment (used with `CTRunDelegate`).
    @objc public static let textAttachmentAttributeName = "TextAttachment"
    /// Touchable highlight state for a text range.
    @objc public static let textHighlightAttributeName = "TextHighlight"
    /// Per-glyph `CGAffineTransform` stored in `NSValue`.
    @objc public static let textGlyphTransformAttributeName = "TextGlyphTransform"

    /// Object replacement character (U+FFFC), used for text attachment.
    @objc public static let textAttachmentToken = "\u{FFFC}"
    /// Horizontal ellipsis (U+2026), used for text truncation.
    @objc public static let textTruncationToken = "\u{2026}"

    private static let kTextAttributeTypeDic: [String: Int] = {
        let all = TextAttributeType.all.rawValue
        let coreTextBSText = TextAttributeType.coreTextAndBSText.rawValue
        let uiKitBSText = TextAttributeType.uiKitAndBSText.rawValue
        let uiKitCoreText = TextAttributeType.uiKitAndCoreText.rawValue
        let uiKit = TextAttributeType.uiKit.rawValue
        let coreText = TextAttributeType.coreText.rawValue
        let bsText = TextAttributeType.bsText.rawValue

        var dic: [String: Int] = [:]
        // Exact raw string values matching UIKit NSAttributedString.Key constants without importing UIKit.
        dic["NSFont"] = all
        dic["NSKern"] = all
        dic["NSColor"] = uiKit
        dic[kCTForegroundColorAttributeName as String] = coreText
        dic[kCTForegroundColorFromContextAttributeName as String] = coreText
        dic["NSBackgroundColor"] = uiKit
        dic["NSStrokeWidth"] = all
        dic["NSStrokeColor"] = uiKit
        dic[kCTStrokeColorAttributeName as String] = coreTextBSText
        dic["NSShadow"] = uiKitBSText
        dic["NSStrikethrough"] = uiKit
        dic["NSUnderline"] = uiKitCoreText
        dic[kCTUnderlineColorAttributeName as String] = coreText
        dic["NSLigature"] = all
        dic[kCTSuperscriptAttributeName as String] = uiKit
        dic["CTVerticalForms"] = all
        dic[kCTGlyphInfoAttributeName as String] = coreTextBSText
        dic["CTCharacterShapeAttributeName"] = coreTextBSText
        dic["NSCharacterShape"] = coreTextBSText
        dic[kCTRunDelegateAttributeName as String] = coreTextBSText
        dic[kCTBaselineClassAttributeName as String] = coreTextBSText
        dic[kCTBaselineInfoAttributeName as String] = coreTextBSText
        dic[kCTBaselineReferenceInfoAttributeName as String] = coreTextBSText
        dic[kCTWritingDirectionAttributeName as String] = coreTextBSText
        dic["NSParagraphStyle"] = all

        dic["NSStrikethroughColor"] = uiKit
        dic["NSUnderlineColor"] = uiKit
        dic["NSTextEffect"] = uiKit
        dic["NSObliqueness"] = uiKit
        dic["NSExpansion"] = uiKit
        dic[kCTLanguageAttributeName as String] = coreTextBSText
        dic["NSBaselineOffset"] = uiKit
        dic["NSWritingDirection"] = all
        dic["NSAttachment"] = uiKit
        dic["NSLink"] = uiKit
        dic[kCTRubyAnnotationAttributeName as String] = coreText

        dic[TextAttribute.textBackedStringAttributeName] = bsText
        dic[TextAttribute.textBindingAttributeName] = bsText
        dic[TextAttribute.textShadowAttributeName] = bsText
        dic[TextAttribute.textInnerShadowAttributeName] = bsText
        dic[TextAttribute.textUnderlineAttributeName] = bsText
        dic[TextAttribute.textStrikethroughAttributeName] = bsText
        dic[TextAttribute.textBorderAttributeName] = bsText
        dic[TextAttribute.textBackgroundBorderAttributeName] = bsText
        dic[TextAttribute.textBlockBorderAttributeName] = bsText
        dic[TextAttribute.textAttachmentAttributeName] = bsText
        dic[TextAttribute.textHighlightAttributeName] = bsText
        dic[TextAttribute.textGlyphTransformAttributeName] = bsText
        return dic
    }()

    @objc public static func textAttributeGetType(name: String) -> TextAttributeType {
        guard let raw = kTextAttributeTypeDic[name] else {
            return .none
        }
        return TextAttributeType(rawValue: raw) ?? .none
    }
}

// MARK: - Core Value-Equal Attribute Models

/// Stores the original plain text when a range is replaced (e.g. emoji/attachment).
public final class TextBackedString: NSObject, NSCoding, NSCopying, NSSecureCoding, Sendable {
    private let _string: OSAllocatedUnfairLock<String?>

    @objc public var string: String? {
        get { _string.withLock { $0 } }
        set { _string.withLock { $0 = newValue } }
    }

    public override init() {
        self._string = OSAllocatedUnfairLock(initialState: nil)
        super.init()
    }

    @objc public class func stringWithString(_ string: String) -> TextBackedString {
        let one = TextBackedString()
        one.string = string
        return one
    }

    public func encode(with aCoder: NSCoder) {
        aCoder.encode(string, forKey: "string")
    }

    public required init?(coder aDecoder: NSCoder) {
        let decoded = aDecoder.decodeObject(of: NSString.self, forKey: "string") as String?
        self._string = OSAllocatedUnfairLock(initialState: decoded)
        super.init()
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        let one = TextBackedString()
        one.string = string
        return one
    }

    public static var supportsSecureCoding: Bool {
        return true
    }

    public override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? TextBackedString else { return false }
        if self === other { return true }
        return string == other.string
    }

    public override var hash: Int {
        var hasher = Hasher()
        hasher.combine(string)
        return hasher.finalize()
    }
}

/// Marks a range of characters as a single logical unit during selection and deletion.
public final class TextBinding: NSObject, NSCoding, NSCopying, NSSecureCoding, Sendable {
    private let _deleteConfirm: OSAllocatedUnfairLock<Bool>

    @objc public var deleteConfirm: Bool {
        get { _deleteConfirm.withLock { $0 } }
        set { _deleteConfirm.withLock { $0 = newValue } }
    }

    public override init() {
        self._deleteConfirm = OSAllocatedUnfairLock(initialState: false)
        super.init()
    }

    @objc(bindingWithDeleteConfirm:)
    public class func binding(with deleteConfirm: Bool) -> TextBinding {
        let one = TextBinding()
        one.deleteConfirm = deleteConfirm
        return one
    }

    public func encode(with aCoder: NSCoder) {
        aCoder.encode(deleteConfirm, forKey: "deleteConfirm")
    }

    public required init?(coder aDecoder: NSCoder) {
        let decoded = aDecoder.decodeBool(forKey: "deleteConfirm")
        self._deleteConfirm = OSAllocatedUnfairLock(initialState: decoded)
        super.init()
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        let one = TextBinding()
        one.deleteConfirm = deleteConfirm
        return one
    }

    public static var supportsSecureCoding: Bool {
        return true
    }

    public override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? TextBinding else { return false }
        if self === other { return true }
        return deleteConfirm == other.deleteConfirm
    }

    public override var hash: Int {
        var hasher = Hasher()
        hasher.combine(deleteConfirm)
        return hasher.finalize()
    }
}
