//
//  BSRenderTelemetry.swift
//  BSTextCore
//
//  Privacy-safe OSSignposter, Logger, and injectable telemetry sink for layout and tile rendering.
//

import Foundation
import os

public enum BSLayoutFallbackReason: String, Hashable, Sendable {
    case incrementalDisabled
    case customPath
    case exclusionPaths
    case verticalForm
    case customLineModifier
}

public enum BSRenderModeKind: String, Hashable, Sendable {
    case single
    case tiled
}

/// Privacy-safe render/layout telemetry sample (never contains text content, URLs, or user identifiers).
public struct BSRenderTelemetrySample: Hashable, Sendable {
    public var dirtyParagraphCount: Int
    public var totalParagraphCount: Int
    public var layoutDurationMs: Double
    public var fallbackReason: BSLayoutFallbackReason?
    public var renderMode: BSRenderModeKind
    public var tileDurationMs: Double?
    public var cancelledTileCount: Int
    public var tileCacheBytes: Int
    public var layoutCacheHitRate: Double
    public var executorQueueDepth: Int

    public init(
        dirtyParagraphCount: Int = 0,
        totalParagraphCount: Int = 0,
        layoutDurationMs: Double = 0,
        fallbackReason: BSLayoutFallbackReason? = nil,
        renderMode: BSRenderModeKind = .single,
        tileDurationMs: Double? = nil,
        cancelledTileCount: Int = 0,
        tileCacheBytes: Int = 0,
        layoutCacheHitRate: Double = 0,
        executorQueueDepth: Int = 0
    ) {
        self.dirtyParagraphCount = dirtyParagraphCount
        self.totalParagraphCount = totalParagraphCount
        self.layoutDurationMs = layoutDurationMs
        self.fallbackReason = fallbackReason
        self.renderMode = renderMode
        self.tileDurationMs = tileDurationMs
        self.cancelledTileCount = cancelledTileCount
        self.tileCacheBytes = tileCacheBytes
        self.layoutCacheHitRate = layoutCacheHitRate
        self.executorQueueDepth = executorQueueDepth
    }
}

public protocol BSRenderTelemetrySink: AnyObject, Sendable {
    func didRecordRenderTelemetry(_ sample: BSRenderTelemetrySample)
}

/// Thread-safe observability hub for BSTextCore and BSTextRender.
public enum BSRenderTelemetry {
    private static let sinkLock = OSAllocatedUnfairLock<(any BSRenderTelemetrySink)?>(initialState: nil)

    public static var sink: (any BSRenderTelemetrySink)? {
        get { sinkLock.withLock { $0 } }
        set { sinkLock.withLock { $0 = newValue } }
    }

    package static let signposter = OSSignposter(subsystem: "com.BlueSky.BSText.Render", category: "LayoutAndTiles")
    package static let logger = Logger(subsystem: "com.BlueSky.BSText.Render", category: "Diagnostics")

    public static func emit(_ sample: BSRenderTelemetrySample) {
        let current = sinkLock.withLock { $0 }
        current?.didRecordRenderTelemetry(sample)
    }

    public static func logFallback(_ reason: BSLayoutFallbackReason, textLength: Int) {
        logger.debug("Layout incremental fallback reason=\(reason.rawValue, privacy: .public) textUTF16Length=\(textLength, privacy: .public)")
    }

    public static func logTileOOMRetry(row: Int, column: Int, scale: CGFloat) {
        logger.warning("Tile allocation retry after cache eviction row=\(row, privacy: .public) column=\(column, privacy: .public) scale=\(scale, privacy: .public)")
    }

    public static func logScaleUnspecified() {
        logger.debug("Display scale read before initialization; falling back to 1.0")
    }
}
