//
//  BSTextNamespace.swift
//  BSText
//
//  Kingfisher-style `.bs` namespace wrapper and typed attribute keys.
//

import UIKit

/// Namespace wrapper providing idiomatic Swift `.bs` extensions without polluting standard types.
public struct BSTextWrapper<Base> {
    public let base: Base
    public init(_ base: Base) {
        self.base = base
    }
}

/// Conforming reference types gain a `.bs` namespace property.
public protocol BSTextCompatible: AnyObject {}

/// Conforming value types gain a `.bs` namespace property.
public protocol BSTextCompatibleValue {}

public extension BSTextCompatible {
    var bs: BSTextWrapper<Self> {
        get { BSTextWrapper(self) }
        set {}
    }

    static var bs: BSTextWrapper<Self>.Type {
        get { BSTextWrapper<Self>.self }
        set {}
    }
}

public extension BSTextCompatibleValue {
    var bs: BSTextWrapper<Self> {
        get { BSTextWrapper(self) }
        set {}
    }

    static var bs: BSTextWrapper<Self>.Type {
        get { BSTextWrapper<Self>.self }
        set {}
    }
}

extension NSAttributedString: BSTextCompatible {}
extension UIView: BSTextCompatible {}
extension UIPasteboard: BSTextCompatible {}
extension NSParagraphStyle: BSTextCompatible {}
extension String: BSTextCompatibleValue {}

// MARK: - Typed NSAttributedString.Key Constants

public extension NSAttributedString.Key {
    static let bsBackedString = NSAttributedString.Key(rawValue: TextAttribute.textBackedStringAttributeName)
    static let bsBinding = NSAttributedString.Key(rawValue: TextAttribute.textBindingAttributeName)
    static let bsShadow = NSAttributedString.Key(rawValue: TextAttribute.textShadowAttributeName)
    static let bsInnerShadow = NSAttributedString.Key(rawValue: TextAttribute.textInnerShadowAttributeName)
    static let bsUnderline = NSAttributedString.Key(rawValue: TextAttribute.textUnderlineAttributeName)
    static let bsStrikethrough = NSAttributedString.Key(rawValue: TextAttribute.textStrikethroughAttributeName)
    static let bsBorder = NSAttributedString.Key(rawValue: TextAttribute.textBorderAttributeName)
    static let bsBackgroundBorder = NSAttributedString.Key(rawValue: TextAttribute.textBackgroundBorderAttributeName)
    static let bsBlockBorder = NSAttributedString.Key(rawValue: TextAttribute.textBlockBorderAttributeName)
    static let bsAttachment = NSAttributedString.Key(rawValue: TextAttribute.textAttachmentAttributeName)
    static let bsHighlight = NSAttributedString.Key(rawValue: TextAttribute.textHighlightAttributeName)
    static let bsGlyphTransform = NSAttributedString.Key(rawValue: TextAttribute.textGlyphTransformAttributeName)
}

// MARK: - Orthogonal Line Style Components & Options

public enum BSTextLineThickness: Int, Sendable, Hashable {
    case none = 0x00, single = 0x01, thick = 0x02, double = 0x09
}

public enum BSTextLinePattern: Int, Sendable, Hashable {
    case solid = 0x000, dot = 0x100, dash = 0x200, dashDot = 0x300, dashDotDot = 0x400, circleDot = 0x900
}

/// Swift OptionSet matching the bitmask semantics of `TextLineStyle`.
public struct BSTextLineStyleOptions: OptionSet, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public init(thickness: BSTextLineThickness, pattern: BSTextLinePattern = .solid) {
        self.init(rawValue: thickness.rawValue | pattern.rawValue)
    }

    public var thickness: BSTextLineThickness {
        return BSTextLineThickness(rawValue: rawValue & 0xff) ?? .none
    }

    public var pattern: BSTextLinePattern {
        return BSTextLinePattern(rawValue: rawValue & 0xf00) ?? .solid
    }

    public static let single = BSTextLineStyleOptions(rawValue: TextLineStyle.single.rawValue)
    public static let thick = BSTextLineStyleOptions(rawValue: TextLineStyle.thick.rawValue)
    public static let double = BSTextLineStyleOptions(rawValue: TextLineStyle.double.rawValue)

    public static let patternDot = BSTextLineStyleOptions(rawValue: TextLineStyle.patternDot.rawValue)
    public static let patternDash = BSTextLineStyleOptions(rawValue: TextLineStyle.patternDash.rawValue)
    public static let patternDashDot = BSTextLineStyleOptions(rawValue: TextLineStyle.patternDashDot.rawValue)
    public static let patternDashDotDot = BSTextLineStyleOptions(rawValue: TextLineStyle.patternDashDotDot.rawValue)
    public static let patternCircleDot = BSTextLineStyleOptions(rawValue: TextLineStyle.patternCircleDot.rawValue)

    public var legacyStyle: TextLineStyle {
        return TextLineStyle(rawValue: rawValue) ?? .single
    }
}

// MARK: - Safe String Utilities under `.bs`

public extension BSTextWrapper where Base == String {
    var utf16Length: Int {
        return base.utf16.count
    }

    var fullNSRange: NSRange {
        return NSRange(location: 0, length: base.utf16.count)
    }

    func trimmed(_ set: CharacterSet = .whitespacesAndNewlines) -> String {
        return base.trimmingCharacters(in: set)
    }

    func nsRange(of range: Range<String.Index>) -> NSRange {
        return NSRange(range, in: base)
    }

    func range(from nsRange: NSRange) -> Range<String.Index>? {
        return Range(nsRange, in: base)
    }

    func substring(nsRange: NSRange) -> String? {
        guard let swiftRange = Range(nsRange, in: base) else { return nil }
        return String(base[swiftRange])
    }

    func ranges(of target: String, options: String.CompareOptions = []) -> [NSRange] {
        guard !target.isEmpty else { return [] }
        let nsStr = base as NSString
        let fullLength = nsStr.length
        var results = [NSRange]()
        var searchRange = NSRange(location: 0, length: fullLength)
        while searchRange.location < fullLength {
            let found = nsStr.range(of: target, options: options, range: searchRange)
            guard found.location != NSNotFound, found.length > 0 else { break }
            results.append(found)
            let nextLocation = found.location + found.length
            searchRange = NSRange(location: nextLocation, length: fullLength - nextLocation)
        }
        return results
    }
}

// MARK: - UIView / UIPasteboard / NSParagraphStyle `.bs` Forwarding

@MainActor
public extension BSTextWrapper where Base: UIView {
    var viewController: UIViewController? { base.bs_viewController }
    var visibleAlpha: CGFloat { base.bs_visibleAlpha }

    func convert(_ point: CGPoint, to viewOrWindow: UIView?) -> CGPoint {
        return base.bs_convertPoint(point, toViewOrWindow: viewOrWindow)
    }

    func convert(_ point: CGPoint, from viewOrWindow: UIView?) -> CGPoint {
        return base.bs_convertPoint(point, fromViewOrWindow: viewOrWindow)
    }

    func convert(_ rect: CGRect, to viewOrWindow: UIView?) -> CGRect {
        return base.bs_convertRect(rect, toViewOrWindow: viewOrWindow)
    }

    func convert(_ rect: CGRect, from viewOrWindow: UIView?) -> CGRect {
        return base.bs_convertRect(rect, fromViewOrWindow: viewOrWindow)
    }
}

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

public extension BSTextWrapper where Base: NSParagraphStyle {
    static func from(ctStyle: CTParagraphStyle) -> NSParagraphStyle {
        return NSParagraphStyle.bs_styleWith(ctStyle: ctStyle)
    }

    func ctStyle() -> CTParagraphStyle {
        return base.bs_CTStyle()
    }
}
