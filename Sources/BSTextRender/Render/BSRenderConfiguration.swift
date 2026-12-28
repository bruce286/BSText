//
//  BSRenderConfiguration.swift
//  BSTextRender
//
//  Thread-safe runtime configuration for viewport tiled rendering and bounded executors.
//

import Foundation
import CoreGraphics
import os

/// Global runtime configuration controlling viewport tiling, cache caps, and executor concurrency.
public enum BSRenderConfiguration {
    private struct State: Sendable {
        var enableViewportTiling: Bool = true
        var singleBitmapMaxDimension: CGFloat = 8_192
        var singleBitmapMaxPixels: CGFloat = 16_777_216
        var tileWideGridThresholdPixels: CGFloat = 2_048
        var tileBandHeightPoints: CGFloat = 256
        var tilePrefetchBands: Int = 1
        var maxConcurrentRenderTasks: Int = min(max(ProcessInfo.processInfo.activeProcessorCount - 1, 1), 4)
        var perContainerTileByteLimit: Int = 32 * 1024 * 1024
        var globalTileCacheByteLimit: Int = 64 * 1024 * 1024
        var prefersExtendedRange: Bool = false
    }

    private static let storage = OSAllocatedUnfairLock<State>(initialState: State())

    /// Enables viewport band tiling when layer backing stores exceed single-bitmap thresholds.
    /// Setting this to `false` clears `BSTiledBitmapCache.shared` immediately.
    public static var enableViewportTiling: Bool {
        get { storage.withLock { $0.enableViewportTiling } }
        set {
            let becameDisabled = storage.withLock { state -> Bool in
                state.enableViewportTiling = newValue
                return !newValue
            }
            if becameDisabled {
                BSTiledBitmapCache.shared.removeAll()
            }
        }
    }

    public static var singleBitmapMaxDimension: CGFloat {
        get { storage.withLock { $0.singleBitmapMaxDimension } }
        set { storage.withLock { $0.singleBitmapMaxDimension = max(1, newValue) } }
    }

    public static var singleBitmapMaxPixels: CGFloat {
        get { storage.withLock { $0.singleBitmapMaxPixels } }
        set { storage.withLock { $0.singleBitmapMaxPixels = max(1, newValue) } }
    }

    public static var tileWideGridThresholdPixels: CGFloat {
        get { storage.withLock { $0.tileWideGridThresholdPixels } }
        set { storage.withLock { $0.tileWideGridThresholdPixels = max(256, newValue) } }
    }

    public static var tileBandHeightPoints: CGFloat {
        get { storage.withLock { $0.tileBandHeightPoints } }
        set { storage.withLock { $0.tileBandHeightPoints = max(32, newValue) } }
    }

    public static var tilePrefetchBands: Int {
        get { storage.withLock { $0.tilePrefetchBands } }
        set { storage.withLock { $0.tilePrefetchBands = max(0, newValue) } }
    }

    public static var maxConcurrentRenderTasks: Int {
        get { storage.withLock { $0.maxConcurrentRenderTasks } }
        set { storage.withLock { $0.maxConcurrentRenderTasks = max(1, newValue) } }
    }

    public static var perContainerTileByteLimit: Int {
        get { storage.withLock { $0.perContainerTileByteLimit } }
        set { storage.withLock { $0.perContainerTileByteLimit = max(0, newValue) } }
    }

    public static var globalTileCacheByteLimit: Int {
        get { storage.withLock { $0.globalTileCacheByteLimit } }
        set { storage.withLock { $0.globalTileCacheByteLimit = max(0, newValue) } }
    }

    public static var prefersExtendedRange: Bool {
        get { storage.withLock { $0.prefersExtendedRange } }
        set { storage.withLock { $0.prefersExtendedRange = newValue } }
    }

    public static func resetToDefaults() {
        storage.withLock { $0 = State() }
    }
}
