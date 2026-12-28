//
//  BSLayoutConfiguration.swift
//  BSTextCore
//
//  Thread-safe runtime configuration switches and budgets for the 3.0 layout engine.
//

import Foundation
import os

/// Global layout configuration backed by `OSAllocatedUnfairLock`.
public enum BSLayoutConfiguration {
    private struct State: Sendable {
        var enableParagraphIncrementalLayout: Bool = true
        var layoutCacheByteLimit: Int = 16 * 1024 * 1024
        var layoutCacheCountLimit: Int = 500
        var layoutCacheMaxCharacterLength: Int = 6_000
    }

    private static let storage = OSAllocatedUnfairLock<State>(initialState: State())

    public static var enableParagraphIncrementalLayout: Bool {
        get { storage.withLock { $0.enableParagraphIncrementalLayout } }
        set { storage.withLock { $0.enableParagraphIncrementalLayout = newValue } }
    }

    public static var layoutCacheByteLimit: Int {
        get { storage.withLock { $0.layoutCacheByteLimit } }
        set { storage.withLock { $0.layoutCacheByteLimit = max(0, newValue) } }
    }

    public static var layoutCacheCountLimit: Int {
        get { storage.withLock { $0.layoutCacheCountLimit } }
        set { storage.withLock { $0.layoutCacheCountLimit = max(0, newValue) } }
    }

    public static var layoutCacheMaxCharacterLength: Int {
        get { storage.withLock { $0.layoutCacheMaxCharacterLength } }
        set { storage.withLock { $0.layoutCacheMaxCharacterLength = max(0, newValue) } }
    }

    public static func resetToDefaults() {
        storage.withLock { $0 = State() }
    }
}
