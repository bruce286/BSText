//
//  BSDynamicTypeScaler.swift
//  BSTextRender
//
//  Single-pass Dynamic Type scaling utility supporting text-style fonts, fixed-size fonts, and max caps.
//

import UIKit

/// Single-pass Dynamic Type scaling helpers shared by `BSLabel`, `BSTextEditor`, and SwiftUI wrappers.
public enum BSDynamicTypeScaler {

    /// Scales a single font according to `traitCollection`, optionally capping at `maximumPointSize`.
    /// - Fonts carrying `.textStyle` resolve once via `UIFont.preferredFont(forTextStyle:compatibleWith:)`
    ///   preserving `symbolicTraits` (never double-scaling through `UIFontMetrics`).
    /// - Fixed-size fonts without `.textStyle` scale once via `UIFontMetrics.default`.
    public static func scaledFont(
        _ font: UIFont,
        traitCollection: UITraitCollection?,
        maximumPointSize: CGFloat? = nil
    ) -> UIFont {
        let cap = maximumPointSize.flatMap { $0 > 0 && $0.isFinite ? $0 : nil }
        let descriptor = font.fontDescriptor
        let symbolicTraits = descriptor.symbolicTraits

        if let textStyle = descriptor.object(forKey: .textStyle) as? UIFont.TextStyle {
            let preferred = UIFont.preferredFont(forTextStyle: textStyle, compatibleWith: traitCollection)
            let styled: UIFont
            if !symbolicTraits.isEmpty,
               let styledDescriptor = preferred.fontDescriptor.withSymbolicTraits(symbolicTraits) {
                styled = UIFont(descriptor: styledDescriptor, size: preferred.pointSize)
            } else {
                styled = preferred
            }
            if let cap = cap, styled.pointSize > cap {
                return styled.withSize(cap)
            }
            return styled
        }

        let baseFont = UIFont(descriptor: descriptor, size: font.pointSize)
        if let cap = cap {
            return UIFontMetrics.default.scaledFont(
                for: baseFont,
                maximumPointSize: cap,
                compatibleWith: traitCollection
            )
        }
        return UIFontMetrics.default.scaledFont(for: baseFont, compatibleWith: traitCollection)
    }

    /// Returns a copy of `source` with every font run scaled once for `traitCollection`.
    public static func scaledAttributedString(
        _ source: NSAttributedString,
        traitCollection: UITraitCollection?,
        defaultFont: UIFont? = nil,
        maximumPointSize: CGFloat? = nil
    ) -> NSAttributedString {
        guard source.length > 0 else {
            return (source.copy() as? NSAttributedString) ?? NSAttributedString()
        }
        let mutable = (source.mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString(attributedString: source)
        let fullRange = NSRange(location: 0, length: mutable.length)
        mutable.enumerateAttribute(.font, in: fullRange, options: []) { value, range, _ in
            guard let font = (value as? UIFont) ?? defaultFont else { return }
            let scaled = scaledFont(font, traitCollection: traitCollection, maximumPointSize: maximumPointSize)
            mutable.addAttribute(.font, value: scaled, range: range)
        }
        return (mutable.copy() as? NSAttributedString) ?? mutable
    }

    /// Builds a trait collection merging an optional `base` with a specific `UIContentSizeCategory`.
    public static func traitCollection(
        base: UITraitCollection?,
        contentSizeCategory: UIContentSizeCategory?
    ) -> UITraitCollection {
        let resolvedBase = base ?? UITraitCollection.current
        guard let category = contentSizeCategory else {
            return resolvedBase
        }
        if #available(iOS 17.0, *) {
            return resolvedBase.modifyingTraits { mutable in
                mutable.preferredContentSizeCategory = category
            }
        }
        return UITraitCollection(traitsFrom: [
            resolvedBase,
            UITraitCollection(preferredContentSizeCategory: category)
        ])
    }
}
