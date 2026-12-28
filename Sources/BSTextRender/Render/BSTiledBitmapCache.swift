//
//  BSTiledBitmapCache.swift
//  BSTextRender
//
//  Deterministic byte-budgeted LRU cache for rendered viewport tiles.
//

import BSTextCore
import CoreGraphics
import Foundation
import os

/// Unique cache key identifying a single rendered viewport tile band.
public struct BSTileKey: Hashable, Sendable {
    public let containerID: UUID
    public let snapshotID: UInt64
    public let column: Int
    public let row: Int
    public let scaleQuantized: Int
    public let colorScheme: BSTextRenderContext.ColorScheme
    public let extendedRange: Bool

    public init(
        containerID: UUID,
        snapshotID: UInt64,
        column: Int,
        row: Int,
        scaleQuantized: Int,
        colorScheme: BSTextRenderContext.ColorScheme,
        extendedRange: Bool
    ) {
        self.containerID = containerID
        self.snapshotID = snapshotID
        self.column = column
        self.row = row
        self.scaleQuantized = scaleQuantized
        self.colorScheme = colorScheme
        self.extendedRange = extendedRange
    }
}

/// Thread-safe deterministic byte LRU cache enforcing both per-container (32 MB) and global (64 MB) caps.
public final class BSTiledBitmapCache: Sendable {
    public static let shared = BSTiledBitmapCache()

    private struct Entry {
        let key: BSTileKey
        let image: CGImage
        let byteCost: Int
        var accessOrder: UInt64
    }

    private struct State {
        var entries: [BSTileKey: Entry] = [:]
        var containerBytes: [UUID: Int] = [:]
        var totalBytes: Int = 0
        var clock: UInt64 = 0
    }

    private let state = OSAllocatedUnfairLock<State>(uncheckedState: State())

    public init() {}

    public var currentByteCount: Int {
        state.withLockUnchecked { $0.totalBytes }
    }

    public var entryCount: Int {
        state.withLockUnchecked { $0.entries.count }
    }

    public func containerByteCount(for containerID: UUID) -> Int {
        state.withLockUnchecked { $0.containerBytes[containerID] ?? 0 }
    }

    public func image(for key: BSTileKey) -> CGImage? {
        state.withLockUnchecked { s in
            guard var entry = s.entries[key] else { return nil }
            s.clock &+= 1
            entry.accessOrder = s.clock
            s.entries[key] = entry
            return entry.image
        }
    }

    public func insert(_ image: CGImage, for key: BSTileKey, byteCost: Int? = nil) {
        let resolvedCost = max(1, byteCost ?? (image.bytesPerRow * image.height))
        let perContainerLimit = BSRenderConfiguration.perContainerTileByteLimit
        let globalLimit = BSRenderConfiguration.globalTileCacheByteLimit
        guard perContainerLimit > 0, globalLimit > 0,
              resolvedCost <= perContainerLimit, resolvedCost <= globalLimit else {
            return
        }

        state.withLockUnchecked { s in
            if let existing = s.entries.removeValue(forKey: key) {
                Self.subtractCost(existing, from: &s)
            }
            s.clock &+= 1
            let entry = Entry(key: key, image: image, byteCost: resolvedCost, accessOrder: s.clock)
            s.entries[key] = entry
            s.totalBytes += resolvedCost
            s.containerBytes[key.containerID, default: 0] += resolvedCost

            // Enforce per-container byte cap first.
            while (s.containerBytes[key.containerID] ?? 0) > perContainerLimit {
                guard let victimKey = Self.oldestKey(in: s, matching: { $0.containerID == key.containerID && $0 != key }) else {
                    break
                }
                if let victim = s.entries.removeValue(forKey: victimKey) {
                    Self.subtractCost(victim, from: &s)
                }
            }

            // Enforce global byte cap.
            while s.totalBytes > globalLimit {
                guard let victimKey = Self.oldestKey(in: s, matching: { $0 != key }) else {
                    break
                }
                if let victim = s.entries.removeValue(forKey: victimKey) {
                    Self.subtractCost(victim, from: &s)
                }
            }
        }
    }

    /// Evicts approximately the oldest half of cached entries (used during OOM retry recovery).
    public func evictHalf() {
        state.withLockUnchecked { s in
            let targetCount = max(1, s.entries.count / 2)
            let sortedKeys = s.entries.values
                .sorted { $0.accessOrder < $1.accessOrder }
                .prefix(targetCount)
                .map(\.key)
            for key in sortedKeys {
                if let victim = s.entries.removeValue(forKey: key) {
                    Self.subtractCost(victim, from: &s)
                }
            }
        }
    }

    public func removeContainer(_ containerID: UUID) {
        state.withLockUnchecked { s in
            let keysToRemove = s.entries.keys.filter { $0.containerID == containerID }
            for key in keysToRemove {
                if let victim = s.entries.removeValue(forKey: key) {
                    Self.subtractCost(victim, from: &s)
                }
            }
            s.containerBytes.removeValue(forKey: containerID)
        }
    }

    /// Drops all cached tiles not present in `preserving` (keeps visible viewport crisp on memory warning).
    public func purgeOffscreen(preserving visibleKeys: Set<BSTileKey>) {
        state.withLockUnchecked { s in
            let keysToRemove = s.entries.keys.filter { !visibleKeys.contains($0) }
            for key in keysToRemove {
                if let victim = s.entries.removeValue(forKey: key) {
                    Self.subtractCost(victim, from: &s)
                }
            }
        }
    }

    public func removeAll() {
        state.withLockUnchecked { s in
            s.entries.removeAll()
            s.containerBytes.removeAll()
            s.totalBytes = 0
        }
    }

    private static func oldestKey(in s: State, matching predicate: (BSTileKey) -> Bool) -> BSTileKey? {
        var bestKey: BSTileKey?
        var bestOrder: UInt64 = .max
        for entry in s.entries.values where predicate(entry.key) {
            if entry.accessOrder < bestOrder {
                bestOrder = entry.accessOrder
                bestKey = entry.key
            }
        }
        return bestKey
    }

    private static func subtractCost(_ entry: Entry, from s: inout State) {
        s.totalBytes = max(0, s.totalBytes - entry.byteCost)
        let remaining = (s.containerBytes[entry.key.containerID] ?? 0) - entry.byteCost
        if remaining > 0 {
            s.containerBytes[entry.key.containerID] = remaining
        } else {
            s.containerBytes.removeValue(forKey: entry.key.containerID)
        }
    }
}
