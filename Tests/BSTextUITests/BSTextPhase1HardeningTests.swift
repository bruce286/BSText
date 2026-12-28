import XCTest
import UIKit
import CoreText
import os
import SwiftUI
@testable import BSTextCore
@testable import BSTextRender
@testable import BSTextEditor
@testable import BSTextCompat
import BSText
#if canImport(BSTextSwiftUI)
@testable import BSTextSwiftUI
#endif

// MARK: - Test Doubles

@objc(BSTestForgedSecurePayload)
private final class ForgedSecurePayload: NSObject, NSSecureCoding {
    static var supportsSecureCoding: Bool { true }
    let secret: String

    init(secret: String) {
        self.secret = secret
        super.init()
    }

    func encode(with coder: NSCoder) {
        coder.encode(secret as NSString, forKey: "secret")
    }

    required init?(coder: NSCoder) {
        guard let decoded = coder.decodeObject(of: NSString.self, forKey: "secret") else {
            return nil
        }
        self.secret = decoded as String
        super.init()
    }
}

private final class DeinitThreadRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var records: [Bool] = []

    func record(isMainThread: Bool) {
        lock.lock()
        records.append(isMainThread)
        lock.unlock()
    }

    var allOnMainThread: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !records.isEmpty && records.allSatisfy { $0 }
    }

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return records.count
    }

    var backgroundCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return records.filter { !$0 }.count
    }
}

private final class MainThreadDeinitSpyView: UIView {
    private let recorder: DeinitThreadRecorder

    init(recorder: DeinitThreadRecorder) {
        self.recorder = recorder
        super.init(frame: CGRect(x: 0, y: 0, width: 16, height: 16))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        recorder.record(isMainThread: Thread.isMainThread)
    }
}

private final class PlainScrollViewDelegateSpy: NSObject, UIScrollViewDelegate {
    var didScrollCount = 0

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        didScrollCount += 1
    }
}

private final class AsyncLayerSentinelSpyDelegate: NSObject, TextAsyncLayerDelegate, CALayerDelegate {
    let task: TextAsyncLayerDisplayTask

    init(task: TextAsyncLayerDisplayTask) {
        self.task = task
        super.init()
    }

    func newAsyncDisplayTask() -> TextAsyncLayerDisplayTask? {
        return task
    }
}

private final class ThreadSafeFlag: Sendable {
    private let state = OSAllocatedUnfairLock<Bool>(initialState: false)

    func set(_ newValue: Bool) {
        state.withLock { $0 = newValue }
    }

    func get() -> Bool {
        state.withLock { $0 }
    }
}

// MARK: - External CTRunDelegate Helper

private final class ExternalRunDelegateRefCon {
    var ascent: CGFloat = 10
    var descent: CGFloat = 2
    var width: CGFloat = 12
}

private func makeExternalCTRunDelegate() -> CTRunDelegate {
    let box = Unmanaged.passRetained(ExternalRunDelegateRefCon())
    var callbacks = CTRunDelegateCallbacks(
        version: kCTRunDelegateVersion1,
        dealloc: { refCon in
            Unmanaged<ExternalRunDelegateRefCon>.fromOpaque(refCon).release()
        },
        getAscent: { refCon in
            Unmanaged<ExternalRunDelegateRefCon>.fromOpaque(refCon).takeUnretainedValue().ascent
        },
        getDescent: { refCon in
            Unmanaged<ExternalRunDelegateRefCon>.fromOpaque(refCon).takeUnretainedValue().descent
        },
        getWidth: { refCon in
            Unmanaged<ExternalRunDelegateRefCon>.fromOpaque(refCon).takeUnretainedValue().width
        }
    )
    return CTRunDelegateCreate(&callbacks, box.toOpaque())!
}

// MARK: - Phase 1 Hardening Tests

final class BSTextPhase1HardeningTests: XCTestCase {

    // MARK: - Helpers

    private func renderToRGBA(size: CGSize, draw: (CGContext) -> Void) -> [UInt8] {
        let width = Int(size.width)
        let height = Int(size.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        pixels.withUnsafeMutableBytes { ptr in
            guard let ctx = CGContext(
                data: ptr.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                XCTFail("Failed to create bitmap context")
                return
            }
            ctx.translateBy(x: 0, y: size.height)
            ctx.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(ctx)
            draw(ctx)
            UIGraphicsPopContext()
        }
        return pixels
    }

    private func secureRoundTrip<T: NSObject & NSSecureCoding>(_ object: T) throws -> T {
        let archiver = NSKeyedArchiver(requiringSecureCoding: true)
        archiver.encode(object, forKey: NSKeyedArchiveRootObjectKey)
        archiver.finishEncoding()

        let unarchiver = try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData)
        unarchiver.requiresSecureCoding = true
        defer { unarchiver.finishDecoding() }

        let decoded = unarchiver.decodeObject(of: TextUnarchiver.defaultAllowedClasses, forKey: NSKeyedArchiveRootObjectKey)
        return try XCTUnwrap(decoded as? T, "Failed secure round-trip for \(T.self)")
    }

    private func makeSampleImage(color: UIColor = .systemBlue) -> UIImage {
        return UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { ctx in
            color.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
    }

    // MARK: - 1. NSSecureCoding & Injection Defense

    @MainActor
    func testNSSecureCodingRoundTripForCoreModelsAndViews() throws {
        // TextShadow (with nested subShadow)
        let innerShadow = TextShadow.shadowWithColor(.systemRed, offset: CGSize(width: 1, height: 2), radius: 3)
        let shadow = TextShadow.shadowWithColor(.black, offset: CGSize(width: 0, height: 1), radius: 2)
        shadow.subShadow = innerShadow
        let decodedShadow = try secureRoundTrip(shadow)
        XCTAssertEqual(decodedShadow.radius, 2)
        XCTAssertEqual(decodedShadow.subShadow?.radius, 3)

        // TextDecoration
        let decoration = TextDecoration.decoration(with: .single, width: 2, color: .systemBlue)
        decoration.shadow = shadow
        let decodedDecoration = try secureRoundTrip(decoration)
        XCTAssertEqual(decodedDecoration.color, .systemBlue)
        XCTAssertEqual(decodedDecoration.shadow?.radius, 2)

        // TextBorder
        let border = TextBorder.border(with: .systemGreen, cornerRadius: 4)
        border.strokeColor = .systemOrange
        border.shadow = shadow
        let decodedBorder = try secureRoundTrip(border)
        XCTAssertEqual(decodedBorder.cornerRadius, 4)
        XCTAssertEqual(decodedBorder.shadow?.subShadow?.radius, 3)

        // TextBackedString & TextBinding
        let backed = TextBackedString.stringWithString("original")
        XCTAssertEqual(try secureRoundTrip(backed).string, "original")

        let binding = TextBinding.binding(with: false)
        XCTAssertFalse(try secureRoundTrip(binding).deleteConfirm)

        // TextAttachment with UIImage (archived safely) and UIView (skipped safely)
        let imageAttachment = TextAttachment.attachmentWithContent(content: makeSampleImage())
        imageAttachment.userInfo = ["id": "img-1"]
        let decodedImageAttachment = try secureRoundTrip(imageAttachment)
        XCTAssertTrue(decodedImageAttachment.content is UIImage)
        XCTAssertEqual(decodedImageAttachment.userInfo?["id"] as? String, "img-1")

        let viewAttachment = TextAttachment.attachmentWithContent(content: UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10)))
        let decodedViewAttachment = try secureRoundTrip(viewAttachment)
        XCTAssertNil(decodedViewAttachment.content)

        // TextHighlight (attributes + userInfo)
        let highlight = TextHighlight.highlight(with: [.foregroundColor: UIColor.systemPurple])
        highlight.userInfo = ["url": "https://example.com"]
        let decodedHighlight = try secureRoundTrip(highlight)
        XCTAssertNotNil(decodedHighlight.attributes[.foregroundColor])
        XCTAssertEqual(decodedHighlight.userInfo?["url"] as? String, "https://example.com")

        // TextRunDelegate
        let runDelegate = TextRunDelegate()
        runDelegate.ascent = 14
        runDelegate.descent = 3
        runDelegate.width = 20
        runDelegate.userInfo = NSMutableDictionary(dictionary: ["tag": "badge"])
        let decodedDelegate = try secureRoundTrip(runDelegate)
        XCTAssertEqual(decodedDelegate.ascent, 14)
        XCTAssertEqual(decodedDelegate.userInfo?["tag"] as? String, "badge")

        // TextRubyAnnotation
        let ruby = TextRubyAnnotation()
        ruby.textBefore = "かな"
        ruby.alignment = .center
        ruby.sizeFactor = 0.5
        let decodedRuby = try secureRoundTrip(ruby)
        XCTAssertEqual(decodedRuby.textBefore, "かな")
        XCTAssertEqual(decodedRuby.sizeFactor, 0.5)

        // TextContainer
        let container = TextContainer.container(with: CGSize(width: 200, height: 100))
        container.exclusionPaths = [UIBezierPath(rect: CGRect(x: 0, y: 0, width: 20, height: 20))]
        container.truncationToken = NSAttributedString(string: "...")
        let modifier = TextLinePositionSimpleModifier()
        modifier.fixedLineHeight = 22
        container.linePositionModifier = modifier
        let decodedContainer = try secureRoundTrip(container)
        XCTAssertEqual(decodedContainer.size.width, 200)
        XCTAssertEqual(decodedContainer.truncationToken?.string, "...")
        XCTAssertEqual(decodedContainer.exclusionPaths?.count, 1)
        XCTAssertNotNil(decodedContainer.linePositionModifier)

        // TextLayout
        let sampleText = NSAttributedString(string: "Secure Layout", attributes: [.font: UIFont.systemFont(ofSize: 16)])
        let layout = try XCTUnwrap(TextLayout(container: container, text: sampleText))
        let decodedLayout = try secureRoundTrip(layout)
        XCTAssertEqual(decodedLayout.text?.string, "Secure Layout")

        // BSLabel
        let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 120, height: 40))
        label.attributedText = sampleText
        let decodedLabel = try secureRoundTrip(label)
        XCTAssertEqual(decodedLabel.attributedText?.string, "Secure Layout")

        // BSTextView
        let textView = BSTextView(frame: CGRect(x: 0, y: 0, width: 120, height: 60))
        textView.attributedText = sampleText
        textView.selectedRange = NSRange(location: 0, length: 6)
        let decodedTextView = try secureRoundTrip(textView)
        XCTAssertEqual(decodedTextView.attributedText?.string, "Secure Layout")
    }

    func testTextUnarchiverRejectsForgedClassNotInAllowList() {
        let archiver = NSKeyedArchiver(requiringSecureCoding: true)
        archiver.encode(ForgedSecurePayload(secret: "boom"), forKey: NSKeyedArchiveRootObjectKey)
        archiver.finishEncoding()

        let decoded = TextUnarchiver.unarchiveObject(with: archiver.encodedData)
        XCTAssertNil(decoded)
    }

    func testTextArchiverHandlesExternalNonOwnedCTRunDelegateSafely() {
        let external = makeExternalCTRunDelegate()
        let owned = TextRunDelegate()
        owned.ascent = 12
        owned.width = 16
        let ownedCT = owned.ctRunDelegate

        XCTAssertNil(TextRunDelegate.delegate(from: external))
        XCTAssertNotNil(TextRunDelegate.delegate(from: ownedCT))

        let text = NSMutableAttributedString(string: " ")
        text.addAttribute(NSAttributedString.Key(rawValue: kCTRunDelegateAttributeName as String), value: external, range: NSRange(location: 0, length: 1))
        let data = TextArchiver.archivedData(withRootObject: text)
        XCTAssertGreaterThan(data.count, 0)
    }

    // MARK: - 2. Concurrency & Main-Thread Lifetime

    @MainActor
    func testUIViewAttachmentDeinitializesOnMainThreadWhenLayoutReleasedInBackground() {
        let recorder = DeinitThreadRecorder()
        let labelRecorder = DeinitThreadRecorder()

        do {
            final class LayoutHolder: @unchecked Sendable {
                var layout: TextLayout?
                weak var weakLayout: TextLayout?
                init(_ layout: TextLayout?) {
                    self.layout = layout
                    self.weakLayout = layout
                }
            }
            let exp = expectation(description: "Background TextLayout release")
            weak var weakView: MainThreadDeinitSpyView?
            let holder = LayoutHolder(autoreleasepool {
                let spy = MainThreadDeinitSpyView(recorder: recorder)
                weakView = spy
                let attr = NSMutableAttributedString.bs_attachmentString(
                    with: spy,
                    contentMode: .center,
                    attachmentSize: CGSize(width: 16, height: 16),
                    alignTo: .systemFont(ofSize: 16),
                    alignment: .center
                )!
                return TextLayout(containerSize: CGSize(width: 100, height: 40), text: attr)
            })
            XCTAssertTrue(holder.layout != nil)
            let releasedOnBackground = ThreadSafeFlag()
            DispatchQueue.global(qos: .userInitiated).async {
                autoreleasepool {
                    _ = holder.layout?.rowCount
                    releasedOnBackground.set(!Thread.isMainThread)
                    holder.layout = nil
                }
                DispatchQueue.main.async {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        exp.fulfill()
                    }
                }
            }
            wait(for: [exp], timeout: 3.0)
            let drainExp = expectation(description: "Drain main queue")
            DispatchQueue.main.async { drainExp.fulfill() }
            wait(for: [drainExp], timeout: 1.0)
            XCTAssertTrue(releasedOnBackground.get(), "Expected holder.layout release to execute off main thread")
            XCTAssertTrue(holder.weakLayout == nil, "TextLayout should have deallocated after background release")
            XCTAssertTrue(weakView == nil, "UIView attachment should be released with zero CoreText retention leak")
            XCTAssertEqual(recorder.backgroundCount, 0, "UIView attachment must never deinitialize off the main thread")
            XCTAssertEqual(recorder.count, 1)
            XCTAssertTrue(recorder.allOnMainThread)
        }

        do {
            let exp = expectation(description: "BSLabel _clearInnerLayout release")
            let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 120, height: 40))
            autoreleasepool {
                let attr = NSMutableAttributedString.bs_attachmentString(
                    with: MainThreadDeinitSpyView(recorder: labelRecorder),
                    contentMode: .center,
                    attachmentSize: CGSize(width: 16, height: 16),
                    alignTo: .systemFont(ofSize: 16),
                    alignment: .center
                )!
                label.attributedText = attr
            }
            label.attributedText = NSAttributedString(string: "Replaced")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                exp.fulfill()
            }
            wait(for: [exp], timeout: 3.0)
            XCTAssertEqual(labelRecorder.count, 1)
            XCTAssertTrue(labelRecorder.allOnMainThread)
        }
    }

    func testEmoticonParserThreadSafetyAndLongestKeyPriority() {
        let parser = TextSimpleEmoticonParser()
        let colonImage = makeSampleImage(color: .red)
        let smileImage = makeSampleImage(color: .green)
        parser.emoticonMapper = [":": colonImage, ":)": smileImage]

        let sample = NSMutableAttributedString(string: "hi :) and :", attributes: [.font: UIFont.systemFont(ofSize: 16)])
        XCTAssertTrue(parser.parseText(sample, selectedRange: nil))
        let firstAttachment = sample.attribute(.bsAttachment, at: 3, effectiveRange: nil) as? TextAttachment
        XCTAssertTrue((firstAttachment?.content as? UIImage) === smileImage, "Longer ':)' key must not be shadowed by ':'")

        let failureFlag = ThreadSafeFlag()
        let parserBox = OSAllocatedUnfairLock<TextSimpleEmoticonParser>(uncheckedState: parser)
        let queue = DispatchQueue(label: "bstext.emoticon.stress", attributes: .concurrent)
        let group = DispatchGroup()
        for i in 0..<40 {
            group.enter()
            queue.async {
                let threadParser = parserBox.withLockUnchecked { $0 }
                if i.isMultiple(of: 3) {
                    let red = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { ctx in
                        UIColor.red.setFill()
                        ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
                    }
                    let green = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { ctx in
                        UIColor.green.setFill()
                        ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
                    }
                    threadParser.emoticonMapper = [":": red, ":)": green, ":D": green]
                } else {
                    let mutable = NSMutableAttributedString(string: "test :) :D :", attributes: [.font: UIFont.systemFont(ofSize: 15)])
                    if !threadParser.parseText(mutable, selectedRange: nil) {
                        failureFlag.set(true)
                    }
                }
                group.leave()
            }
        }
        XCTAssertEqual(group.wait(timeout: .now() + 5), .success)
        XCTAssertFalse(failureFlag.get())
    }

    func testDeepCopyIsolationForHighlightContainerSpanAndParagraphStyle() throws {
        // TextHighlight deep copy
        let h1 = TextHighlight()
        h1.userInfo = ["k": "v1"]
        let innerBorder = TextBorder.border(with: .red, cornerRadius: 2)
        h1.border = innerBorder
        let h2 = try XCTUnwrap(h1.copy() as? TextHighlight)
        (h2.attributes[.bsBorder] as? TextBorder)?.cornerRadius = 99
        XCTAssertEqual((h1.attributes[.bsBorder] as? TextBorder)?.cornerRadius, 2)

        // TextContainer deep copy
        let c1 = TextContainer.container(with: CGSize(width: 100, height: 100))
        let path = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 10, height: 10))
        c1.exclusionPaths = [path]
        let c2 = try XCTUnwrap(c1.copy() as? TextContainer)
        c2.exclusionPaths?.first?.addLine(to: CGPoint(x: 50, y: 50))
        XCTAssertNotEqual(c1.exclusionPaths?.first?.bounds, c2.exclusionPaths?.first?.bounds)

        // BSTextBuilderSpan reuse isolation (using copy-before-write to avoid Foundation NSAttributeDictionary interning)
        let baseSpan = "tag".bs.border(BSTextBorderStyle(fillColor: .systemYellow, cornerRadius: 3))
        let derivedSpan = baseSpan.border(BSTextBorderStyle(fillColor: .systemGreen, cornerRadius: 12))
        let builtBase = baseSpan.asAttributedString()
        let builtDerived = derivedSpan.asAttributedString()
        let baseBorder = try XCTUnwrap(builtBase.attribute(.bsBorder, at: 0, effectiveRange: nil) as? TextBorder)
        let derivedBorder = try XCTUnwrap(builtDerived.attribute(.bsBorder, at: 0, effectiveRange: nil) as? TextBorder)
        XCTAssertEqual(baseBorder.cornerRadius, 3)
        XCTAssertEqual(derivedBorder.cornerRadius, 12)

        let builtA = (builtBase.mutableCopy() as! NSMutableAttributedString)
        let copiedBorder = try XCTUnwrap(baseBorder.copy() as? TextBorder)
        copiedBorder.cornerRadius = 42
        builtA.addAttribute(.bsBorder, value: copiedBorder, range: NSRange(location: 0, length: builtA.length))
        XCTAssertEqual((builtA.attribute(.bsBorder, at: 0, effectiveRange: nil) as? TextBorder)?.cornerRadius, 42)
        XCTAssertEqual((builtBase.attribute(.bsBorder, at: 0, effectiveRange: nil) as? TextBorder)?.cornerRadius, 3)

        // ParagraphStyle setter must not mutate shared NSMutableParagraphStyle
        let sharedStyle = NSMutableParagraphStyle()
        sharedStyle.lineSpacing = 2
        let text = NSMutableAttributedString(string: "AABB", attributes: [.paragraphStyle: sharedStyle])
        text.bs_set(lineSpacing: 16, range: NSRange(location: 0, length: 2))
        XCTAssertEqual(text.bs_lineSpacing(at: 0), 16)
        XCTAssertEqual(text.bs_lineSpacing(at: 2), 2)
    }

    // MARK: - 3. Async Rendering & Layout Cache Poisoning Defense

    @MainActor
    func testAsyncLayerClampedRenderScaleAndZeroSizeCancelsStaleTask() async {
        let clamped = TextAsyncLayer.clampedRenderScale(for: CGSize(width: 390, height: 20_000), requestedScale: 3)
        XCTAssertGreaterThan(clamped, 0)
        XCTAssertLessThan(clamped, 3)
        XCTAssertLessThanOrEqual(390 * clamped, 8_192)
        XCTAssertLessThanOrEqual(20_000 * clamped, 8_192)
        XCTAssertLessThanOrEqual((390 * clamped) * (20_000 * clamped), 16_777_216)

        let layer = TextAsyncLayer()
        layer.displaysAsynchronously = true
        layer.bounds = CGRect(x: 0, y: 0, width: 100, height: 40)

        let displayStarted = expectation(description: "First async task started")
        let firstTaskDone = expectation(description: "First async task observed cancellation")
        let zeroTaskDone = expectation(description: "Zero-size early exit completed")
        let releaseGate = ThreadSafeFlag()
        let cancelledFlag = ThreadSafeFlag()

        let firstTask = TextAsyncLayerDisplayTask()
        firstTask.display = { _, _, isCancelled in
            displayStarted.fulfill()
            let deadline = CFAbsoluteTimeGetCurrent() + 2.0
            while !releaseGate.get() && CFAbsoluteTimeGetCurrent() < deadline {
                Thread.sleep(forTimeInterval: 0.005)
            }
            cancelledFlag.set(isCancelled())
            firstTaskDone.fulfill()
        }
        let zeroTask = TextAsyncLayerDisplayTask()
        zeroTask.display = { _, _, _ in }
        zeroTask.didDisplay = { _, finished in
            if finished {
                zeroTaskDone.fulfill()
            }
        }

        let firstDelegate = AsyncLayerSentinelSpyDelegate(task: firstTask)
        layer.delegate = firstDelegate
        layer.display()
        await fulfillment(of: [displayStarted], timeout: 2.0)

        let zeroDelegate = AsyncLayerSentinelSpyDelegate(task: zeroTask)
        layer.delegate = zeroDelegate
        layer.bounds = .zero
        layer.display()
        releaseGate.set(true)

        await fulfillment(of: [zeroTaskDone, firstTaskDone], timeout: 3.0)
        XCTAssertTrue(cancelledFlag.get(), "Zero-size early exit must cancel previously dispatched async display task")
    }

    @MainActor
    func testLayoutCacheRejectsUnsafeTruncationTokensDistinguishesStylesAndSkipsLongDocSlices() {
        let cache = BSTextLayoutCache(totalCostLimit: 200_000, countLimit: 100)
        let shortText = NSAttributedString(string: "Hello world repeated for truncation testing.", attributes: [.font: UIFont.systemFont(ofSize: 15)])

        // Reject UIView attachment in truncationToken
        let viewToken = NSMutableAttributedString.bs_attachmentString(
            with: UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 12)),
            contentMode: .center,
            attachmentSize: CGSize(width: 12, height: 12),
            alignTo: .systemFont(ofSize: 15),
            alignment: .center
        )!
        let cView = TextContainer.container(with: CGSize(width: 120, height: 40))
        cView.truncationToken = viewToken
        XCTAssertFalse(cache.isEligible(container: cView, text: shortText, range: NSRange(location: 0, length: shortText.length)))

        // Reject closure-bearing TextHighlight in truncationToken
        let highlightToken = NSMutableAttributedString(string: "...More")
        let highlight = TextHighlight()
        highlight.tapAction = { _, _, _, _ in }
        highlightToken.bs_set(textHighlight: highlight, range: NSRange(location: 0, length: highlightToken.length))
        let cClosure = TextContainer.container(with: CGSize(width: 120, height: 40))
        cClosure.truncationToken = highlightToken
        XCTAssertFalse(cache.isEligible(container: cClosure, text: shortText, range: NSRange(location: 0, length: shortText.length)))

        // Distinguish truncationToken styles
        let tokenA = NSAttributedString(string: "…", attributes: [.foregroundColor: UIColor.red, .font: UIFont.systemFont(ofSize: 15)])
        let tokenB = NSAttributedString(string: "…", attributes: [.foregroundColor: UIColor.blue, .font: UIFont.systemFont(ofSize: 15)])
        let cA = TextContainer.container(with: CGSize(width: 80, height: 24))
        cA.maximumNumberOfRows = 1
        cA.truncationType = .end
        cA.truncationToken = tokenA
        let cB = TextContainer.container(with: CGSize(width: 80, height: 24))
        cB.maximumNumberOfRows = 1
        cB.truncationType = .end
        cB.truncationToken = tokenB
        let lA = cache.layout(container: cA, text: shortText, displayScale: 2)
        let lB = cache.layout(container: cB, text: shortText, displayScale: 2)
        XCTAssertNotNil(lA)
        XCTAssertNotNil(lB)
        XCTAssertFalse(lA === lB, "Different truncationToken styles must not collide in cache")

        // Reject long document even with small slice range
        let longText = NSAttributedString(string: String(repeating: "A", count: cache.maxCharacterLength + 50))
        let cNormal = TextContainer.container(with: CGSize(width: 200, height: 100))
        XCTAssertFalse(cache.isEligible(container: cNormal, text: longText, range: NSRange(location: 0, length: 10)))
    }

    // MARK: - 4. Pasteboard Privacy Probe, IME Composition, SwiftUI Reentrancy & ScrollDelegate

    @MainActor
    func testPasteboardCanPasteUsesMetadataWithoutUnarchiving() {
        let pb = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: pb.name) }

        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 200, height: 80))
        tv.allowsPasteAttributedString = false
        tv.allowsPasteImage = false

        // Corrupted archive data under UTTypeAttributedString
        pb.items = [[UIPasteboard.UTTypeAttributedString: Data("not-a-valid-archive".utf8)]]
        XCTAssertFalse(tv._canPaste(from: pb))

        tv.allowsPasteAttributedString = true
        XCTAssertTrue(tv._canPaste(from: pb), "Metadata check must succeed without attempting to unarchive corrupted payload")

        // Image metadata check respects allowsPasteImage
        pb.items = [["public.png": Data([0x89, 0x50, 0x4E, 0x47])]]
        XCTAssertFalse(tv._canPaste(from: pb))
        tv.allowsPasteImage = true
        XCTAssertTrue(tv._canPaste(from: pb))
    }

    @MainActor
    func testIMECompositionProtectsMarkedTextAndPlainScrollDelegateIsPreserved() {
        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 240, height: 80))
        let parser = TextSimpleMarkdownParser()
        tv.textParser = parser
        tv.setMarkedText("ni hao", selectedRange: NSRange(location: 6, length: 0))

        XCTAssertNotNil(tv._markedTextRange)
        XCTAssertNotNil(tv.markedTextRange)
        XCTAssertFalse(tv._parseText(), "_parseText must bail out during active IME composition")

        tv.unmarkText()
        XCTAssertNil(tv._markedTextRange)

        // Plain UIScrollViewDelegate must not be silently dropped
        let scrollSpy = PlainScrollViewDelegateSpy()
        tv.delegate = scrollSpy
        XCTAssertTrue(tv.delegate === scrollSpy)
        (tv as UIScrollViewDelegate).scrollViewDidScroll?(tv)
        XCTAssertEqual(scrollSpy.didScrollCount, 1)
    }

    @MainActor
    func testSwiftUITextViewWrapperCoordinatorPreventsReentrancyDuringUpdate() {
        var writes = 0
        var value = "hello"
        let binding = Binding(
            get: { value },
            set: { newValue in
                writes += 1
                value = newValue
            }
        )
        let wrapper = BSTextViewWrapper(text: binding)
        let coordinator = wrapper.makeCoordinator()
        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 200, height: 80))
        tv.text = "updated-from-swiftui"
        tv.delegate = coordinator

        coordinator.isApplyingSwiftUIUpdate = true
        coordinator.textViewDidChange(tv)
        coordinator.isApplyingSwiftUIUpdate = false
        XCTAssertEqual(writes, 0, "textViewDidChange must ignore updates applied by SwiftUI")

        coordinator.textViewDidChange(tv)
        XCTAssertEqual(writes, 1)
        XCTAssertEqual(value, "updated-from-swiftui")
    }

    // MARK: - 5. Crash Fixes, Regressions & Offscreen Pixel Checks

    @MainActor
    func testCrashFixesAndModelInvariants() {
        // textStyling at beginningOfDocument .backward must not crash
        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 200, height: 80))
        tv.text = "Hello"
        let styling = tv.textStyling(at: tv.beginningOfDocument, in: .backward)
        XCTAssertNotNil(styling)

        // baseWritingDirection with NSParagraphStyle must not crash
        let para = NSMutableParagraphStyle()
        para.baseWritingDirection = .rightToLeft
        tv.attributedText = NSAttributedString(string: "مرحبا", attributes: [.paragraphStyle: para])
        let dir = tv.baseWritingDirection(for: tv.beginningOfDocument, in: .forward)
        XCTAssertEqual(dir, .rightToLeft)

        // TextBinding(deleteConfirm: false) must delete directly
        let bound = NSMutableAttributedString(string: "AB")
        bound.bs_set(textBinding: TextBinding.binding(with: false), range: NSRange(location: 0, length: 2))
        tv.attributedText = bound
        tv.selectedRange = NSRange(location: 2, length: 0)
        tv.deleteBackward()
        XCTAssertEqual(tv.text, "")

        // TextPosition & TextRange hash overflow safety + NSSet value equality
        let p1 = TextPosition(offset: 128, affinity: .forward)
        let p2 = TextPosition(offset: 128, affinity: .forward)
        XCTAssertEqual(p1.hash, p2.hash)
        XCTAssertEqual(NSSet(array: [p1, p2]).count, 1)

        let r1 = TextRange(range: NSRange(location: 128, length: 12))
        let r2 = TextRange(range: NSRange(location: 128, length: 12))
        XCTAssertEqual(r1.hash, r2.hash)
        XCTAssertEqual(NSSet(array: [r1, r2]).count, 1)

        // bs_verticalGlyphForm defaults to false
        let plain = NSAttributedString(string: "abc")
        XCTAssertFalse(plain.bs_verticalGlyphForm(at: 0))

        // TextAttribute.textAttributeGetType for .font returns .all
        XCTAssertEqual(TextAttribute.textAttributeGetType(name: NSAttributedString.Key.font.rawValue), .all)

        // Nested BSTextShadowStyle preserves full subShadow chain
        let grandChild = BSTextShadowStyle(color: .blue, offset: CGSize(width: 2, height: 2), radius: 5)
        let child = BSTextShadowStyle(color: .green, offset: CGSize(width: 1, height: 1), radius: 3, subShadow: [grandChild])
        let sibling = BSTextShadowStyle(color: .red, offset: CGSize(width: 3, height: 3), radius: 7)
        let root = BSTextShadowStyle(color: .black, offset: .zero, radius: 1, subShadow: [child, sibling])
        let textShadow = root.toTextShadow()
        XCTAssertEqual(textShadow.radius, 1)
        XCTAssertEqual(textShadow.subShadow?.radius, 3)
        XCTAssertEqual(textShadow.subShadow?.subShadow?.radius, 5)
        XCTAssertEqual(textShadow.subShadow?.subShadow?.subShadow?.radius, 7)
    }

    func testMarkdownParserReDoSResistanceAndCodeBlockCornerRadius() throws {
        let parser = TextSimpleMarkdownParser()
        let adversarial = String(repeating: "    \n", count: 500)
        let input = NSMutableAttributedString(string: adversarial)

        let start = CFAbsoluteTimeGetCurrent()
        _ = parser.parseText(input, selectedRange: nil)
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        XCTAssertLessThan(elapsed, 0.1, "Markdown parser exhibited excessive backtracking: \(elapsed)s")

        let codeSample = NSMutableAttributedString(string: "header\n\n    let x = 1\n    let y = 2\n")
        XCTAssertTrue(parser.parseText(codeSample, selectedRange: nil))
        let codeRange = (codeSample.string as NSString).range(of: "let x = 1")
        let blockBorder = try XCTUnwrap(codeSample.attribute(.bsBlockBorder, at: codeRange.location, effectiveRange: nil) as? TextBorder)
        XCTAssertEqual(blockBorder.cornerRadius, 3, accuracy: 0.01)
    }

    func testOffscreenPixelRenderingForBorderFractionalStrokeAndTruncation() throws {
        let text = NSMutableAttributedString(string: "Border & Stroke Truncation Check")
        let full = NSRange(location: 0, length: text.length)
        text.addAttribute(.font, value: UIFont.systemFont(ofSize: 16), range: full)
        text.addAttribute(.foregroundColor, value: UIColor.black, range: full)
        text.addAttribute(.strokeColor, value: UIColor.systemRed, range: NSRange(location: 0, length: 6))
        text.addAttribute(.strokeWidth, value: NSNumber(value: -1.5), range: NSRange(location: 0, length: 6))
        let border = TextBorder.border(with: .single, lineWidth: 1, strokeColor: .systemBlue)
        border.cornerRadius = 3
        text.bs_set(textBorder: border, range: NSRange(location: 0, length: 15))

        let container = TextContainer.container(with: CGSize(width: 140, height: 28))
        container.maximumNumberOfRows = 1
        container.truncationType = .end
        container.truncationToken = NSAttributedString(string: "…", attributes: [.font: UIFont.systemFont(ofSize: 16), .foregroundColor: UIColor.systemPurple])

        let layout = try XCTUnwrap(TextLayout(container: container, text: text))
        let size = CGSize(width: 140, height: 28)
        let pass1 = renderToRGBA(size: size) { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            layout.draw(in: ctx, size: size, point: .zero, view: nil, layer: nil, debug: nil, cancel: nil)
        }
        let pass2 = renderToRGBA(size: size) { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            layout.draw(in: ctx, size: size, point: .zero, view: nil, layer: nil, debug: nil, cancel: nil)
        }
        let hasDrawnPixel = stride(from: 0, to: pass1.count, by: 4).contains { idx in
            pass1[idx] < 240 || pass1[idx + 1] < 240 || pass1[idx + 2] < 240
        }
        XCTAssertTrue(hasDrawnPixel)
        XCTAssertEqual(pass1, pass2, "Offscreen rendering should be deterministic across identical passes")
    }
}
