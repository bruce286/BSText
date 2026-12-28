import CoreGraphics
import CoreText
import os
import UIKit
import XCTest
@testable import BSTextCore
@testable import BSTextRender
@testable import BSTextEditor
@testable import BSTextCompat

final class BSTextM3TiledEngineAndEditorTests: XCTestCase {

    override func tearDown() {
        BSRenderConfiguration.resetToDefaults()
        BSLayoutConfiguration.resetToDefaults()
        BSTiledBitmapCache.shared.removeAll()
        super.tearDown()
    }

    // MARK: - Helpers

    private func makeRichSample(paragraphs: Int) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for i in 0..<paragraphs {
            let line = "Line \(i): 富文本瓦片拼接测试 ABC 🚀 with border & shadow.\n"
            let piece = NSMutableAttributedString(string: line, attributes: [
                .font: UIFont.systemFont(ofSize: 15),
                .foregroundColor: UIColor.black
            ])
            if i.isMultiple(of: 3) {
                let border = TextBorder.border(with: .systemBlue.withAlphaComponent(0.15), cornerRadius: 3)
                piece.bs_set(textBorder: border, range: NSRange(location: 0, length: min(10, piece.length)))
            }
            if i.isMultiple(of: 4) {
                piece.bs_set(textShadow: TextShadow.shadowWithColor(.black.withAlphaComponent(0.3), offset: CGSize(width: 1, height: 1), radius: 2), range: NSRange(location: 0, length: min(12, piece.length)))
            }
            if i.isMultiple(of: 5) {
                piece.bs_set(textUnderline: TextDecoration.decoration(with: .single, width: 1, color: .systemRed), range: NSRange(location: 0, length: min(8, piece.length)))
            }
            result.append(piece)
        }
        return result
    }

    private func cgImageRGBA(_ image: CGImage) -> [UInt8] {
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { ptr in
            let ctx = CGContext(
                data: ptr.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return pixels
    }

    // MARK: - 1. Stitched Band Tiling Zero Pixel Diff vs Single Bitmap

    func testViewportTiledStitchedMatchesSingleBitmapByteForByteAt3x() throws {
        let sample = makeRichSample(paragraphs: 20)
        let size = CGSize(width: 300, height: 420)
        let layout = try XCTUnwrap(TextLayout(containerSize: size, text: sample))
        let context = BSTextRenderContext(displayScale: 3, colorScheme: .light)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = true
        format.preferredRange = .standard
        let singleImage = UIGraphicsImageRenderer(size: size, format: format).image { rendererCtx in
            let ctx = rendererCtx.cgContext
            ctx.setFillColor(UIColor.white.cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))
            layout.drawClipped(
                in: ctx,
                size: size,
                point: .zero,
                clipRect: CGRect(origin: .zero, size: size),
                resolvedTraitCollection: UITraitCollection(userInterfaceStyle: .light),
                debug: nil,
                cancel: nil
            )
        }
        let stitchedImage = try XCTUnwrap(BSViewportTiledRenderer.renderStitchedForTesting(
            size: size,
            layout: layout,
            context: context,
            bandHeight: 128,
            backgroundColor: UIColor.white.cgColor,
            isOpaque: true
        ))

        let singleCG = try XCTUnwrap(singleImage.cgImage)
        XCTAssertEqual(stitchedImage.width, singleCG.width)
        XCTAssertEqual(stitchedImage.height, singleCG.height)
        XCTAssertEqual(cgImageRGBA(stitchedImage), cgImageRGBA(singleCG), "Stitched 3x tile bands must match single bitmap byte-for-byte")
    }

    // MARK: - 2. 390 x 20,000pt @3x Viewport Tiling & Memory Caps

    func test390x20000At3xViewportTilingNativeScaleAndMemoryCaps() throws {
        BSRenderConfiguration.enableViewportTiling = true
        let size = CGSize(width: 390, height: 20_000)
        let context = BSTextRenderContext(displayScale: 3, colorScheme: .light)

        let mode = BSViewportTiledRenderer.resolveMode(for: size, context: context)
        guard case let .viewportTiled(tileWidth, tileHeight) = mode else {
            return XCTFail("Expected viewportTiled mode for 390x20000@3x, got \(mode)")
        }
        XCTAssertEqual(tileWidth, 390, accuracy: 0.01)
        XCTAssertEqual(tileHeight, 256, accuracy: 0.01)

        // Rapid viewport jumps: top -> bottom -> middle
        let sample = makeRichSample(paragraphs: 60)
        let layout = try XCTUnwrap(TextLayout(containerSize: size, text: sample))
        let containerID = UUID()
        let cache = BSTiledBitmapCache.shared
        cache.removeAll()

        for yOffset in [CGFloat(0), CGFloat(19_156), CGFloat(9_600)] {
            let visible = CGRect(x: 0, y: yOffset, width: 390, height: 844)
            let bands = BSViewportTiledRenderer.tileGrid(
                for: size,
                visibleRect: visible,
                tileSize: CGSize(width: tileWidth, height: tileHeight),
                prefetchBands: BSRenderConfiguration.tilePrefetchBands
            )
            for band in bands {
                if let img = BSViewportTiledRenderer.renderBand(
                    bandRect: band.rect,
                    layout: layout,
                    context: context,
                    backgroundColor: UIColor.white.cgColor,
                    isOpaque: true,
                    layoutOrigin: .zero,
                    debugOption: nil,
                    isCancelled: { false }
                ) {
                    XCTAssertEqual(img.width, 1170, "Tile must keep native 3x width (390 * 3 = 1170px)")
                    XCTAssertLessThanOrEqual(img.height, 768, "Tile band must not exceed 256 * 3 = 768px")
                    let key = BSTileKey(
                        containerID: containerID,
                        snapshotID: layout.snapshot.id,
                        column: band.column,
                        row: band.row,
                        scaleQuantized: context.scaleQuantized,
                        colorScheme: context.colorScheme,
                        extendedRange: context.prefersExtendedRange
                    )
                    cache.insert(img, for: key, byteCost: img.width * img.height * context.bytesPerPixel)
                }
            }
        }

        XCTAssertLessThanOrEqual(cache.containerByteCount(for: containerID), 32 * 1024 * 1024)
        XCTAssertLessThanOrEqual(cache.currentByteCount, 64 * 1024 * 1024)
    }

    // MARK: - 3. Instant Fallback When Tiling Disabled

    func testDisablingViewportTilingFallsBackToClampedSingleBackingStore() {
        BSRenderConfiguration.enableViewportTiling = false
        let size = CGSize(width: 390, height: 20_000)
        let context = BSTextRenderContext(displayScale: 3, colorScheme: .light)

        let mode = BSViewportTiledRenderer.resolveMode(for: size, context: context)
        guard case let .singleBackingStore(effectiveScale) = mode else {
            return XCTFail("Expected singleBackingStore fallback when tiling disabled, got \(mode)")
        }
        let pixels = (size.width * effectiveScale) * (size.height * effectiveScale)
        XCTAssertLessThanOrEqual(pixels, 16_777_216)
        XCTAssertEqual(BSTiledBitmapCache.shared.currentByteCount, 0)
    }

    // MARK: - 4. Memory Warning Offscreen Tile Eviction

    func testMemoryWarningPurgesOnlyOffscreenTiles() {
        let cache = BSTiledBitmapCache.shared
        cache.removeAll()
        let img = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { ctx in
            UIColor.blue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }.cgImage!

        let cid = UUID()
        let sid: UInt64 = 1
        var visibleKeys = Set<BSTileKey>()
        for row in 0..<12 {
            let key = BSTileKey(
                containerID: cid,
                snapshotID: sid,
                column: 0,
                row: row,
                scaleQuantized: 200,
                colorScheme: .light,
                extendedRange: false
            )
            cache.insert(img, for: key, byteCost: 1024)
            if row < 4 {
                visibleKeys.insert(key)
            }
        }
        XCTAssertEqual(cache.entryCount, 12)

        cache.purgeOffscreen(preserving: visibleKeys)
        XCTAssertEqual(cache.entryCount, 4)
        for key in visibleKeys {
            XCTAssertNotNil(cache.image(for: key))
        }
    }

    // MARK: - 5. BSBoundedRenderExecutor Concurrency & Cancellation Stress

    func testBoundedRenderExecutor200TasksAnd100Cancellations() async {
        let completed = OSAllocatedUnfairLock<Int>(initialState: 0)
        let cancelledExecuted = OSAllocatedUnfairLock<Int>(initialState: 0)
        let done = expectation(description: "Executor stress completed")
        done.expectedFulfillmentCount = 100

        for idx in 0..<200 {
            let token = BSRenderTaskToken()
            let priority: BSRenderTaskPriority = idx.isMultiple(of: 3) ? .userVisible : (idx.isMultiple(of: 2) ? .prefetch : .background)
            if idx < 100 {
                token.cancel()
            }
            BSBoundedRenderExecutor.shared.enqueue(priority: priority, token: token) { activeToken in
                if activeToken.isCancelled {
                    cancelledExecuted.withLock { $0 += 1 }
                } else {
                    completed.withLock { $0 += 1 }
                    done.fulfill()
                }
            }
        }

        await fulfillment(of: [done], timeout: 5.0)
        XCTAssertEqual(cancelledExecuted.withLock { $0 }, 0, "Pre-cancelled tasks must be dropped without running")
        XCTAssertEqual(completed.withLock { $0 }, 100)
    }

    // MARK: - 6. 12,000-Char BSTextView Incremental Keystroke Edits

    @MainActor
    func testBSTextView12kIncrementalKeystrokesKeepLowDirtyParagraphCount() {
        let paragraph = "BSText 3.0 incremental editing paragraph sample with English & 中文.\n"
        let docText = String(repeating: paragraph, count: 185) // >12,000 chars
        XCTAssertGreaterThan(docText.count, 12_000)

        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 340, height: 600))
        tv.font = .systemFont(ofSize: 15)
        tv.text = docText
        tv.selectedRange = NSRange(location: 200, length: 0)

        for step in 0..<100 {
            let ch = step.isMultiple(of: 25) ? "\n" : "a"
            tv.insertText(ch)
            XCTAssertLessThanOrEqual(
                tv.lastIncrementalDirtyParagraphCount,
                2,
                "Step \(step) should only re-layout at most 2 dirty paragraphs"
            )
        }
        XCTAssertNotNil(tv.layoutSnapshot)
        XCTAssertGreaterThan(tv.lastIncrementalReusedParagraphCount, 150)
    }
}
