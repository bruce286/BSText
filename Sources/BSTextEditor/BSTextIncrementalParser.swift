//
//  BSTextIncrementalParser.swift
//  BSTextEditor
//
//  Dirty-paragraph incremental parsing protocol and legacy `TextParser` adapter.
//

import Foundation
import BSTextCore
import BSTextRender

/// Describes a single dirty paragraph slice passed to `BSTextIncrementalParser`.
public struct BSDirtyParagraphSlice: Sendable, Hashable {
    public let paragraphIndex: Int
    public let paragraphRange: BSTextUTF16Range
    public let text: String

    public init(paragraphIndex: Int, paragraphRange: BSTextUTF16Range, text: String) {
        self.paragraphIndex = paragraphIndex
        self.paragraphRange = paragraphRange
        self.text = text
    }
}

/// Paragraph-scoped parser invoked only outside active IME marked text composition.
@MainActor
public protocol BSTextIncrementalParser: AnyObject {
    @discardableResult
    func parseDirtyParagraphs(
        _ slices: [BSDirtyParagraphSlice],
        in text: NSMutableAttributedString,
        selectedRange: inout NSRange,
        documentVersion: UInt64
    ) -> Bool
}

/// Adapts legacy full-text `TextParser` or `BSTextParsing` instances to `BSTextIncrementalParser`.
@MainActor
public final class BSLegacyParserAdapter: BSTextIncrementalParser {
    private enum Backing {
        case legacy(any TextParser)
        case swift(any BSTextParsing)
    }

    private let backing: Backing
    public let wrappedObject: AnyObject

    public init(_ legacyParser: any TextParser) {
        self.backing = .legacy(legacyParser)
        self.wrappedObject = legacyParser
    }

    public init(_ swiftParser: any BSTextParsing) {
        self.backing = .swift(swiftParser)
        self.wrappedObject = swiftParser
    }

    private func invoke(on mutable: NSMutableAttributedString, selectedRange: inout NSRange) -> Bool {
        switch backing {
        case .legacy(let parser):
            return parser.parseText(mutable, selectedRange: &selectedRange)
        case .swift(let parser):
            var optionalRange: NSRange? = selectedRange
            let changed = parser.parse(mutable, selectedRange: &optionalRange)
            if let updated = optionalRange {
                selectedRange = updated
            }
            return changed
        }
    }

    @discardableResult
    public func parseDirtyParagraphs(
        _ slices: [BSDirtyParagraphSlice],
        in text: NSMutableAttributedString,
        selectedRange: inout NSRange,
        documentVersion: UInt64
    ) -> Bool {
        guard !slices.isEmpty, text.length > 0 else {
            return false
        }

        let totalSliceLength = slices.reduce(0) { $0 + max(0, $1.paragraphRange.length) }
        if totalSliceLength >= text.length {
            return invoke(on: text, selectedRange: &selectedRange)
        }

        let ordered = slices.sorted { $0.paragraphRange.location > $1.paragraphRange.location }
        var anyChanged = false

        for slice in ordered {
            let loc = slice.paragraphRange.location
            let len = slice.paragraphRange.length
            guard loc >= 0, len >= 0, loc + len <= text.length else {
                continue
            }
            let sliceRange = NSRange(location: loc, length: len)
            guard let localCopy = text.attributedSubstring(from: sliceRange).mutableCopy() as? NSMutableAttributedString else {
                continue
            }

            let selectionInsideSlice = selectedRange.location != NSNotFound
                && selectedRange.location >= sliceRange.location
                && selectedRange.location + selectedRange.length <= sliceRange.location + sliceRange.length
            var localSelection = selectionInsideSlice
                ? NSRange(location: selectedRange.location - sliceRange.location, length: selectedRange.length)
                : NSRange(location: 0, length: 0)

            let changed = invoke(on: localCopy, selectedRange: &localSelection)
            guard changed else {
                continue
            }

            anyChanged = true
            let lengthDelta = localCopy.length - sliceRange.length
            text.replaceCharacters(in: sliceRange, with: localCopy)

            if selectionInsideSlice {
                let newLoc = max(0, min(sliceRange.location + localSelection.location, text.length))
                let newLen = max(0, min(localSelection.length, text.length - newLoc))
                selectedRange = NSRange(location: newLoc, length: newLen)
            } else if selectedRange.location != NSNotFound, selectedRange.location >= sliceRange.location + sliceRange.length {
                let newLoc = max(0, min(selectedRange.location + lengthDelta, text.length))
                let newLen = max(0, min(selectedRange.length, text.length - newLoc))
                selectedRange = NSRange(location: newLoc, length: newLen)
            } else if selectedRange.location != NSNotFound {
                let newLoc = max(0, min(selectedRange.location, text.length))
                let newLen = max(0, min(selectedRange.length, text.length - newLoc))
                selectedRange = NSRange(location: newLoc, length: newLen)
            }
        }

        return anyChanged
    }
}
