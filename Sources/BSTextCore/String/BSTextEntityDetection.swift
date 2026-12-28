//
//  BSTextEntityDetection.swift
//  BSTextCore
//
//  Pure Foundation entity detector (@mention, #hashtag, URL, email, phone)
//  with deterministic non-overlapping O(K log K) priority resolution (zero UIKit dependency).
//

import Foundation

/// Detected entity types supported by `BSTextEntityDetector`.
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

public enum BSTextEntityKind: String, Sendable, Hashable {
    case url
    case email
    case phone
    case mention
    case hashtag
}

public struct BSTextEntityMatch: Equatable, Hashable, Sendable {
    public let kind: BSTextEntityKind
    public let value: String
    public let range: NSRange

    public init(kind: BSTextEntityKind, value: String, range: NSRange) {
        self.kind = kind
        self.value = value
        self.range = range
    }
}

/// Platform-independent entity detector with priority ordering:
/// `url` / `email` > `phone` > `mention` > `hashtag`.
public enum BSTextEntityDetector {
    private static let mentionRegex = try? NSRegularExpression(pattern: "(?<![\\w\\p{L}])[＠@][\\w\\p{L}\\-_]+", options: [])
    private static let hashtagRegex = try? NSRegularExpression(pattern: "(?<![\\w\\p{L}])#[\\w\\p{L}\\-_]+#?", options: [])
    private static let emailRegex = try? NSRegularExpression(pattern: "[A-Z0-9a-z._%+-]{1,64}@[A-Za-z0-9.-]{1,253}\\.[A-Za-z]{2,63}", options: [])
    private static let dataDetector = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.link.rawValue | NSTextCheckingResult.CheckingType.phoneNumber.rawValue
    )

    public static func detectEntities(in string: String, options: BSTextEntityOptions = .social) -> [BSTextEntityMatch] {
        guard !string.isEmpty else { return [] }
        let nsStr = string as NSString
        let fullRange = NSRange(location: 0, length: nsStr.length)

        var candidates: [(priority: Int, match: BSTextEntityMatch)] = []
        var detectedEmailViaDataDetector = false

        if options.contains(.url) || options.contains(.phone) || options.contains(.email) {
            dataDetector?.enumerateMatches(in: string, options: [], range: fullRange) { result, _, _ in
                guard let result = result else { return }
                let r = result.range
                guard r.location != NSNotFound, r.length > 0 else { return }
                let text = nsStr.substring(with: r)
                if result.resultType == .link {
                    if let scheme = result.url?.scheme?.lowercased(), scheme == "mailto" {
                        if options.contains(.email) {
                            detectedEmailViaDataDetector = true
                            candidates.append((0, BSTextEntityMatch(kind: .email, value: text, range: r)))
                        }
                    } else if options.contains(.url) {
                        candidates.append((0, BSTextEntityMatch(kind: .url, value: text, range: r)))
                    }
                } else if result.resultType == .phoneNumber, options.contains(.phone) {
                    candidates.append((1, BSTextEntityMatch(kind: .phone, value: text, range: r)))
                }
            }
        }

        if options.contains(.email), !detectedEmailViaDataDetector, string.utf8.contains(UInt8(ascii: "@")) {
            emailRegex?.enumerateMatches(in: string, options: [], range: fullRange) { result, _, _ in
                guard let r = result?.range, r.location != NSNotFound, r.length > 0 else { return }
                candidates.append((0, BSTextEntityMatch(kind: .email, value: nsStr.substring(with: r), range: r)))
            }
        }

        if options.contains(.mention) {
            mentionRegex?.enumerateMatches(in: string, options: [], range: fullRange) { result, _, _ in
                guard let r = result?.range, r.location != NSNotFound, r.length > 0 else { return }
                candidates.append((2, BSTextEntityMatch(kind: .mention, value: nsStr.substring(with: r), range: r)))
            }
        }

        if options.contains(.hashtag) {
            hashtagRegex?.enumerateMatches(in: string, options: [], range: fullRange) { result, _, _ in
                guard let r = result?.range, r.location != NSNotFound, r.length > 0 else { return }
                candidates.append((3, BSTextEntityMatch(kind: .hashtag, value: nsStr.substring(with: r), range: r)))
            }
        }

        // Sort by priority, then earlier location, then longer match.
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
}
