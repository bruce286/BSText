//
//  BSTextAttributedStringBridge.swift
//  BSTextRender
//
//  Boundary bridge between Foundation AttributedString (iOS 16+) and NSAttributedString / BSTextDocument.
//  NOTE: Intended for data-ingestion/serialization boundaries only; do NOT call in layout/draw hot paths.
//

import BSTextCore
import UIKit

private let bsBridgedAttributedStringKeys: Set<NSAttributedString.Key> = [
    .font,
    .foregroundColor,
    .backgroundColor,
    .underlineStyle,
    .underlineColor,
    .strikethroughStyle,
    .strikethroughColor,
    .kern,
    .baselineOffset,
    .paragraphStyle,
    .link,
    .shadow,
    .strokeWidth,
    .strokeColor
]

private let bsCoreTextDuplicateKeys: [NSAttributedString.Key: NSAttributedString.Key] = [
    NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): .foregroundColor,
    NSAttributedString.Key(rawValue: kCTStrokeColorAttributeName as String): .strokeColor,
    NSAttributedString.Key(rawValue: kCTUnderlineColorAttributeName as String): .underlineColor
]

// MARK: - Full UIKit + BSText AttributeScope (RFC-02)

public extension AttributeScopes {
    /// Unified `AttributeScope` exposing all 13 RFC-02 BSText custom keys, 8 core typography keys,
    /// `UIKitAttributes`, and `FoundationAttributes`.
    /// Note: `AttributeDynamicLookup` subscripts for the 21 BSText keys are already provided by
    /// `AttributeScopes.BSTextCoreAttributes` in `BSTextCore` to avoid overload ambiguity.
    struct BSTextAttributes: AttributeScope {
        public let border: BSBorderAttribute
        public let backgroundBorder: BSBackgroundBorderAttribute
        public let blockBorder: BSBlockBorderAttribute
        public let shadow: BSShadowAttribute
        public let innerShadow: BSInnerShadowAttribute
        public let underline: BSUnderlineAttribute
        public let strikethrough: BSStrikethroughAttribute
        public let ruby: BSRubyAttribute
        public let binding: BSBindingAttribute
        public let backedString: BSBackedStringAttribute
        public let attachment: BSAttachmentAttribute
        public let highlight: BSHighlightAttribute
        public let glyphTransform: BSGlyphTransformAttribute

        public let font: BSFontAttribute
        public let foregroundColor: BSForegroundColorAttribute
        public let backgroundColor: BSBackgroundColorAttribute
        public let strokeColor: BSStrokeColorAttribute
        public let strokeWidth: BSStrokeWidthAttribute
        public let kern: BSKernAttribute
        public let baselineOffset: BSBaselineOffsetAttribute
        public let paragraphStyle: BSParagraphStyleAttribute

        public let uiKit: UIKitAttributes
        public let foundation: FoundationAttributes
    }

    var bsText: BSTextAttributes.Type { BSTextAttributes.self }
}

// MARK: - BSTextDocument <-> AttributedString

public extension BSTextDocument {
    /// Builds a `BSTextDocument` from a `Foundation.AttributedString`, reading both BSText custom keys
    /// and fallback `UIKitAttributes` keys.
    init(attributedString: AttributedString, attachments: [BSAttachmentID: BSAttachmentSpec] = [:]) {
        let plainText = String(attributedString.characters)
        var runs = [BSTextDocumentRun]()
        runs.reserveCapacity(attributedString.runs.count)
        // Lazily bridge through NSAttributedString to read NSParagraphStyle / NSShadow
        // without triggering Swift 6 Sendable availability warnings on UIKitAttributes subscripts.
        var cachedUIKitFallback: NSAttributedString?? = nil
        func fallbackNSAttributedString() -> NSAttributedString? {
            if let existing = cachedUIKitFallback {
                return existing
            }
            let converted = try? NSAttributedString(attributedString, including: \.uiKit)
            cachedUIKitFallback = .some(converted)
            return converted
        }

        for run in attributedString.runs {
            let nsRange = NSRange(run.range, in: attributedString)
            guard nsRange.location != NSNotFound, nsRange.length > 0 else { continue }
            var attrs = BSTextAttributes()

            attrs.font = run[BSFontAttribute.self] ?? run.uiKit.font.map { BSFontSpec(uiFont: $0) }
            attrs.foregroundColor = run[BSForegroundColorAttribute.self] ?? run.uiKit.foregroundColor.map { BSColorValue(uiColor: $0) }
            attrs.backgroundColor = run[BSBackgroundColorAttribute.self] ?? run.uiKit.backgroundColor.map { BSColorValue(uiColor: $0) }
            attrs.strokeColor = run[BSStrokeColorAttribute.self] ?? run.uiKit.strokeColor.map { BSColorValue(uiColor: $0) }
            attrs.strokeWidth = run[BSStrokeWidthAttribute.self] ?? run.uiKit.strokeWidth.map { Double($0) }
            attrs.kern = run[BSKernAttribute.self] ?? run.uiKit.kern.map { Double($0) }
            attrs.baselineOffset = run[BSBaselineOffsetAttribute.self] ?? run.uiKit.baselineOffset.map { Double($0) }
            if let paragraph = run[BSParagraphStyleAttribute.self] {
                attrs.paragraphStyle = paragraph
            } else if let nsFallback = fallbackNSAttributedString(),
                      nsRange.location < nsFallback.length,
                      let nsParagraph = nsFallback.attribute(.paragraphStyle, at: nsRange.location, effectiveRange: nil) as? NSParagraphStyle {
                attrs.paragraphStyle = BSParagraphSpec(nsParagraphStyle: nsParagraph)
            }

            if let shadow = run[BSShadowAttribute.self] {
                attrs.shadow = shadow
            } else if let nsFallback = fallbackNSAttributedString(),
                      nsRange.location < nsFallback.length,
                      let nsShadow = nsFallback.attribute(.shadow, at: nsRange.location, effectiveRange: nil) as? NSShadow {
                attrs.shadow = BSShadowStyle(nsShadow: nsShadow)
            }
            attrs.innerShadow = run[BSInnerShadowAttribute.self]

            if let underline = run[BSUnderlineAttribute.self] {
                attrs.underline = underline
            } else if let style = run.uiKit.underlineStyle, style.rawValue != 0 {
                attrs.underline = BSDecorationStyle(
                    lineStyle: BSLineStyle(rawValue: style.rawValue),
                    width: nil,
                    color: run.uiKit.underlineColor.map { BSColorValue(uiColor: $0) }
                )
            }

            if let strike = run[BSStrikethroughAttribute.self] {
                attrs.strikethrough = strike
            } else if let style = run.uiKit.strikethroughStyle, style.rawValue != 0 {
                attrs.strikethrough = BSDecorationStyle(
                    lineStyle: BSLineStyle(rawValue: style.rawValue),
                    width: nil,
                    color: run.uiKit.strikethroughColor.map { BSColorValue(uiColor: $0) }
                )
            }

            attrs.border = run[BSBorderAttribute.self]
            attrs.backgroundBorder = run[BSBackgroundBorderAttribute.self]
            attrs.blockBorder = run[BSBlockBorderAttribute.self]
            attrs.ruby = run[BSRubyAttribute.self]
            attrs.binding = run[BSBindingAttribute.self]
            attrs.backedString = run[BSBackedStringAttribute.self]
            attrs.attachmentID = run[BSAttachmentAttribute.self]

            if let highlight = run[BSHighlightAttribute.self] {
                attrs.highlight = highlight
            } else if let link = run.foundation.link {
                attrs.highlight = BSHighlightSpec(action: .url(link))
            }

            attrs.glyphTransform = run[BSGlyphTransformAttribute.self]

            if !attrs.isEmpty {
                runs.append(BSTextDocumentRun(range: BSTextUTF16Range(nsRange), attributes: attrs))
            }
        }

        self.init(
            schemaVersion: Self.currentSchemaVersion,
            plainText: plainText,
            runs: runs,
            attachments: attachments
        )
    }

    /// Exports this document into a `Foundation.AttributedString` carrying both `BSTextAttributes`
    /// custom keys and equivalent `UIKitAttributes` keys for lossless interoperability.
    func toAttributedString() -> AttributedString {
        var result = toCoreAttributedString()
        let utf16Count = plainText.utf16.count
        var overlayNS: NSMutableAttributedString?

        for run in runs {
            let loc = run.range.location
            let len = run.range.length
            guard loc >= 0, len > 0, loc <= utf16Count, len <= utf16Count - loc else { continue }
            let start16 = plainText.utf16.index(plainText.utf16.startIndex, offsetBy: loc)
            let end16 = plainText.utf16.index(start16, offsetBy: len)
            guard let startStr = start16.samePosition(in: plainText),
                  let endStr = end16.samePosition(in: plainText),
                  let startAttr = AttributedString.Index(startStr, within: result),
                  let endAttr = AttributedString.Index(endStr, within: result) else {
                continue
            }
            let range = startAttr..<endAttr
            let nsRange = NSRange(location: loc, length: len)
            let attrs = run.attributes

            if let v = attrs.font {
                result[range].uiKit.font = v.toUIFont()
            }
            if let v = attrs.foregroundColor {
                result[range].uiKit.foregroundColor = v.toUIColor()
            }
            if let v = attrs.backgroundColor {
                result[range].uiKit.backgroundColor = v.toUIColor()
            }
            if let v = attrs.strokeColor {
                result[range].uiKit.strokeColor = v.toUIColor()
            }
            if let v = attrs.strokeWidth {
                result[range].uiKit.strokeWidth = CGFloat(v)
            }
            if let v = attrs.kern {
                result[range].uiKit.kern = CGFloat(v)
            }
            if let v = attrs.baselineOffset {
                result[range].uiKit.baselineOffset = CGFloat(v)
            }
            if let v = attrs.paragraphStyle {
                let target = overlayNS ?? NSMutableAttributedString(string: plainText)
                target.addAttribute(.paragraphStyle, value: v.toNSParagraphStyle(), range: nsRange)
                overlayNS = target
            }
            if let v = attrs.shadow {
                let nsShadow = NSShadow()
                nsShadow.shadowOffset = v.offset.cgSize
                nsShadow.shadowBlurRadius = CGFloat(v.radius)
                nsShadow.shadowColor = v.color?.toUIColor()
                let target = overlayNS ?? NSMutableAttributedString(string: plainText)
                target.addAttribute(.shadow, value: nsShadow, range: nsRange)
                overlayNS = target
            }
            if let v = attrs.underline {
                let style = NSUnderlineStyle(rawValue: v.lineStyle.rawValue)
                if style.rawValue != 0 {
                    result[range].uiKit.underlineStyle = style
                }
                if let c = v.color {
                    result[range].uiKit.underlineColor = c.toUIColor()
                }
            }
            if let v = attrs.strikethrough {
                let style = NSUnderlineStyle(rawValue: v.lineStyle.rawValue)
                if style.rawValue != 0 {
                    result[range].uiKit.strikethroughStyle = style
                }
                if let c = v.color {
                    result[range].uiKit.strikethroughColor = c.toUIColor()
                }
            }
            if let highlight = attrs.highlight, case .url(let url) = highlight.action {
                result[range].foundation.link = url
            }
        }

        if let overlayNS = overlayNS, let overlay = try? AttributedString(overlayNS, including: \.uiKit) {
            for overlayRun in overlay.runs {
                let nsRange = NSRange(overlayRun.range, in: overlay)
                guard nsRange.location != NSNotFound,
                      nsRange.length > 0,
                      nsRange.location <= utf16Count,
                      nsRange.length <= utf16Count - nsRange.location else {
                    continue
                }
                let start16 = plainText.utf16.index(plainText.utf16.startIndex, offsetBy: nsRange.location)
                let end16 = plainText.utf16.index(start16, offsetBy: nsRange.length)
                guard let startStr = start16.samePosition(in: plainText),
                      let endStr = end16.samePosition(in: plainText),
                      let startAttr = AttributedString.Index(startStr, within: result),
                      let endAttr = AttributedString.Index(endStr, within: result) else {
                    continue
                }
                result[startAttr..<endAttr].mergeAttributes(overlayRun.attributes, mergePolicy: .keepCurrent)
            }
        }
        return result
    }
}

// MARK: - Legacy Bridge Report & .bs Helpers

@available(iOS 15.0, *)
public struct BSTextBridgeReport: Sendable {
    public let attributedString: AttributedString
    public let droppedAttributeKeys: Set<NSAttributedString.Key>

    public init(attributedString: AttributedString, droppedAttributeKeys: Set<NSAttributedString.Key>) {
        self.attributedString = attributedString
        self.droppedAttributeKeys = droppedAttributeKeys
    }
}

@available(iOS 15.0, *)
extension AttributedString: BSTextCompatibleValue {}

@available(iOS 15.0, *)
public extension BSTextWrapper where Base == AttributedString {
    /// Converts standard UIKit/SwiftUI attributes from `AttributedString` into a `NSAttributedString`
    /// ready for `TextLayout` / `BSLabel` rendering.
    ///
    /// Bridges common styling attributes including `font`, `foregroundColor`, `backgroundColor`,
    /// `underlineStyle`, `underlineColor`, `strikethroughStyle`, `strikethroughColor`, `kern`,
    /// `baselineOffset`, `paragraphStyle`, `link`, `shadow`, `strokeWidth`, and `strokeColor`.
    func toNSAttributedString() -> NSAttributedString {
        guard let raw = try? NSAttributedString(base, including: \.uiKit) else {
            return NSAttributedString(string: String(base.characters))
        }
        let result = NSMutableAttributedString(string: raw.string)
        let fullRange = NSRange(location: 0, length: raw.length)
        raw.enumerateAttributes(in: fullRange, options: []) { attrs, range, _ in
            var filtered: [NSAttributedString.Key: Any] = [:]
            for key in bsBridgedAttributedStringKeys {
                if let value = attrs[key] {
                    filtered[key] = value
                }
            }
            if !filtered.isEmpty {
                result.addAttributes(filtered, range: range)
            }
        }
        return result
    }
}

@available(iOS 15.0, *)
public extension BSTextWrapper where Base: NSAttributedString {
    /// Exports Foundation-compatible styling attributes into `AttributedString`, returning both the
    /// converted string and the set of attribute keys that could not be represented without loss.
    func toStandardAttributedStringWithReport() -> BSTextBridgeReport {
        let filtered = NSMutableAttributedString(string: base.string)
        let fullRange = NSRange(location: 0, length: base.length)
        var droppedKeys = Set<NSAttributedString.Key>()

        base.enumerateAttributes(in: fullRange, options: []) { attrs, nsRange, _ in
            var keep: [NSAttributedString.Key: Any] = [:]
            for (key, value) in attrs where bsBridgedAttributedStringKeys.contains(key) {
                if key == .link {
                    if let url = value as? URL {
                        keep[key] = url
                    } else if let linkString = value as? String, let url = URL(string: linkString), url.scheme != nil {
                        keep[key] = url
                    } else {
                        droppedKeys.insert(key)
                    }
                } else {
                    keep[key] = value
                }
            }

            if let underline = attrs[.bsUnderline] as? TextDecoration {
                if keep[.underlineStyle] == nil, underline.styleRawValue != 0 {
                    keep[.underlineStyle] = NSUnderlineStyle(rawValue: underline.styleRawValue).rawValue
                    if keep[.underlineColor] == nil, let color = underline.color {
                        keep[.underlineColor] = color
                    }
                }
                if underline.shadow != nil || underline.width != nil {
                    droppedKeys.insert(.bsUnderline)
                }
            }

            if let strikethrough = attrs[.bsStrikethrough] as? TextDecoration {
                if keep[.strikethroughStyle] == nil, strikethrough.styleRawValue != 0 {
                    keep[.strikethroughStyle] = NSUnderlineStyle(rawValue: strikethrough.styleRawValue).rawValue
                    if keep[.strikethroughColor] == nil, let color = strikethrough.color {
                        keep[.strikethroughColor] = color
                    }
                }
                if strikethrough.shadow != nil || strikethrough.width != nil {
                    droppedKeys.insert(.bsStrikethrough)
                }
            }

            if let highlight = attrs[.bsHighlight] as? TextHighlight {
                var mappedLink = false
                if keep[.link] == nil, let url = Self.extractURL(from: highlight.userInfo) {
                    keep[.link] = url
                    mappedLink = true
                }
                if !mappedLink || highlight.tapAction != nil || highlight.longPressAction != nil {
                    droppedKeys.insert(.bsHighlight)
                }
            }

            for key in attrs.keys {
                if bsBridgedAttributedStringKeys.contains(key) ||
                    key == .bsUnderline ||
                    key == .bsStrikethrough ||
                    key == .bsHighlight {
                    continue
                }
                if let equivalent = bsCoreTextDuplicateKeys[key], keep[equivalent] != nil {
                    continue
                }
                droppedKeys.insert(key)
            }

            if !keep.isEmpty {
                filtered.addAttributes(keep, range: nsRange)
            }
        }

        let converted = (try? AttributedString(filtered, including: \.uiKit)) ?? AttributedString(base.string)
        return BSTextBridgeReport(attributedString: converted, droppedAttributeKeys: droppedKeys)
    }

    /// Exports Foundation-compatible styling attributes into `AttributedString`.
    /// BSText-specific runtime attachments (`UIView`/`CALayer`), highlight closures, multi-shadows,
    /// and ruby annotations are intentionally omitted; use `toStandardAttributedStringWithReport()`
    /// to inspect dropped attribute keys explicitly.
    func toStandardAttributedString() -> AttributedString {
        return toStandardAttributedStringWithReport().attributedString
    }

    private static func extractURL(from userInfo: NSDictionary?) -> URL? {
        guard let info = userInfo else { return nil }
        if let url = info["url"] as? URL {
            return url
        }
        if let entityValue = info["entityValue"] as? String {
            let kind = info["entityKind"] as? String
            if kind == BSTextEntityKind.email.rawValue {
                return URL(string: entityValue.hasPrefix("mailto:") ? entityValue : "mailto:\(entityValue)")
            }
            if let url = URL(string: entityValue), url.scheme != nil {
                return url
            }
        }
        for (_, value) in info {
            if let url = value as? URL {
                return url
            }
        }
        return nil
    }
}
