//
//  BSTextAttributedStringBridge.swift
//  BSText
//
//  Focused 9-attribute boundary bridge between Foundation AttributedString (iOS 15+) and NSAttributedString.
//  NOTE: Intended for data-ingestion/serialization boundaries only; do NOT call in layout/draw hot paths.
//

import UIKit

private let bsBridgedAttributedStringKeys: Set<NSAttributedString.Key> = [
    .font,
    .foregroundColor,
    .backgroundColor,
    .underlineStyle,
    .strikethroughStyle,
    .kern,
    .baselineOffset,
    .paragraphStyle,
    .link
]

@available(iOS 15.0, *)
extension AttributedString: BSTextCompatibleValue {}

@available(iOS 15.0, *)
public extension BSTextWrapper where Base == AttributedString {
    /// Converts standard UIKit/SwiftUI attributes from `AttributedString` into a `NSAttributedString`
    /// ready for `TextLayout` / `BSLabel` rendering.
    ///
    /// Bridges the 9 common styling attributes:
    /// `font`, `foregroundColor`, `backgroundColor`, `underlineStyle`, `strikethroughStyle`,
    /// `kern`, `baselineOffset`, `paragraphStyle`, and `link`.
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
    /// Exports only the 9 standard Foundation-compatible styling attributes into `AttributedString`.
    /// BSText-specific runtime attachments (`UIView`/`CALayer`), highlight closures, multi-shadows,
    /// and ruby annotations are intentionally omitted to avoid silent round-trip corruption.
    func toStandardAttributedString() -> AttributedString {
        let filtered = NSMutableAttributedString(string: base.string)
        let fullRange = NSRange(location: 0, length: base.length)
        base.enumerateAttributes(in: fullRange, options: []) { attrs, nsRange, _ in
            var keep: [NSAttributedString.Key: Any] = [:]
            for (key, value) in attrs where bsBridgedAttributedStringKeys.contains(key) {
                if key == .link, let linkString = value as? String, let url = URL(string: linkString) {
                    keep[key] = url
                } else {
                    keep[key] = value
                }
            }
            if !keep.isEmpty {
                filtered.addAttributes(keep, range: nsRange)
            }
        }
        if let converted = try? AttributedString(filtered, including: \.uiKit) {
            return converted
        }
        return AttributedString(base.string)
    }
}
