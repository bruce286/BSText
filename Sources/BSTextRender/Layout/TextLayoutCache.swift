//
//  TextLayoutCache.swift
//  BSText
//
//  Bounded, safety-checked LRU layout cache for pure text & geometry-safe layouts.
//  Enforces strict exclusions:
//   - Texts exceeding `maxCharacterLength` (default 6,000 UTF-16 code units)
//   - Layouts containing UIView/CALayer attachments (cannot be shared across views)
//   - Layouts containing highlight closures (would route taps to the wrong host cell)
//   - Containers with custom CGPath, exclusionPaths, or custom linePositionModifier
//

import BSTextCore
import UIKit

/// Immutable, hashable snapshot of layout-affecting `TextContainer` properties.
public struct BSTextContainerSnapshot: Hashable, Sendable {
    public let width: Int
    public let height: Int
    public let insetTop: Int
    public let insetLeft: Int
    public let insetBottom: Int
    public let insetRight: Int
    public let maximumNumberOfRows: Int
    public let truncationType: Int
    public let isVerticalForm: Bool
    public let pathFillEvenOdd: Bool
    public let displayScale: Int
    public let userInterfaceStyle: Int
    public let layoutDirection: Int
    public let contentSizeCategory: String
    public let truncationTokenKey: Int

    public init(
        container: TextContainer,
        displayScale: CGFloat = TextUtilities.textScreenScale,
        userInterfaceStyle: UIUserInterfaceStyle = .unspecified,
        layoutDirection: UIUserInterfaceLayoutDirection = .leftToRight,
        contentSizeCategory: UIContentSizeCategory = .large
    ) {
        let scale = max(displayScale, 1)
        func quantize(_ value: CGFloat) -> Int {
            guard value.isFinite else { return Int.max / 2 }
            let clamped = max(min(value, 1_000_000), -1_000_000)
            return Int((clamped * scale).rounded())
        }
        self.width = quantize(container.size.width)
        self.height = quantize(container.size.height)
        self.insetTop = quantize(container.insets.top)
        self.insetLeft = quantize(container.insets.left)
        self.insetBottom = quantize(container.insets.bottom)
        self.insetRight = quantize(container.insets.right)
        self.maximumNumberOfRows = container.maximumNumberOfRows
        self.truncationType = container.truncationType.rawValue
        self.isVerticalForm = container.isVerticalForm
        self.pathFillEvenOdd = container.pathFillEvenOdd
        self.displayScale = Int((scale * 100).rounded())
        self.userInterfaceStyle = userInterfaceStyle.rawValue
        self.layoutDirection = layoutDirection.rawValue
        self.contentSizeCategory = contentSizeCategory.rawValue
        self.truncationTokenKey = container.truncationToken?.hashValue ?? 0
    }

    public static func == (lhs: BSTextContainerSnapshot, rhs: BSTextContainerSnapshot) -> Bool {
        return lhs.width == rhs.width
            && lhs.height == rhs.height
            && lhs.insetTop == rhs.insetTop
            && lhs.insetLeft == rhs.insetLeft
            && lhs.insetBottom == rhs.insetBottom
            && lhs.insetRight == rhs.insetRight
            && lhs.maximumNumberOfRows == rhs.maximumNumberOfRows
            && lhs.truncationType == rhs.truncationType
            && lhs.isVerticalForm == rhs.isVerticalForm
            && lhs.pathFillEvenOdd == rhs.pathFillEvenOdd
            && lhs.displayScale == rhs.displayScale
            && lhs.layoutDirection == rhs.layoutDirection
            && lhs.contentSizeCategory == rhs.contentSizeCategory
            && lhs.truncationTokenKey == rhs.truncationTokenKey
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(width)
        hasher.combine(height)
        hasher.combine(insetTop)
        hasher.combine(insetLeft)
        hasher.combine(insetBottom)
        hasher.combine(insetRight)
        hasher.combine(maximumNumberOfRows)
        hasher.combine(truncationType)
        hasher.combine(isVerticalForm)
        hasher.combine(pathFillEvenOdd)
        hasher.combine(displayScale)
        // Intentionally omit `userInterfaceStyle`: dynamic colors resolve at draw time without altering metrics.
        hasher.combine(layoutDirection)
        hasher.combine(contentSizeCategory)
        hasher.combine(truncationTokenKey)
    }
}

private final class LayoutCacheKey: NSObject {
    let text: NSAttributedString
    let range: NSRange
    let truncationToken: NSAttributedString?
    let snapshot: BSTextContainerSnapshot
    private let computedHash: Int

    init(
        text: NSAttributedString,
        range: NSRange,
        truncationToken: NSAttributedString?,
        snapshot: BSTextContainerSnapshot
    ) {
        self.text = text
        self.range = range
        self.truncationToken = (truncationToken?.copy() as? NSAttributedString) ?? truncationToken
        self.snapshot = snapshot
        var hasher = Hasher()
        hasher.combine(text.length)
        hasher.combine(range.location)
        hasher.combine(range.length)
        hasher.combine(text.string)
        hasher.combine(self.truncationToken?.length ?? 0)
        hasher.combine(self.truncationToken?.string ?? "")
        hasher.combine(snapshot)
        self.computedHash = hasher.finalize()
        super.init()
    }

    override var hash: Int { computedHash }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? LayoutCacheKey else { return false }
        if self === other { return true }
        let tokensEqual: Bool
        switch (truncationToken, other.truncationToken) {
        case (nil, nil):
            tokensEqual = true
        case let (lhs?, rhs?):
            tokensEqual = lhs.isEqual(to: rhs)
        default:
            tokensEqual = false
        }
        return computedHash == other.computedHash
            && range == other.range
            && snapshot == other.snapshot
            && tokensEqual
            && text.isEqual(to: other.text)
    }
}

/// Bounded cost-based cache for safe `TextLayout` reuse (e.g. scrolling feeds & SwiftUI sizing probes).
public final class BSTextLayoutCache: @unchecked Sendable {
    public static let shared = BSTextLayoutCache()

    private let configLock = NSLock()
    private var _maxCharacterLength: Int = 6_000
    private var _isEnabled: Bool = true

    /// Maximum UTF-16 length eligible for caching. Very long documents bypass shared caching.
    public var maxCharacterLength: Int {
        get {
            configLock.lock()
            let value = _maxCharacterLength
            configLock.unlock()
            return value
        }
        set {
            configLock.lock()
            _maxCharacterLength = newValue
            configLock.unlock()
        }
    }

    /// Global toggle to enable or disable shared layout caching.
    public var isEnabled: Bool {
        get {
            configLock.lock()
            let value = _isEnabled
            configLock.unlock()
            return value
        }
        set {
            configLock.lock()
            _isEnabled = newValue
            configLock.unlock()
        }
    }

    private let cache = NSCache<LayoutCacheKey, TextLayout>()

    public init(totalCostLimit: Int = 50_000, countLimit: Int = 500) {
        cache.totalCostLimit = totalCostLimit
        cache.countLimit = countLimit
    }

    public func removeAll() {
        cache.removeAllObjects()
    }

    /// Returns true if the text/container pair satisfies all cache safety invariants.
    public func isEligible(container: TextContainer, text: NSAttributedString, range: NSRange) -> Bool {
        guard isEnabled else { return false }
        let length = range.length > 0 ? range.length : text.length
        guard length > 0, length <= maxCharacterLength else { return false }
        guard container.path == nil else { return false }
        guard (container.exclusionPaths?.isEmpty ?? true) else { return false }
        guard container.linePositionModifier == nil else { return false }

        let safeRange = range.length > 0 ? range : NSRange(location: 0, length: text.length)
        guard safeRange.location >= 0,
              safeRange.length >= 0,
              safeRange.location <= text.length,
              safeRange.length <= text.length - safeRange.location else {
            return false
        }

        let isSlice = safeRange.location != 0 || safeRange.length != text.length
        if isSlice && text.length > maxCharacterLength {
            return false
        }

        func containsUnsafeAttributes(_ attributed: NSAttributedString, in scanRange: NSRange) -> Bool {
            var unsafe = false
            attributed.enumerateAttributes(in: scanRange, options: []) { attrs, _, stop in
                if let attachment = attrs[.bsAttachment] as? TextAttachment {
                    if attachment.content is UIView || attachment.content is CALayer {
                        unsafe = true
                        stop.pointee = true
                        return
                    }
                }
                if let highlight = attrs[.bsHighlight] as? TextHighlight {
                    if highlight.tapAction != nil || highlight.longPressAction != nil {
                        unsafe = true
                        stop.pointee = true
                        return
                    }
                }
            }
            return unsafe
        }

        // Exclude layouts containing UIView/CALayer attachments or highlight closures.
        if containsUnsafeAttributes(text, in: safeRange) {
            return false
        }
        if let token = container.truncationToken, token.length > 0 {
            if containsUnsafeAttributes(token, in: NSRange(location: 0, length: token.length)) {
                return false
            }
        }
        return true
    }

    /// Returns a cached `TextLayout` if eligible and present, otherwise computes and stores it safely.
    public func layout(
        container: TextContainer,
        text: NSAttributedString,
        range: NSRange? = nil,
        displayScale: CGFloat = TextUtilities.textScreenScale,
        userInterfaceStyle: UIUserInterfaceStyle = .unspecified,
        layoutDirection: UIUserInterfaceLayoutDirection = .leftToRight,
        contentSizeCategory: UIContentSizeCategory = .large
    ) -> TextLayout? {
        let resolvedRange = range ?? NSRange(location: 0, length: text.length)
        guard isEligible(container: container, text: text, range: resolvedRange) else {
            return TextLayout(container: container, text: text, range: resolvedRange)
        }

        let cacheText: NSAttributedString
        let cacheRange: NSRange
        if resolvedRange.location == 0 && resolvedRange.length > 0 && resolvedRange.length < text.length {
            let prefix = text.attributedSubstring(from: resolvedRange)
            cacheText = (prefix.copy() as? NSAttributedString) ?? prefix
            cacheRange = NSRange(location: 0, length: cacheText.length)
        } else {
            cacheText = (text.copy() as? NSAttributedString) ?? text
            cacheRange = resolvedRange
        }
        let snapshot = BSTextContainerSnapshot(
            container: container,
            displayScale: displayScale,
            userInterfaceStyle: userInterfaceStyle,
            layoutDirection: layoutDirection,
            contentSizeCategory: contentSizeCategory
        )
        let key = LayoutCacheKey(
            text: cacheText,
            range: cacheRange,
            truncationToken: container.truncationToken,
            snapshot: snapshot
        )
        if let cached = cache.object(forKey: key) {
            return cached
        }

        guard let created = TextLayout(container: container, text: cacheText, range: cacheRange) else {
            return nil
        }
        let cost = max(1, cacheRange.length + created.lines.count * 16)
        cache.setObject(created, forKey: key, cost: cost)
        return created
    }
}
