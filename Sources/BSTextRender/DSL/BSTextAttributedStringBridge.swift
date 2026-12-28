//
//  BSTextAttributedStringBridge.swift
//  BSText
//
//  Boundary bridge between Foundation AttributedString (iOS 15+) and NSAttributedString.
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
