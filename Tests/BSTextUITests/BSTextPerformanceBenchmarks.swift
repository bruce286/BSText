import os
import XCTest
@testable import BSTextCore
@testable import BSTextRender
@testable import BSTextEditor
@testable import BSTextCompat
import BSText

final class BSTextPerformanceBenchmarks: XCTestCase {

    func testBenchmark10kCharacterColdLayout() {
        let paragraph = "BSText 高性能异步富文本排版引擎 benchmarks mixed English, 中文, and 🚀 emoji lines.\n"
        let repeated = String(repeating: paragraph, count: 140) // ~10,000+ chars
        let text = NSAttributedString(
            string: repeated,
            attributes: [.font: UIFont.systemFont(ofSize: 14), .foregroundColor: UIColor.label]
        )
        let container = TextContainer.container(with: CGSize(width: 340, height: TextContainer.textContainerMaxSize.height))

        let options = XCTMeasureOptions()
        options.iterationCount = 5
        let start = CFAbsoluteTimeGetCurrent()
        measure(metrics: [XCTClockMetric(), XCTMemoryMetric()], options: options) {
            let layout = TextLayout(container: container, text: text)
            XCTAssertNotNil(layout)
        }
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        XCTAssertLessThan(elapsed, 30.0, "10k char cold layout benchmark exceeded safety budget")
    }

    func testBenchmark100ItemFeedLayoutUncached() {
        let items: [NSAttributedString] = (0..<100).map { i in
            NSAttributedString(
                string: "Feed item #\(i): Fast off-main-thread CoreText layout for smooth scrolling.",
                attributes: [.font: UIFont.systemFont(ofSize: 15)]
            )
        }
        let container = TextContainer.container(with: CGSize(width: 320, height: 200))
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTClockMetric()], options: options) {
            for item in items {
                let layout = TextLayout(container: container, text: item)
                XCTAssertNotNil(layout)
            }
        }
    }

    func testBenchmark100ItemFeedLayoutCached() {
        let cache = BSTextLayoutCache(totalCostLimit: 200_000, countLimit: 500)
        let items: [NSAttributedString] = (0..<100).map { i in
            NSAttributedString(
                string: "Feed item #\(i): Fast off-main-thread CoreText layout for smooth scrolling.",
                attributes: [.font: UIFont.systemFont(ofSize: 15)]
            )
        }
        let container = TextContainer.container(with: CGSize(width: 320, height: 200))
        // Warm cache
        for item in items {
            _ = cache.layout(container: container, text: item, displayScale: 3)
        }
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTClockMetric()], options: options) {
            for item in items {
                let layout = cache.layout(container: container, text: item, displayScale: 3)
                XCTAssertNotNil(layout)
            }
        }
    }

    func testBenchmarkSingleBufferDSLBuild100Spans() {
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTClockMetric()], options: options) {
            let text = BSAttributedText {
                for i in 0..<100 {
                    "Item \(i) ".bs.color(i.isMultiple(of: 2) ? .systemBlue : .label)
                }
            }
            .font(.systemFont(ofSize: 14))
            .build()
            XCTAssertGreaterThan(text.length, 500)
        }
    }

    func testBenchmark10kDocument50EditsAndUndoRedo() {
        let paragraph = "BSText 高性能富文本 delta undo/redo benchmark line with 中文 and 🚀 emoji.\n"
        let baseString = String(repeating: paragraph, count: 150) // ~10,000+ chars
        let baseText = NSMutableAttributedString(
            string: baseString,
            attributes: [.font: UIFont.systemFont(ofSize: 14), .foregroundColor: UIColor.label]
        )
        // Add alternating color runs across the document to exercise attribute-boundary diffing.
        var cursor = 0
        var toggle = false
        while cursor < baseText.length {
            let len = min(120, baseText.length - cursor)
            if toggle {
                baseText.addAttribute(.foregroundColor, value: UIColor.systemBlue, range: NSRange(location: cursor, length: len))
            }
            cursor += len
            toggle.toggle()
        }

        let options = XCTMeasureOptions()
        options.iterationCount = 5
        let start = CFAbsoluteTimeGetCurrent()
        measure(metrics: [XCTClockMetric(), XCTMemoryMetric()], options: options) {
            let doc = (baseText.mutableCopy() as! NSMutableAttributedString)
            let stack = BSTextUndoStack(maximumUndoLevel: 50)
            stack.reset(baseline: doc, selectedRange: NSRange(location: 0, length: 0))

            var expectedFinal: NSAttributedString = (doc.copy() as! NSAttributedString)
            for i in 0..<50 {
                let loc = min(doc.length, (i * 137) % max(1, doc.length))
                let insert = (i.isMultiple(of: 2) ? "X" : "字")
                doc.insert(NSAttributedString(string: insert, attributes: [
                    .font: UIFont.systemFont(ofSize: 14),
                    .foregroundColor: UIColor.systemRed
                ]), at: loc)
                stack.saveCheckpoint(currentText: doc, selectedRange: NSRange(location: loc + insert.utf16.count, length: 0))
            }
            expectedFinal = (doc.copy() as! NSAttributedString)

            var current: NSAttributedString = expectedFinal
            var selection = NSRange(location: 0, length: 0)
            for _ in 0..<25 {
                if let undone = stack.undo(currentText: current, currentSelectedRange: selection) {
                    current = undone.text
                    selection = undone.selectedRange
                }
            }
            for _ in 0..<25 {
                if let redone = stack.redo(currentText: current, currentSelectedRange: selection) {
                    current = redone.text
                    selection = redone.selectedRange
                }
            }
            XCTAssertTrue(current.isEqual(to: expectedFinal))
        }
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        XCTAssertLessThan(elapsed, 30.0, "10k document 50 edits + undo/redo exceeded safety budget")
    }

    func testBenchmarkConcurrentLayoutCacheHits() {
        let cache = BSTextLayoutCache(totalCostLimit: 200_000, countLimit: 500)
        let items: [NSAttributedString] = (0..<50).map { i in
            NSAttributedString(
                string: "Concurrent feed item #\(i): cached layout hit benchmark.",
                attributes: [.font: UIFont.systemFont(ofSize: 15)]
            )
        }
        let container = TextContainer.container(with: CGSize(width: 320, height: 200))
        for item in items {
            _ = cache.layout(container: container, text: item, displayScale: 3)
        }

        let failureBox = BenchmarkFailureCounter()
        let itemsBox = OSAllocatedUnfairLock<[NSAttributedString]>(uncheckedState: items)
        let start = CFAbsoluteTimeGetCurrent()
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTClockMetric()], options: options) {
            DispatchQueue.concurrentPerform(iterations: 200) { idx in
                let item = itemsBox.withLockUnchecked { $0[idx % $0.count] }
                if cache.layout(container: container, text: item, displayScale: 3) == nil {
                    failureBox.increment()
                }
            }
        }
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        XCTAssertEqual(failureBox.value, 0)
        XCTAssertLessThan(elapsed, 15.0, "Concurrent cache hit benchmark exceeded safety budget")
    }

    func testBenchmark12kCharacterIncrementalKeystrokeLayout() {
        let baseFont = CTFontCreateWithName("Helvetica" as CFString, 14, nil)
        let color = CGColor(srgbRed: 0.1, green: 0.1, blue: 0.1, alpha: 1.0)
        let paragraph = "BSText 3.0 incremental keystroke benchmark line with English and 中文.\n"
        let base = NSMutableAttributedString(
            string: String(repeating: paragraph, count: 200),
            attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): baseFont,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
            ]
        )
        let container = BSContainerSpec(size: CGSize(width: 340, height: BSContainerSpec.maxSize.height))
        let metrics = BSTextRenderContext(displayScale: 3, colorScheme: .light)

        let options = XCTMeasureOptions()
        options.iterationCount = 5
        let start = CFAbsoluteTimeGetCurrent()
        measure(metrics: [XCTClockMetric()], options: options) {
            let working = NSMutableAttributedString(attributedString: base)
            var previous = BSParagraphLayoutEngine.layout(text: working, container: container, metrics: metrics).snapshot
            let insertLoc = 240
            for i in 0..<50 {
                let ch = i.isMultiple(of: 2) ? "x" : "字"
                let loc = insertLoc + i
                working.insert(NSAttributedString(string: ch, attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): baseFont,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
                ]), at: loc)
                let delta = BSLayoutEditDelta(editedRangeBefore: NSRange(location: loc, length: 0), replacementLength: ch.utf16.count)
                let res = BSParagraphLayoutEngine.layout(
                    text: working,
                    container: container,
                    metrics: metrics,
                    previousSnapshot: previous,
                    editDelta: delta
                )
                XCTAssertEqual(res.dirtyParagraphCount, 1)
                previous = res.snapshot
            }
        }
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        XCTAssertLessThan(elapsed, 30.0, "12k incremental keystroke benchmark exceeded safety budget")
    }
}

private final class BenchmarkFailureCounter: Sendable {
    private let count = OSAllocatedUnfairLock<Int>(initialState: 0)

    func increment() {
        count.withLock { $0 += 1 }
    }

    var value: Int {
        count.withLock { $0 }
    }
}
