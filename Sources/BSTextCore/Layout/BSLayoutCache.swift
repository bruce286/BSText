//
//  BSLayoutCache.swift
//  BSTextCore
//
//  Deterministic byte-budget LRU cache for immutable `BSLayoutSnapshot` instances.
//

import Foundation
import os

/// Deterministic byte-budget LRU cache (never relies on `NSCache` non-deterministic eviction).
public final class BSLayoutCache: Sendable {
    public static let shared = BSLayoutCache()

    private struct CacheKey: Hashable {
        let text: NSAttributedString
        let container: BSContainerSpec
        let metricsKey: BSTextRenderContext
        let truncationToken: NSAttributedString?

        static func == (lhs: CacheKey, rhs: CacheKey) -> Bool {
            guard lhs.container == rhs.container,
                  lhs.metricsKey == rhs.metricsKey else {
                return false
            }
            switch (lhs.truncationToken, rhs.truncationToken) {
            case (nil, nil):
                break
            case let (lt?, rt?):
                if !lt.isEqual(to: rt) { return false }
            default:
                return false
            }
            return lhs.text.isEqual(to: rhs.text)
        }

        func hash(into hasher: inout Hasher) {
            hasher.combine(container)
            hasher.combine(metricsKey)
            hasher.combine(text.length)
            hasher.combine(text.string)
            if let token = truncationToken {
                hasher.combine(true)
                hasher.combine(token.length)
                hasher.combine(token.string)
            } else {
                hasher.combine(false)
            }
        }
    }

    private final class EntryNode {
        let key: CacheKey
        var snapshot: BSLayoutSnapshot
        var cost: Int
        var prev: EntryNode?
        var next: EntryNode?

        init(key: CacheKey, snapshot: BSLayoutSnapshot, cost: Int) {
            self.key = key
            self.snapshot = snapshot
            self.cost = cost
        }
    }

    private struct State {
        var byteLimit: Int
        var countLimit: Int
        var maxCharacterLength: Int
        var entries: [CacheKey: EntryNode] = [:]
        var head: EntryNode? // Most recently used
        var tail: EntryNode? // Least recently used
        var currentByteCount: Int = 0
        var hitCount: Int = 0
        var missCount: Int = 0
        var evictionCount: Int = 0
    }

    private let storage: OSAllocatedUnfairLock<State>

    public init(
        byteLimit: Int = BSLayoutConfiguration.layoutCacheByteLimit,
        countLimit: Int = BSLayoutConfiguration.layoutCacheCountLimit,
        maxCharacterLength: Int = BSLayoutConfiguration.layoutCacheMaxCharacterLength
    ) {
        self.storage = OSAllocatedUnfairLock(uncheckedState: State(
            byteLimit: max(0, byteLimit),
            countLimit: max(0, countLimit),
            maxCharacterLength: max(0, maxCharacterLength)
        ))
    }

    public var byteLimit: Int {
        get { storage.withLockUnchecked { $0.byteLimit } }
        set {
            storage.withLockUnchecked { state in
                state.byteLimit = max(0, newValue)
                Self.trim(&state)
            }
        }
    }

    public var countLimit: Int {
        get { storage.withLockUnchecked { $0.countLimit } }
        set {
            storage.withLockUnchecked { state in
                state.countLimit = max(0, newValue)
                Self.trim(&state)
            }
        }
    }

    public var maxCharacterLength: Int {
        get { storage.withLockUnchecked { $0.maxCharacterLength } }
        set { storage.withLockUnchecked { $0.maxCharacterLength = max(0, newValue) } }
    }

    public var currentByteCount: Int {
        storage.withLockUnchecked { $0.currentByteCount }
    }

    public var currentEntryCount: Int {
        storage.withLockUnchecked { $0.entries.count }
    }

    public var hitCount: Int {
        storage.withLockUnchecked { $0.hitCount }
    }

    public var missCount: Int {
        storage.withLockUnchecked { $0.missCount }
    }

    public var evictionCount: Int {
        storage.withLockUnchecked { $0.evictionCount }
    }

    public var hitRate: Double {
        storage.withLockUnchecked { state in
            let total = state.hitCount + state.missCount
            return total > 0 ? Double(state.hitCount) / Double(total) : 0
        }
    }

    public func removeAll() {
        storage.withLockUnchecked { state in
            state.entries.removeAll()
            state.head = nil
            state.tail = nil
            state.currentByteCount = 0
            state.hitCount = 0
            state.missCount = 0
            state.evictionCount = 0
        }
    }

    /// Returns a cached snapshot or computes & stores one when eligible (ignores `colorScheme`/`contrast`).
    public func snapshot(
        for text: NSAttributedString,
        container: BSContainerSpec,
        metrics: BSTextRenderContext = .default,
        truncationToken: NSAttributedString? = nil,
        range: NSRange? = nil
    ) -> BSLayoutSnapshot {
        let fullLength = text.length
        let resolvedRange: NSRange
        if let r = range,
           r.location != NSNotFound,
           r.location >= 0,
           r.length >= 0,
           r.location <= fullLength,
           r.length <= fullLength - r.location {
            resolvedRange = r
        } else {
            resolvedRange = NSRange(location: 0, length: fullLength)
        }

        let maxLen = storage.withLockUnchecked { $0.maxCharacterLength }
        let eligible = isEligible(
            text: text,
            resolvedRange: resolvedRange,
            container: container,
            truncationToken: truncationToken,
            maxCharacterLength: maxLen
        )
        guard eligible else {
            return BSParagraphLayoutEngine.layout(
                text: text,
                range: resolvedRange,
                container: container,
                metrics: metrics,
                truncationToken: truncationToken
            ).snapshot
        }

        let targetText: NSAttributedString
        if resolvedRange.location == 0 && resolvedRange.length == fullLength {
            targetText = (text.copy() as? NSAttributedString) ?? text
        } else {
            targetText = (text.attributedSubstring(from: resolvedRange).copy() as? NSAttributedString) ?? text.attributedSubstring(from: resolvedRange)
        }
        let copiedToken = truncationToken.map { ($0.copy() as? NSAttributedString) ?? $0 }
        let key = CacheKey(
            text: targetText,
            container: container,
            metricsKey: metrics.layoutMetricsKey,
            truncationToken: copiedToken
        )

        if let hit = storage.withLockUnchecked({ state -> BSLayoutSnapshot? in
            guard let node = state.entries[key] else {
                state.missCount += 1
                return nil
            }
            state.hitCount += 1
            Self.moveToHead(node, in: &state)
            return node.snapshot
        }) {
            return hit
        }

        let computed = BSParagraphLayoutEngine.layout(
            text: targetText,
            range: nil,
            container: container,
            metrics: metrics,
            truncationToken: copiedToken
        ).snapshot

        storage.withLockUnchecked { state in
            guard state.byteLimit > 0, state.countLimit > 0, computed.estimatedByteCost <= state.byteLimit else {
                return
            }
            if let existing = state.entries[key] {
                state.currentByteCount -= existing.cost
                existing.snapshot = computed
                existing.cost = computed.estimatedByteCost
                state.currentByteCount += existing.cost
                Self.moveToHead(existing, in: &state)
            } else {
                let node = EntryNode(key: key, snapshot: computed, cost: computed.estimatedByteCost)
                state.entries[key] = node
                state.currentByteCount += node.cost
                Self.insertAtHead(node, in: &state)
            }
            Self.trim(&state)
        }

        return computed
    }

    // MARK: - Eligibility Safety Exclusions

    private func isEligible(
        text: NSAttributedString,
        resolvedRange: NSRange,
        container: BSContainerSpec,
        truncationToken: NSAttributedString?,
        maxCharacterLength: Int
    ) -> Bool {
        if !container.isRectangularHorizontal {
            return false
        }
        if text.length > maxCharacterLength {
            return false
        }
        if containsUnsafeCacheAttribute(in: text, range: resolvedRange) {
            return false
        }
        if let token = truncationToken, token.length > 0 {
            if containsUnsafeCacheAttribute(in: token, range: NSRange(location: 0, length: token.length)) {
                return false
            }
        }
        return true
    }

    private func containsUnsafeCacheAttribute(in text: NSAttributedString, range: NSRange) -> Bool {
        guard range.length > 0 else { return false }
        var unsafe = false
        let viewClass: AnyClass? = NSClassFromString("UIView")
        let layerClass: AnyClass? = NSClassFromString("CALayer")
        let highlightKey = NSAttributedString.Key(rawValue: TextAttribute.textHighlightAttributeName)
        let attachmentKey = NSAttributedString.Key(rawValue: TextAttribute.textAttachmentAttributeName)

        text.enumerateAttributes(in: range, options: .longestEffectiveRangeNotRequired) { attrs, _, stop in
            if attrs[highlightKey] != nil {
                // Legacy TextHighlight objects may embed non-Sendable closures.
                unsafe = true
                stop.pointee = true
                return
            }
            if let attachment = attrs[attachmentKey] as? NSObject,
               attachment.responds(to: NSSelectorFromString("content")),
               let content = attachment.value(forKey: "content") as? NSObject {
                if let vc = viewClass, content.isKind(of: vc) {
                    unsafe = true
                    stop.pointee = true
                    return
                }
                if let lc = layerClass, content.isKind(of: lc) {
                    unsafe = true
                    stop.pointee = true
                    return
                }
            }
        }
        return unsafe
    }

    // MARK: - O(1) Doubly-Linked LRU Helpers

    private static func insertAtHead(_ node: EntryNode, in state: inout State) {
        node.prev = nil
        node.next = state.head
        state.head?.prev = node
        state.head = node
        if state.tail == nil {
            state.tail = node
        }
    }

    private static func moveToHead(_ node: EntryNode, in state: inout State) {
        if state.head === node { return }
        node.prev?.next = node.next
        node.next?.prev = node.prev
        if state.tail === node {
            state.tail = node.prev
        }
        node.prev = nil
        node.next = state.head
        state.head?.prev = node
        state.head = node
    }

    private static func trim(_ state: inout State) {
        while let tail = state.tail,
              (state.currentByteCount > state.byteLimit || state.entries.count > state.countLimit) {
            state.entries.removeValue(forKey: tail.key)
            state.currentByteCount -= tail.cost
            state.evictionCount += 1
            let newTail = tail.prev
            tail.prev = nil
            tail.next = nil
            newTail?.next = nil
            state.tail = newTail
            if newTail == nil {
                state.head = nil
            }
        }
    }
}
