//
//  BSTextParsers.swift
//  BSTextRender
//
//  Pure Swift parsing protocol, composite pipeline, and social entity parser
//  (@mention, #hashtag, URL, email, phone) delegating detection to BSTextCore.
//

import BSTextCore
import UIKit

/// Pure Swift replacement for Objective-C `TextParser` (avoids `NSRangePointer?`).
public protocol BSTextParsing: AnyObject {
    func parse(_ text: NSMutableAttributedString, selectedRange: inout NSRange?) -> Bool
}

/// Bridges any pure Swift `BSTextParsing` implementation to `TextParser` for `BSLabel` and text editor views.
public final class BSTextParserBridge: NSObject, TextParser {
    public let parser: BSTextParsing

    public init(_ parser: BSTextParsing) {
        self.parser = parser
        super.init()
    }

    public func parseText(_ text: NSMutableAttributedString?, selectedRange range: NSRangePointer?) -> Bool {
        guard let text = text else { return false }
        var localRange = range?.pointee
        let changed = parser.parse(text, selectedRange: &localRange)
        if changed, let localRange = localRange {
            range?.pointee = localRange
        }
        return changed
    }
}

/// Composes multiple `BSTextParsing` stages sequentially.
public final class BSTextCompositeParser: BSTextParsing {
    public var parsers: [BSTextParsing]

    public init(_ parsers: [BSTextParsing]) {
        self.parsers = parsers
    }

    public convenience init(_ legacyParsers: [TextParser]) {
        self.init(legacyParsers.map { LegacyParserAdapter($0) })
    }

    public func parse(_ text: NSMutableAttributedString, selectedRange: inout NSRange?) -> Bool {
        var didChange = false
        for parser in parsers {
            if parser.parse(text, selectedRange: &selectedRange) {
                didChange = true
            }
        }
        return didChange
    }

    private final class LegacyParserAdapter: BSTextParsing {
        private let legacy: TextParser
        init(_ legacy: TextParser) { self.legacy = legacy }

        func parse(_ text: NSMutableAttributedString, selectedRange: inout NSRange?) -> Bool {
            if var range = selectedRange {
                let changed = legacy.parseText(text, selectedRange: &range)
                selectedRange = range
                return changed
            }
            return legacy.parseText(text, selectedRange: nil)
        }
    }
}

/// Zero-dependency entity parser delegating non-overlapping detection to `BSTextCore.BSTextEntityDetector`.
public final class BSTextEntityParser: BSTextParsing {
    public var options: BSTextEntityOptions
    public var colorProvider: (BSTextEntityKind) -> UIColor
    public var highlightBackgroundColor: UIColor?
    public var onTap: ((BSTextEntityMatch, BSTextHighlightContext) -> Void)?

    public init(
        options: BSTextEntityOptions = .social,
        colorProvider: @escaping (BSTextEntityKind) -> UIColor = { _ in .systemBlue },
        highlightBackgroundColor: UIColor? = UIColor.systemBlue.withAlphaComponent(0.12),
        onTap: ((BSTextEntityMatch, BSTextHighlightContext) -> Void)? = nil
    ) {
        self.options = options
        self.colorProvider = colorProvider
        self.highlightBackgroundColor = highlightBackgroundColor
        self.onTap = onTap
    }

    public func detectEntities(in string: String) -> [BSTextEntityMatch] {
        return BSTextEntityDetector.detectEntities(in: string, options: options)
    }

    public func parse(_ text: NSMutableAttributedString, selectedRange: inout NSRange?) -> Bool {
        let matches = detectEntities(in: text.string)
        guard !matches.isEmpty else { return false }

        for match in matches {
            let tint = colorProvider(match.kind)
            text._bs_set(color: tint, range: match.range)
            var style = BSTextHighlightStyle(
                color: tint,
                backgroundColor: highlightBackgroundColor,
                userInfo: ["entityKind": match.kind.rawValue, "entityValue": match.value]
            )
            if let onTap = onTap {
                let captured = match
                style.onTap = { ctx in onTap(captured, ctx) }
            }
            text._bs_set(textHighlight: style.toTextHighlight(), range: match.range)
        }
        return true
    }
}
