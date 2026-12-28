import CoreGraphics
import CoreText
import Foundation
import os
import XCTest
@testable import BSTextCore

private final class RecordingTelemetrySink: BSRenderTelemetrySink, Sendable {
    private let samples = OSAllocatedUnfairLock<[BSRenderTelemetrySample]>(initialState: [])

    func didRecordRenderTelemetry(_ sample: BSRenderTelemetrySample) {
        samples.withLock { $0.append(sample) }
    }

    var allSamples: [BSRenderTelemetrySample] {
        samples.withLock { $0 }
    }
}

final class BSLayoutSnapshotAndIncrementalTests: XCTestCase {

    override func tearDown() {
        BSLayoutConfiguration.resetToDefaults()
        BSRenderTelemetry.sink = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func makeParagraphText(count: Int, includeBlockBorderRange: Range<Int>? = nil) -> NSAttributedString {
        let baseFont = CTFontCreateWithName("Helvetica" as CFString, 14, nil)
        let color = CGColor(srgbRed: 0.1, green: 0.1, blue: 0.1, alpha: 1.0)
        let result = NSMutableAttributedString()
        for i in 0..<count {
            let suffix = (i == count - 1) ? "" : "\n"
            let line = "Paragraph #\(i): Fast incremental CoreText layout sample with mixed 中文 and ABC.\(suffix)"
            let attrs: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): baseFont,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
            ]
            let piece = NSMutableAttributedString(string: line, attributes: attrs)
            if let blockRange = includeBlockBorderRange, blockRange.contains(i) {
                piece.addAttribute(NSAttributedString.Key(rawValue: TextAttribute.textBlockBorderAttributeName), value: "shared-block", range: NSRange(location: 0, length: piece.length))
            }
            result.append(piece)
        }
        return result
    }

    // MARK: - 1. 200-Paragraph Incremental Insert, CoW Sharing, Split/Merge & Block Border Expansion

    func test200ParagraphIncrementalInsertMatchesFullLayoutAndReuses199Paragraphs() {
        let text = makeParagraphText(count: 200)
        XCTAssertGreaterThan(text.length, 10_000)

        let container = BSContainerSpec(size: CGSize(width: 340, height: BSContainerSpec.maxSize.height))
        let metrics = BSTextRenderContext(displayScale: 3, colorScheme: .light)

        let initialResult = BSParagraphLayoutEngine.layout(
            text: text,
            container: container,
            metrics: metrics
        )
        XCTAssertEqual(initialResult.snapshot.paragraphs.count, 200)
        XCTAssertNil(initialResult.fallbackReason)

        // Insert 5 chars in paragraph #50
        let targetParagraph = initialResult.snapshot.paragraphs[50]
        let insertLocation = targetParagraph.stringRange.location + 12
        let insertion = "HELLO"
        let edited = NSMutableAttributedString(attributedString: text)
        let baseAttrs = text.attributes(at: insertLocation, effectiveRange: nil)
        edited.insert(NSAttributedString(string: insertion, attributes: baseAttrs), at: insertLocation)

        let delta = BSLayoutEditDelta(
            editedRangeBefore: NSRange(location: insertLocation, length: 0),
            replacementLength: insertion.utf16.count
        )
        let incResult = BSParagraphLayoutEngine.layout(
            text: edited,
            container: container,
            metrics: metrics,
            previousSnapshot: initialResult.snapshot,
            editDelta: delta
        )

        XCTAssertEqual(incResult.dirtyParagraphCount, 1)
        XCTAssertEqual(incResult.reusedParagraphCount, 199)
        XCTAssertEqual(incResult.snapshot.paragraphs.count, 200)

        // Verify CoW line buffer identity reuse on all 199 untouched paragraphs
        for idx in 0..<200 where idx != 50 {
            XCTAssertEqual(
                incResult.snapshot.paragraphs[idx].linesStorageIdentity,
                initialResult.snapshot.paragraphs[idx].linesStorageIdentity,
                "Untouched paragraph \(idx) must reuse existing line buffer"
            )
        }

        // Compare every line's global bounds & baseline against full non-incremental layout
        let fullResult = BSParagraphLayoutEngine.layout(
            text: edited,
            container: container,
            metrics: metrics,
            previousSnapshot: nil,
            editDelta: nil
        )
        XCTAssertEqual(incResult.snapshot.lineCount, fullResult.snapshot.lineCount)
        XCTAssertEqual(incResult.snapshot.paragraphs.count, fullResult.snapshot.paragraphs.count)

        for pIdx in 0..<fullResult.snapshot.paragraphs.count {
            let pInc = incResult.snapshot.paragraphs[pIdx]
            let pFull = fullResult.snapshot.paragraphs[pIdx]
            XCTAssertEqual(pInc.lines.count, pFull.lines.count)
            for lIdx in 0..<pFull.lines.count {
                let incBounds = pInc.globalBounds(for: pInc.lines[lIdx], insets: container.insets)
                let fullBounds = pFull.globalBounds(for: pFull.lines[lIdx], insets: container.insets)
                XCTAssertEqual(incBounds.origin.x, fullBounds.origin.x, accuracy: 0.01)
                XCTAssertEqual(incBounds.origin.y, fullBounds.origin.y, accuracy: 0.01)
                XCTAssertEqual(incBounds.width, fullBounds.width, accuracy: 0.01)
                XCTAssertEqual(incBounds.height, fullBounds.height, accuracy: 0.01)

                let incBase = pInc.globalBaselinePosition(for: pInc.lines[lIdx], insets: container.insets)
                let fullBase = pFull.globalBaselinePosition(for: pFull.lines[lIdx], insets: container.insets)
                XCTAssertEqual(incBase.x, fullBase.x, accuracy: 0.01)
                XCTAssertEqual(incBase.y, fullBase.y, accuracy: 0.01)
            }
        }

        // Split paragraph via newline insertion
        let splitDoc = NSMutableAttributedString(attributedString: edited)
        splitDoc.insert(NSAttributedString(string: "\n", attributes: baseAttrs), at: insertLocation)
        let splitResult = BSParagraphLayoutEngine.layout(
            text: splitDoc,
            container: container,
            metrics: metrics,
            previousSnapshot: incResult.snapshot,
            editDelta: BSLayoutEditDelta(editedRangeBefore: NSRange(location: insertLocation, length: 0), replacementLength: 1)
        )
        XCTAssertEqual(splitResult.snapshot.paragraphs.count, 201)

        // Merge paragraphs via newline deletion
        let mergedDoc = NSMutableAttributedString(attributedString: splitDoc)
        mergedDoc.deleteCharacters(in: NSRange(location: insertLocation, length: 1))
        let mergeResult = BSParagraphLayoutEngine.layout(
            text: mergedDoc,
            container: container,
            metrics: metrics,
            previousSnapshot: splitResult.snapshot,
            editDelta: BSLayoutEditDelta(editedRangeBefore: NSRange(location: insertLocation, length: 1), replacementLength: 0)
        )
        XCTAssertEqual(mergeResult.snapshot.paragraphs.count, 200)
    }

    func testAdjacentTextBlockBorderExpandsDirtyRangeAndTruncationModesWork() {
        let blockText = makeParagraphText(count: 10, includeBlockBorderRange: 3..<6)
        let container = BSContainerSpec(size: CGSize(width: 300, height: BSContainerSpec.maxSize.height))
        let metrics = BSTextRenderContext(displayScale: 2, colorScheme: .light)

        let base = BSParagraphLayoutEngine.layout(text: blockText, container: container, metrics: metrics)
        let editLoc = base.snapshot.paragraphs[4].stringRange.location + 5
        let mutated = NSMutableAttributedString(attributedString: blockText)
        let attrs = blockText.attributes(at: editLoc, effectiveRange: nil)
        mutated.insert(NSAttributedString(string: "!", attributes: attrs), at: editLoc)

        let inc = BSParagraphLayoutEngine.layout(
            text: mutated,
            container: container,
            metrics: metrics,
            previousSnapshot: base.snapshot,
            editDelta: BSLayoutEditDelta(editedRangeBefore: NSRange(location: editLoc, length: 0), replacementLength: 1)
        )
        XCTAssertGreaterThanOrEqual(inc.dirtyParagraphCount, 3, "Adjacent TextBlockBorder paragraphs must all be marked dirty")

        // Truncation modes (.start / .middle / .end)
        let longFont = CTFontCreateWithName("Helvetica" as CFString, 16, nil)
        let longAttr = NSAttributedString(
            string: "Alpha Beta Gamma Delta Epsilon Zeta Eta Theta Iota Kappa Lambda Mu Nu",
            attributes: [NSAttributedString.Key(kCTFontAttributeName as String): longFont]
        )
        let token = NSAttributedString(
            string: "…",
            attributes: [NSAttributedString.Key(kCTFontAttributeName as String): longFont]
        )
        for mode in [TextTruncationType.start, .middle, .end] {
            let truncContainer = BSContainerSpec(
                size: CGSize(width: 120, height: 24),
                maximumNumberOfRows: 1,
                truncationType: mode
            )
            let truncResult = BSParagraphLayoutEngine.layout(
                text: longAttr,
                container: truncContainer,
                metrics: metrics,
                truncationToken: token
            )
            XCTAssertTrue(truncResult.snapshot.needTruncation)
            XCTAssertNotNil(truncResult.snapshot.truncatedLine)
        }
    }

    // MARK: - 2. Special Container Fallback Reasons & Telemetry

    func testFallbackReasonsForCustomPathExclusionPathsVerticalAndDisabledIncremental() {
        let sink = RecordingTelemetrySink()
        BSRenderTelemetry.sink = sink

        let font = CTFontCreateWithName("Helvetica" as CFString, 15, nil)
        let text = NSAttributedString(string: "Hello\nWorld", attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let metrics = BSTextRenderContext(displayScale: 2, colorScheme: .light)

        let customPathSpec = BSContainerSpec(
            size: CGSize(width: 200, height: 200),
            path: CGPath(ellipseIn: CGRect(x: 0, y: 0, width: 180, height: 180), transform: nil)
        )
        let rPath = BSParagraphLayoutEngine.layout(text: text, container: customPathSpec, metrics: metrics)
        XCTAssertEqual(rPath.fallbackReason, .customPath)
        XCTAssertTrue(rPath.snapshot.paragraphs.first?.isWholeContainerFallback == true)

        let exclusionSpec = BSContainerSpec(
            size: CGSize(width: 200, height: 200),
            exclusionPaths: [CGPath(rect: CGRect(x: 0, y: 0, width: 40, height: 40), transform: nil)]
        )
        let rExcl = BSParagraphLayoutEngine.layout(text: text, container: exclusionSpec, metrics: metrics)
        XCTAssertEqual(rExcl.fallbackReason, .exclusionPaths)

        let verticalSpec = BSContainerSpec(size: CGSize(width: 200, height: 200), isVerticalForm: true)
        let rVert = BSParagraphLayoutEngine.layout(text: text, container: verticalSpec, metrics: metrics)
        XCTAssertEqual(rVert.fallbackReason, .verticalForm)

        BSLayoutConfiguration.enableParagraphIncrementalLayout = false
        let rDisabled = BSParagraphLayoutEngine.layout(
            text: text,
            container: BSContainerSpec(size: CGSize(width: 200, height: 200)),
            metrics: metrics
        )
        XCTAssertEqual(rDisabled.fallbackReason, .incrementalDisabled)

        XCTAssertGreaterThanOrEqual(sink.allSamples.count, 4)
    }

    // MARK: - 3. Concurrent Spatial Queries, BiDi & Emoji ZWJ Safety

    func testConcurrentSpatialQueriesBiDiAndEmojiBoundaries() async throws {
        let font = CTFontCreateWithName("Helvetica" as CFString, 16, nil)
        let sampleString = "Hello مرحبا World 👨‍👩‍👧‍👦 👍🏽 🇺🇸\nSecond paragraph\nThird paragraph"
        let text = NSAttributedString(string: sampleString, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let container = BSContainerSpec(size: CGSize(width: 320, height: 200))
        let metrics = BSTextRenderContext(displayScale: 2, colorScheme: .light)

        let snapshot = BSParagraphLayoutEngine.layout(text: text, container: container, metrics: metrics).snapshot
        let nsStr = sampleString as NSString

        // BiDi cross-direction selection produces multiple visual rects
        let bidiRects = snapshot.selectionRects(for: NSRange(location: 3, length: 9), inPlainText: sampleString)
        XCTAssertGreaterThanOrEqual(bidiRects.count, 2)

        // Emoji ZWJ / skin-tone / flag boundaries never split
        for emoji in ["👨‍👩‍👧‍👦", "👍🏽", "🇺🇸"] {
            let emojiRange = nsStr.range(of: emoji)
            XCTAssertGreaterThan(emojiRange.length, 1)
            for offset in (emojiRange.location + 1)..<(emojiRange.location + emojiRange.length) {
                let caret = snapshot.caretRect(forUTF16Offset: offset, inPlainText: sampleString)
                XCTAssertNotNil(caret)
            }
        }

        // Paragraph intersection query
        let hitRange = try XCTUnwrap(snapshot.paragraphRange(intersecting: CGRect(x: 0, y: 0, width: 320, height: 10)))
        XCTAssertGreaterThanOrEqual(hitRange.count, 1)

        // 50 concurrent background tasks querying snapshot
        await withTaskGroup(of: Bool.self) { group in
            for idx in 0..<50 {
                group.addTask {
                    let y = CGFloat((idx % 3) * 18)
                    let pIdx = snapshot.paragraphIndex(containingY: y)
                    let off = snapshot.utf16Offset(at: CGPoint(x: CGFloat((idx * 7) % 180), y: y), inPlainText: sampleString)
                    return pIdx != nil && off != nil
                }
            }
            for await ok in group {
                XCTAssertTrue(ok)
            }
        }
    }

    // MARK: - 4. Multi-Scale Isolation & Deterministic Byte LRU BSLayoutCache

    func testLayoutCacheScaleIsolationAndDeterministicByteLRU() {
        let cache = BSLayoutCache(byteLimit: 4_000, countLimit: 10, maxCharacterLength: 2_000)
        let font = CTFontCreateWithName("Helvetica" as CFString, 15, nil)
        let container = BSContainerSpec(size: CGSize(width: 220, height: 100))

        let text = NSAttributedString(string: "Scale cache check", attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let s1 = cache.snapshot(for: text, container: container, metrics: BSTextRenderContext(displayScale: 1, colorScheme: .light))
        let s2 = cache.snapshot(for: text, container: container, metrics: BSTextRenderContext(displayScale: 2, colorScheme: .light))
        let s3 = cache.snapshot(for: text, container: container, metrics: BSTextRenderContext(displayScale: 3, colorScheme: .light))
        let s2Dark = cache.snapshot(for: text, container: container, metrics: BSTextRenderContext(displayScale: 2, colorScheme: .dark))

        XCTAssertNotEqual(s1.id, s2.id)
        XCTAssertNotEqual(s2.id, s3.id)
        XCTAssertEqual(s2.id, s2Dark.id, "Light and dark color schemes should share cached layout snapshot")
        XCTAssertGreaterThanOrEqual(cache.hitCount, 1)

        // Eviction under byte/count limit
        for i in 0..<25 {
            let item = NSAttributedString(
                string: "LRU entry #\(i): \(String(repeating: "x", count: 80))",
                attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
            )
            _ = cache.snapshot(for: item, container: container, metrics: BSTextRenderContext(displayScale: 2, colorScheme: .light))
        }
        XCTAssertLessThanOrEqual(cache.currentEntryCount, 10)
        XCTAssertLessThanOrEqual(cache.currentByteCount, 4_000)
        XCTAssertGreaterThan(cache.evictionCount, 0)
        XCTAssertGreaterThan(cache.hitRate, 0)
    }
}
