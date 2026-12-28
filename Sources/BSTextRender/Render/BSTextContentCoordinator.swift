//
//  BSTextContentCoordinator.swift
//  BSTextRender
//
//  Main-actor single source of truth for document versioning, dirty paragraph tracking,
//  IME marked-text range, and unscaled Dynamic Type baselines.
//

import BSTextCore
import UIKit

/// Coordinates document revisions, dirty paragraph calculation, and Dynamic Type baselines
/// for `BSLabel` and editable text views.
@MainActor
public final class BSTextContentCoordinator {
    public private(set) var documentVersion: UInt64 = 0
    public private(set) var document: BSTextDocument
    public var defaultFont: UIFont
    public var defaultTextColor: UIColor
    public var textAlignment: NSTextAlignment = .natural
    public var adjustsFontForContentSizeCategory: Bool = false
    public var maximumDynamicTypePointSize: CGFloat?
    public private(set) var unscaledBaselineText: NSAttributedString?
    public private(set) var markedTextRange: NSRange?
    public private(set) var dirtyParagraphRanges: [NSRange] = []

    public init(
        defaultFont: UIFont = .systemFont(ofSize: 17),
        defaultTextColor: UIColor = .label
    ) {
        self.defaultFont = defaultFont
        self.defaultTextColor = defaultTextColor
        self.document = BSTextDocument(plainText: "")
    }

    @discardableResult
    public func updateMarkedTextRange(_ range: NSRange?) -> UInt64 {
        markedTextRange = range
        documentVersion &+= 1
        return documentVersion
    }

    @discardableResult
    public func recordMutation(
        attributedText: NSAttributedString,
        editedRange: NSRange? = nil,
        preserveUnscaledBaseline: Bool = false
    ) -> UInt64 {
        documentVersion &+= 1
        if !preserveUnscaledBaseline {
            unscaledBaselineText = (attributedText.copy() as? NSAttributedString) ?? attributedText
        }
        document = BSTextDocument(nsAttributedString: attributedText)
        let nsString = attributedText.string as NSString
        if let edited = editedRange {
            dirtyParagraphRanges = Self.paragraphRanges(intersecting: edited, in: nsString)
        } else if nsString.length > 0 {
            dirtyParagraphRanges = [NSRange(location: 0, length: nsString.length)]
        } else {
            dirtyParagraphRanges = []
        }
        return documentVersion
    }

    @discardableResult
    public func applyDocument(
        _ document: BSTextDocument,
        traitCollection: UITraitCollection?
    ) -> (attributedText: NSAttributedString, version: UInt64) {
        documentVersion &+= 1
        self.document = document
        let base = document.toNSAttributedString(traitCollection: traitCollection)
        unscaledBaselineText = (base.copy() as? NSAttributedString) ?? base
        let resolved = scaledAttributedTextIfNeeded(from: base, traitCollection: traitCollection)
        let fullLen = resolved.length
        dirtyParagraphRanges = fullLen > 0 ? [NSRange(location: 0, length: fullLen)] : []
        return (attributedText: resolved, version: documentVersion)
    }

    public func isCurrentVersion(_ version: UInt64) -> Bool {
        return documentVersion == version
    }

    public func scaledAttributedTextIfNeeded(
        from source: NSAttributedString,
        traitCollection: UITraitCollection?
    ) -> NSAttributedString {
        guard adjustsFontForContentSizeCategory else {
            return (source.copy() as? NSAttributedString) ?? source
        }
        let baseline = unscaledBaselineText ?? source
        return BSDynamicTypeScaler.scaledAttributedString(
            baseline,
            traitCollection: traitCollection,
            defaultFont: defaultFont,
            maximumPointSize: maximumDynamicTypePointSize
        )
    }

    /// Computes disjoint UTF-16 paragraph ranges intersecting `editedRange` in `string`.
    public static func paragraphRanges(intersecting editedRange: NSRange, in string: NSString) -> [NSRange] {
        let length = string.length
        guard length > 0 else { return [] }
        let safeLoc = max(0, min(editedRange.location, length))
        let safeEnd = max(safeLoc, min(editedRange.location + max(0, editedRange.length), length))
        let clamped = NSRange(location: safeLoc, length: safeEnd - safeLoc)

        if clamped.length == 0 {
            let probeLoc = safeLoc == length ? length - 1 : safeLoc
            return [string.paragraphRange(for: NSRange(location: probeLoc, length: 0))]
        }

        var ranges: [NSRange] = []
        var cursor = clamped.location
        let targetEnd = clamped.location + clamped.length
        while cursor < targetEnd && cursor < length {
            let para = string.paragraphRange(for: NSRange(location: cursor, length: 0))
            if ranges.last != para {
                ranges.append(para)
            }
            let next = para.location + para.length
            if next <= cursor {
                cursor += 1
            } else {
                cursor = next
            }
        }
        return ranges
    }
}
