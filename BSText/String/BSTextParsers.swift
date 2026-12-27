//
//  BSTextParsers.swift
//  BSText
//
//  Pure Swift parsing protocol, composite pipeline, and social entity parser
//  (@mention, #hashtag, URL, email, phone) with non-overlapping priority resolution.
//

import UIKit

/// Pure Swift replacement for Objective-C `TextParser` (avoids `NSRangePointer?`).
public protocol BSTextParsing: AnyObject {
    func parse(_ text: NSMutableAttributedString, selectedRange: inout NSRange?) -> Bool
}

/// Bridges any pure Swift `BSTextParsing` implementation to `TextParser` for `BSLabel` / `BSTextView`.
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

/// Detected entity types supported by `BSTextEntityParser`.
public struct BSTextEntityOptions: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let url = BSTextEntityOptions(rawValue: 1 << 0)
    public static let email = BSTextEntityOptions(rawValue: 1 << 1)
    public static let phone = BSTextEntityOptions(rawValue: 1 << 2)
    public static let mention = BSTextEntityOptions(rawValue: 1 << 3)
    public static let hashtag = BSTextEntityOptions(rawValue: 1 << 4)

    public static let social: BSTextEntityOptions = [.url, .mention, .hashtag]
    public static let all: BSTextEntityOptions = [.url, .email, .phone, .mention, .hashtag]
}

public enum BSTextEntityKind: String, Sendable {
    case url
    case email
    case phone
    case mention
    case hashtag
}

public struct BSTextEntityMatch: Equatable {
    public let kind: BSTextEntityKind
    public let value: String
    public let range: NSRange
}

/// Zero-dependency entity parser with deterministic priority ordering:
/// `url` / `email` > `phone` > `mention` > `hashtag`. Overlapping lower-priority matches are skipped.
public final class BSTextEntityParser: BSTextParsing {
    public var options: BSTextEntityOptions
    public var colorProvider: (BSTextEntityKind) -> UIColor
    public var highlightBackgroundColor: UIColor?
    public var onTap: ((BSTextEntityMatch, BSTextHighlightContext) -> Void)?

    private static let mentionRegex = try? NSRegularExpression(pattern: "(?<![\\w\\p{L}])[＠@][\\w\\p{L}\\-_]+", options: [])
    private static let hashtagRegex = try? NSRegularExpression(pattern: "(?<![\\w\\p{L}])#[\\w\\p{L}\\-_]+#?", options: [])
    private static let emailRegex = try? NSRegularExpression(pattern: "[A-Z0-9a-z._%+-]{1,64}@[A-Za-z0-9.-]{1,253}\\.[A-Za-z]{2,63}", options: [])
    private static let dataDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue | NSTextCheckingResult.CheckingType.phoneNumber.rawValue)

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
        guard !string.isEmpty else { return [] }
        let nsStr = string as NSString
        let fullRange = NSRange(location: 0, length: nsStr.length)

        var candidates: [(priority: Int, match: BSTextEntityMatch)] = []
        var detectedEmailViaDataDetector = false

        if options.contains(.url) || options.contains(.phone) || options.contains(.email) {
            Self.dataDetector?.enumerateMatches(in: string, options: [], range: fullRange) { result, _, _ in
                guard let result = result else { return }
                let r = result.range
                guard r.location != NSNotFound, r.length > 0 else { return }
                let text = nsStr.substring(with: r)
                if result.resultType == .link {
                    if let scheme = result.url?.scheme?.lowercased(), scheme == "mailto" {
                        if self.options.contains(.email) {
                            detectedEmailViaDataDetector = true
                            candidates.append((0, BSTextEntityMatch(kind: .email, value: text, range: r)))
                        }
                    } else if self.options.contains(.url) {
                        candidates.append((0, BSTextEntityMatch(kind: .url, value: text, range: r)))
                    }
                } else if result.resultType == .phoneNumber, self.options.contains(.phone) {
                    candidates.append((1, BSTextEntityMatch(kind: .phone, value: text, range: r)))
                }
            }
        }

        if options.contains(.email), !detectedEmailViaDataDetector, string.utf8.contains(UInt8(ascii: "@")) {
            Self.emailRegex?.enumerateMatches(in: string, options: [], range: fullRange) { result, _, _ in
                guard let r = result?.range, r.location != NSNotFound, r.length > 0 else { return }
                candidates.append((0, BSTextEntityMatch(kind: .email, value: nsStr.substring(with: r), range: r)))
            }
        }

        if options.contains(.mention) {
            Self.mentionRegex?.enumerateMatches(in: string, options: [], range: fullRange) { result, _, _ in
                guard let r = result?.range, r.location != NSNotFound, r.length > 0 else { return }
                candidates.append((2, BSTextEntityMatch(kind: .mention, value: nsStr.substring(with: r), range: r)))
            }
        }

        if options.contains(.hashtag) {
            Self.hashtagRegex?.enumerateMatches(in: string, options: [], range: fullRange) { result, _, _ in
                guard let r = result?.range, r.location != NSNotFound, r.length > 0 else { return }
                candidates.append((3, BSTextEntityMatch(kind: .hashtag, value: nsStr.substring(with: r), range: r)))
            }
        }

        // Sort by priority, then earlier location, then longer match
        candidates.sort { lhs, rhs in
            if lhs.priority != rhs.priority { return lhs.priority < rhs.priority }
            if lhs.match.range.location != rhs.match.range.location {
                return lhs.match.range.location < rhs.match.range.location
            }
            return lhs.match.range.length > rhs.match.range.length
        }

        var accepted = [BSTextEntityMatch]()
        accepted.reserveCapacity(candidates.count)
        var acceptedIntervals: [(start: Int, end: Int)] = []
        acceptedIntervals.reserveCapacity(candidates.count)
        for candidate in candidates {
            let r = candidate.match.range
            let rStart = r.location
            let rEnd = rStart + r.length
            var lo = 0
            var hi = acceptedIntervals.count
            while lo < hi {
                let mid = (lo + hi) >> 1
                if acceptedIntervals[mid].start < rStart {
                    lo = mid + 1
                } else {
                    hi = mid
                }
            }
            if lo > 0 && acceptedIntervals[lo - 1].end > rStart { continue }
            if lo < acceptedIntervals.count && acceptedIntervals[lo].start < rEnd { continue }
            acceptedIntervals.insert((rStart, rEnd), at: lo)
            accepted.append(candidate.match)
        }

        return accepted.sorted { $0.range.location < $1.range.location }
    }

    public func parse(_ text: NSMutableAttributedString, selectedRange: inout NSRange?) -> Bool {
        let matches = detectEntities(in: text.string)
        guard !matches.isEmpty else { return false }

        for match in matches {
            let tint = colorProvider(match.kind)
            text.bs_set(color: tint, range: match.range)
            var style = BSTextHighlightStyle(
                color: tint,
                backgroundColor: highlightBackgroundColor,
                userInfo: ["entityKind": match.kind.rawValue, "entityValue": match.value]
            )
            if let onTap = onTap {
                let captured = match
                style.onTap = { ctx in onTap(captured, ctx) }
            }
            text.bs_set(textHighlight: style.toTextHighlight(), range: match.range)
        }
        return true
    }
}
