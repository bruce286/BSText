//
//  BSViewportTiledRenderer.swift
//  BSTextRender
//
//  Native-scale viewport band/grid tiled renderer eliminating oversized backing-store OOM.
//

import BSTextCore
import CoreGraphics
import Foundation
import QuartzCore
import UIKit
import os

/// Resolved rendering strategy for a given container point size and render context.
public enum BSRenderMode: Equatable, Sendable {
    case singleBackingStore(effectiveScale: CGFloat)
    case viewportTiled(tileWidthPoints: CGFloat, tileHeightPoints: CGFloat)
}

/// Geometry and priority metadata describing a single viewport tile to render.
public struct BSTileBandDescriptor: Hashable, Sendable {
    public let column: Int
    public let row: Int
    public let rect: CGRect
    public let isPrefetch: Bool
    public let distanceToViewportCenter: CGFloat

    public init(
        column: Int,
        row: Int,
        rect: CGRect,
        isPrefetch: Bool,
        distanceToViewportCenter: CGFloat
    ) {
        self.column = column
        self.row = row
        self.rect = rect
        self.isPrefetch = isPrefetch
        self.distanceToViewportCenter = distanceToViewportCenter
    }
}

/// Stateless renderer deciding single-bitmap vs. viewport-tiled mode and drawing native-scale tile bands.
public enum BSViewportTiledRenderer {

    /// Decides whether a container renders into one backing store or into native-scale viewport tiles.
    public static func resolveMode(for size: CGSize, context: BSTextRenderContext) -> BSRenderMode {
        let baseScale = max(context.displayScale.isFinite ? context.displayScale : 1, 0.01)
        let maxDim = BSRenderConfiguration.singleBitmapMaxDimension
        let maxPixels = BSRenderConfiguration.singleBitmapMaxPixels

        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
            return .singleBackingStore(effectiveScale: baseScale)
        }

        let pixelWidth = size.width * baseScale
        let pixelHeight = size.height * baseScale
        let pixelArea = pixelWidth * pixelHeight
        let exceedsSingle = pixelWidth > maxDim || pixelHeight > maxDim || pixelArea > maxPixels

        if !exceedsSingle {
            return .singleBackingStore(effectiveScale: baseScale)
        }

        guard BSRenderConfiguration.enableViewportTiling else {
            let clamped = TextAsyncLayer.clampedRenderScale(
                for: size,
                requestedScale: baseScale,
                maxPixels: maxPixels,
                maxDimension: maxDim
            )
            return .singleBackingStore(effectiveScale: clamped)
        }

        let bandHeight = max(32, BSRenderConfiguration.tileBandHeightPoints)
        let wideThreshold = BSRenderConfiguration.tileWideGridThresholdPixels
        let tileWidth = pixelWidth > wideThreshold ? bandHeight : size.width
        return .viewportTiled(tileWidthPoints: tileWidth, tileHeightPoints: bandHeight)
    }

    /// Generates visible and prefetch tile descriptors intersecting `visibleRect`, sorted nearest-center first.
    public static func tileGrid(
        for containerSize: CGSize,
        visibleRect: CGRect,
        tileSize: CGSize,
        prefetchBands: Int = BSRenderConfiguration.tilePrefetchBands
    ) -> [BSTileBandDescriptor] {
        guard containerSize.width > 0, containerSize.height > 0,
              tileSize.width > 0, tileSize.height > 0 else {
            return []
        }
        let maxColumns = max(1, Int(ceil(containerSize.width / tileSize.width)))
        let maxRows = max(1, Int(ceil(containerSize.height / tileSize.height)))

        let clampedVisible = visibleRect.intersection(CGRect(origin: .zero, size: containerSize))
        guard !clampedVisible.isNull, !clampedVisible.isEmpty else {
            return []
        }

        let visMinCol = max(0, Int(floor(clampedVisible.minX / tileSize.width)))
        let visMaxCol = min(maxColumns - 1, Int(floor(max(clampedVisible.minX, clampedVisible.maxX - 0.001) / tileSize.width)))
        let visMinRow = max(0, Int(floor(clampedVisible.minY / tileSize.height)))
        let visMaxRow = min(maxRows - 1, Int(floor(max(clampedVisible.minY, clampedVisible.maxY - 0.001) / tileSize.height)))

        let pad = max(0, prefetchBands)
        let startCol = max(0, visMinCol - pad)
        let endCol = min(maxColumns - 1, visMaxCol + pad)
        let startRow = max(0, visMinRow - pad)
        let endRow = min(maxRows - 1, visMaxRow + pad)

        let center = CGPoint(x: clampedVisible.midX, y: clampedVisible.midY)
        var descriptors = [BSTileBandDescriptor]()
        descriptors.reserveCapacity((endCol - startCol + 1) * (endRow - startRow + 1))

        for row in startRow...endRow {
            let y = CGFloat(row) * tileSize.height
            let h = min(tileSize.height, containerSize.height - y)
            guard h > 0 else { continue }
            for col in startCol...endCol {
                let x = CGFloat(col) * tileSize.width
                let w = min(tileSize.width, containerSize.width - x)
                guard w > 0 else { continue }
                let rect = CGRect(x: x, y: y, width: w, height: h)
                let isPrefetch = col < visMinCol || col > visMaxCol || row < visMinRow || row > visMaxRow
                let dx = rect.midX - center.x
                let dy = rect.midY - center.y
                let dist = sqrt(dx * dx + dy * dy)
                descriptors.append(BSTileBandDescriptor(
                    column: col,
                    row: row,
                    rect: rect,
                    isPrefetch: isPrefetch,
                    distanceToViewportCenter: dist
                ))
            }
        }

        descriptors.sort { lhs, rhs in
            if lhs.isPrefetch != rhs.isPrefetch {
                return !lhs.isPrefetch
            }
            if lhs.distanceToViewportCenter != rhs.distanceToViewportCenter {
                return lhs.distanceToViewportCenter < rhs.distanceToViewportCenter
            }
            if lhs.row != rhs.row { return lhs.row < rhs.row }
            return lhs.column < rhs.column
        }
        return descriptors
    }

    /// Renders a single tile band at 100% native `context.displayScale` with line clipping and OOM retry.
    public static func renderBand(
        bandRect: CGRect,
        row: Int = 0,
        column: Int = 0,
        layout: TextLayout,
        context renderContext: BSTextRenderContext,
        backgroundColor: CGColor? = nil,
        isOpaque: Bool = false,
        layoutOrigin: CGPoint = .zero,
        debugOption: TextDebugOption? = nil,
        isCancelled: (() -> Bool)? = nil
    ) -> CGImage? {
        guard bandRect.width > 0, bandRect.height > 0 else { return nil }
        if isCancelled?() == true { return nil }

        let scale = max(renderContext.displayScale, 1)
        let traits = traitCollection(from: renderContext)

        func makeBandImage() -> CGImage? {
            let format = UIGraphicsImageRendererFormat()
            format.scale = scale
            format.opaque = isOpaque
            format.preferredRange = renderContext.prefersExtendedRange ? .automatic : .standard
            let renderer = UIGraphicsImageRenderer(size: bandRect.size, format: format)
            let image = autoreleasepool {
                renderer.image { rendererContext in
                    let cg = rendererContext.cgContext
                    if isOpaque {
                        let localFill = CGRect(origin: .zero, size: bandRect.size)
                        cg.saveGState()
                        if backgroundColor == nil || (backgroundColor?.alpha ?? 0) < 1 {
                            cg.setFillColor(UIColor.white.cgColor)
                            cg.fill(localFill)
                        }
                        if let bg = backgroundColor {
                            cg.setFillColor(bg)
                            cg.fill(localFill)
                        }
                        cg.restoreGState()
                    }
                    cg.translateBy(x: -bandRect.origin.x, y: -bandRect.origin.y)
                    let clipRect = bandRect.insetBy(dx: -32, dy: -32)
                    let fullSize = CGSize(
                        width: max(bandRect.maxX, layout.container.size.width),
                        height: max(bandRect.maxY, layout.container.size.height)
                    )
                    layout.drawClipped(
                        in: cg,
                        size: fullSize,
                        point: layoutOrigin,
                        clipRect: clipRect,
                        resolvedTraitCollection: traits,
                        debug: debugOption,
                        cancel: isCancelled
                    )
                }
            }
            if isCancelled?() == true { return nil }
            return image.cgImage
        }

        var result = makeBandImage()
        if result == nil && isCancelled?() != true {
            BSTiledBitmapCache.shared.evictHalf()
            BSRenderTelemetry.logTileOOMRetry(row: row, column: column, scale: scale)
            result = makeBandImage()
        }
        return result
    }

    /// Renders a full layout by stitching horizontal tile bands together for exact RGBA parity testing.
    public static func renderStitchedForTesting(
        size: CGSize,
        layout: TextLayout,
        context renderContext: BSTextRenderContext,
        bandHeight: CGFloat = 128,
        backgroundColor: CGColor? = nil,
        isOpaque: Bool = false,
        layoutOrigin: CGPoint = .zero
    ) -> CGImage? {
        guard size.width > 0, size.height > 0, bandHeight > 0 else { return nil }
        let scale = max(renderContext.displayScale, 1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = isOpaque
        format.preferredRange = renderContext.prefersExtendedRange ? .automatic : .standard
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let stitched = renderer.image { rendererContext in
            let cg = rendererContext.cgContext
            let rows = max(1, Int(ceil(size.height / bandHeight)))
            for row in 0..<rows {
                let y = CGFloat(row) * bandHeight
                let h = min(bandHeight, size.height - y)
                let bandRect = CGRect(x: 0, y: y, width: size.width, height: h)
                guard let bandImage = renderBand(
                    bandRect: bandRect,
                    row: row,
                    column: 0,
                    layout: layout,
                    context: renderContext,
                    backgroundColor: backgroundColor,
                    isOpaque: isOpaque,
                    layoutOrigin: layoutOrigin
                ) else {
                    continue
                }
                cg.saveGState()
                cg.clip(to: bandRect)
                UIImage(cgImage: bandImage, scale: scale, orientation: .up).draw(in: bandRect)
                cg.restoreGState()
            }
        }
        return stitched.cgImage
    }

    private static func traitCollection(from context: BSTextRenderContext) -> UITraitCollection {
        let style: UIUserInterfaceStyle
        switch context.colorScheme {
        case .light: style = .light
        case .dark: style = .dark
        case .unspecified: style = .unspecified
        }
        let contrast: UIAccessibilityContrast
        switch context.contrast {
        case .high: contrast = .high
        case .standard: contrast = .normal
        case .unspecified: contrast = .unspecified
        }
        let direction: UITraitEnvironmentLayoutDirection = context.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        let traits: [UITraitCollection] = [
            UITraitCollection(displayScale: context.displayScale),
            UITraitCollection(userInterfaceStyle: style),
            UITraitCollection(accessibilityContrast: contrast),
            UITraitCollection(layoutDirection: direction),
            UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(rawValue: context.contentSizeCategory))
        ]
        return UITraitCollection(traitsFrom: traits)
    }
}

/// Main-actor host managing reusable `CALayer` tile bands, in-flight cancellation, and memory-warning eviction.
@MainActor
package final class BSTiledLayerHost {
    package let containerID = UUID()
    private weak var hostLayer: CALayer?
    private var generation: UInt64 = 0
    private var activeLayers: [BSTileKey: CALayer] = [:]
    private var layerPool: [CALayer] = []
    private var inFlightTokens: [BSTileKey: BSRenderTaskToken] = [:]
    private var lastVisibleKeys: Set<BSTileKey> = []
    private let memoryObserverStorage = OSAllocatedUnfairLock<NSObjectProtocol?>(uncheckedState: nil)

    package var activeBandCount: Int {
        activeLayers.count
    }

    package init(hostLayer: CALayer) {
        self.hostLayer = hostLayer
        let token = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleMemoryWarning()
            }
        }
        memoryObserverStorage.withLockUnchecked { $0 = token }
    }

    package func update(
        containerSize: CGSize,
        visibleRect: CGRect,
        tileSize: CGSize,
        layout: TextLayout,
        renderContext: BSTextRenderContext,
        backgroundColor: CGColor?,
        isOpaque: Bool,
        layoutOrigin: CGPoint,
        debugOption: TextDebugOption?
    ) {
        guard let hostLayer = hostLayer else { return }
        generation &+= 1
        let currentGen = generation

        let descriptors = BSViewportTiledRenderer.tileGrid(
            for: containerSize,
            visibleRect: visibleRect,
            tileSize: tileSize
        )

        var desiredKeys = Set<BSTileKey>()
        var visibleKeys = Set<BSTileKey>()
        let snapshotID = layout.snapshot.id
        let scaleQ = renderContext.scaleQuantized
        let scheme = renderContext.colorScheme
        let extended = renderContext.prefersExtendedRange

        var pendingRenders: [(BSTileKey, BSTileBandDescriptor)] = []
        pendingRenders.reserveCapacity(descriptors.count)

        for desc in descriptors {
            let key = BSTileKey(
                containerID: containerID,
                snapshotID: snapshotID,
                column: desc.column,
                row: desc.row,
                scaleQuantized: scaleQ,
                colorScheme: scheme,
                extendedRange: extended
            )
            desiredKeys.insert(key)
            if !desc.isPrefetch {
                visibleKeys.insert(key)
            }

            if let cached = BSTiledBitmapCache.shared.image(for: key) {
                mountLayer(for: key, frame: desc.rect, image: cached, scale: renderContext.displayScale, on: hostLayer)
            } else if inFlightTokens[key] == nil {
                pendingRenders.append((key, desc))
            }
        }

        // Cancel offscreen in-flight renders immediately.
        var cancelledCount = 0
        for (key, token) in inFlightTokens where !desiredKeys.contains(key) {
            token.cancel()
            inFlightTokens.removeValue(forKey: key)
            cancelledCount += 1
        }

        // Recycle offscreen tile sublayers back into the pool.
        let staleKeys = activeLayers.keys.filter { !desiredKeys.contains($0) }
        for key in staleKeys {
            if let tileLayer = activeLayers.removeValue(forKey: key) {
                tileLayer.contents = nil
                tileLayer.removeFromSuperlayer()
                layerPool.append(tileLayer)
            }
        }

        lastVisibleKeys = visibleKeys
        let containerIDCopy = containerID
        let bgBox = OSAllocatedUnfairLock<CGColor?>(uncheckedState: backgroundColor)
        let debugCopy = debugOption?.copy() as? TextDebugOption
        let cancelledCountSnapshot = cancelledCount
        let startTime = CFAbsoluteTimeGetCurrent()

        for (key, desc) in pendingRenders {
            let taskToken = BSRenderTaskToken()
            inFlightTokens[key] = taskToken
            let priority: BSRenderTaskPriority = desc.isPrefetch ? .prefetch : .userVisible

            BSBoundedRenderExecutor.shared.enqueue(priority: priority, token: taskToken) { [weak self] token in
                guard !token.isCancelled else { return }
                let bg = bgBox.withLockUnchecked { $0 }
                guard let rendered = BSViewportTiledRenderer.renderBand(
                    bandRect: desc.rect,
                    row: desc.row,
                    column: desc.column,
                    layout: layout,
                    context: renderContext,
                    backgroundColor: bg,
                    isOpaque: isOpaque,
                    layoutOrigin: layoutOrigin,
                    debugOption: debugCopy,
                    isCancelled: { token.isCancelled }
                ) else {
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            _ = self?.inFlightTokens.removeValue(forKey: key)
                        }
                    }
                    return
                }
                let cost = rendered.bytesPerRow * rendered.height
                BSTiledBitmapCache.shared.insert(rendered, for: key, byteCost: cost)
                let tileMs = (CFAbsoluteTimeGetCurrent() - startTime) * 1000.0
                let imgBox = OSAllocatedUnfairLock<CGImage>(uncheckedState: rendered)

                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self = self else { return }
                        self.inFlightTokens.removeValue(forKey: key)
                        guard self.generation == currentGen,
                              !token.isCancelled,
                              let hostLayer = self.hostLayer else {
                            return
                        }
                        self.mountLayer(
                            for: key,
                            frame: desc.rect,
                            image: imgBox.withLockUnchecked { $0 },
                            scale: renderContext.displayScale,
                            on: hostLayer
                        )
                        BSRenderTelemetry.emit(BSRenderTelemetrySample(
                            renderMode: .tiled,
                            tileDurationMs: tileMs,
                            cancelledTileCount: cancelledCountSnapshot,
                            tileCacheBytes: BSTiledBitmapCache.shared.currentByteCount,
                            executorQueueDepth: BSBoundedRenderExecutor.shared.approximateQueueDepth
                        ))
                    }
                }
            }
        }

        if cancelledCount > 0 && pendingRenders.isEmpty {
            BSRenderTelemetry.emit(BSRenderTelemetrySample(
                renderMode: .tiled,
                cancelledTileCount: cancelledCount,
                tileCacheBytes: BSTiledBitmapCache.shared.currentByteCount,
                executorQueueDepth: BSBoundedRenderExecutor.shared.approximateQueueDepth
            ))
        }
        _ = containerIDCopy
    }

    package func clear() {
        generation &+= 1
        for token in inFlightTokens.values {
            token.cancel()
        }
        inFlightTokens.removeAll()
        for tileLayer in activeLayers.values {
            tileLayer.contents = nil
            tileLayer.removeFromSuperlayer()
            layerPool.append(tileLayer)
        }
        activeLayers.removeAll()
        lastVisibleKeys.removeAll()
        BSTiledBitmapCache.shared.removeContainer(containerID)
    }

    private func mountLayer(
        for key: BSTileKey,
        frame: CGRect,
        image: CGImage,
        scale: CGFloat,
        on hostLayer: CALayer
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let tileLayer: CALayer
        if let existing = activeLayers[key] {
            tileLayer = existing
        } else {
            tileLayer = layerPool.popLast() ?? {
                let l = CALayer()
                l.actions = [
                    "contents": NSNull(),
                    "bounds": NSNull(),
                    "position": NSNull(),
                    "opacity": NSNull()
                ]
                return l
            }()
            activeLayers[key] = tileLayer
        }
        tileLayer.contentsScale = scale
        tileLayer.frame = frame
        tileLayer.contents = image
        if tileLayer.superlayer !== hostLayer {
            hostLayer.insertSublayer(tileLayer, at: 0)
        }
        CATransaction.commit()
    }

    private func handleMemoryWarning() {
        BSTiledBitmapCache.shared.purgeOffscreen(preserving: lastVisibleKeys)
    }

    deinit {
        if let observer = memoryObserverStorage.withLockUnchecked({ let old = $0; $0 = nil; return old }) {
            NotificationCenter.default.removeObserver(observer)
        }
        BSTiledBitmapCache.shared.removeContainer(containerID)
    }
}
