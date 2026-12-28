import XCTest
import UIKit
import CoreText
import ImageIO
import SwiftUI
import os
@testable import BSTextCore
@testable import BSTextRender
@testable import BSTextEditor
@testable import BSTextCompat
import BSText
#if canImport(BSTextSwiftUI)
import BSTextSwiftUI
#endif

// MARK: - Test Doubles

private final class WeakTargetSpy: NSObject {}

private final class StubAnimatedPasteboardLoader: BSTextImageLoader, @unchecked Sendable {
    let payload: Data
    let uti: String

    init(payload: Data, uti: String) {
        self.payload = payload
        self.uti = uti
    }

    func decodeImage(data: Data, scale: CGFloat) -> BSTextLoadedImage? {
        return BSTextDefaultImageLoader.shared.decodeImage(data: data, scale: scale)
    }

    func animatedImagePasteboardData(for image: UIImage) -> (data: Data, pasteboardType: String)? {
        return (payload, uti)
    }

    func loadImage(
        from url: URL,
        scale: CGFloat,
        completion: @escaping @Sendable (Result<BSTextLoadedImage, Error>) -> Void
    ) -> BSTextImageLoadCancellable? {
        return nil
    }
}

private final class CountingURLProtocol: URLProtocol {
    private struct State: Sendable {
        var requestCount = 0
        var responseData = Data()
    }
    private static let state = OSAllocatedUnfairLock(initialState: State())

    static func reset(responseData: Data) {
        state.withLock {
            $0.requestCount = 0
            $0.responseData = responseData
        }
    }

    static var requestCount: Int {
        state.withLock { $0.requestCount }
    }

    private static var responseData: Data {
        state.withLock { $0.responseData }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        return request.url?.host == "bstext-test.invalid"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        return request
    }

    override func startLoading() {
        let data = Self.state.withLock { state -> Data in
            state.requestCount += 1
            return state.responseData
        }
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "image/png"]
        )!
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self = self else { return }
            self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            self.client?.urlProtocol(self, didLoad: data)
            self.client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

// MARK: - Phase 2 & 3 Verification Tests

final class BSTextPhase2And3VerificationTests: XCTestCase {

    // MARK: - Helpers

    private func renderToRGBA(size: CGSize, traits: UITraitCollection? = nil, draw: @escaping (CGContext) -> Void) -> [UInt8] {
        let width = Int(size.width)
        let height = Int(size.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let execute = {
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
        }
        if let traits = traits {
            traits.performAsCurrent(execute)
        } else {
            execute()
        }
        return pixels
    }

    private func averageLuma(of pixels: [UInt8]) -> Double {
        let pixelCount = pixels.count / 4
        var sum = 0.0
        for i in 0..<pixelCount {
            let offset = i * 4
            sum += 0.299 * Double(pixels[offset]) + 0.587 * Double(pixels[offset + 1]) + 0.114 * Double(pixels[offset + 2])
        }
        return pixelCount > 0 ? sum / Double(pixelCount) : 0
    }

    private func makeSolidPNGData(size: CGSize = CGSize(width: 8, height: 8), color: UIColor = .systemBlue) -> Data {
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            color.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
        return image.pngData()!
    }

    private func makeGIFData(frameCount: Int, size: CGSize, colorAt: (Int) -> UIColor) -> Data {
        let gifData = NSMutableData()
        let dest = CGImageDestinationCreateWithData(gifData, "com.compuserve.gif" as CFString, frameCount, nil)!
        let fileProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary
        CGImageDestinationSetProperties(dest, fileProps)
        let frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.04]] as CFDictionary
        for idx in 0..<frameCount {
            let img = UIGraphicsImageRenderer(size: size).image { ctx in
                colorAt(idx).setFill()
                ctx.fill(CGRect(origin: .zero, size: size))
            }
            CGImageDestinationAddImage(dest, img.cgImage!, frameProps)
        }
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return gifData as Data
    }

    private func makeOrientedJPEGData(orientation: CGImagePropertyOrientation) -> Data {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 6)).image { ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 12, height: 6))
        }
        let output = NSMutableData()
        let dest = CGImageDestinationCreateWithData(output, "public.jpeg" as CFString, 1, nil)!
        let props: [CFString: Any] = [kCGImagePropertyOrientation: orientation.rawValue]
        CGImageDestinationAddImage(dest, img.cgImage!, props as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return output as Data
    }

    private func pixelRGB(of image: UIImage) -> (r: Int, g: Int, b: Int) {
        let cg = image.cgImage!
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { ptr in
            let ctx = CGContext(
                data: ptr.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return (Int(pixel[0]), Int(pixel[1]), Int(pixel[2]))
    }

    // MARK: - 1. CoreText Side-Table Zero Leak

    @MainActor
    func testCoreTextSideTableZeroLeakForUIViewAndHighlightClosure() {
        weak var weakView: UIView?
        weak var weakTarget: WeakTargetSpy?
        weak var weakLayout: TextLayout?

        autoreleasepool {
            let spyView = UIView(frame: CGRect(x: 0, y: 0, width: 16, height: 16))
            let target = WeakTargetSpy()
            weakView = spyView
            weakTarget = target

            let text = NSMutableAttributedString(string: "Hi ")
            let attach = NSMutableAttributedString.bs_attachmentString(
                with: spyView,
                contentMode: .center,
                attachmentSize: CGSize(width: 16, height: 16),
                alignTo: .systemFont(ofSize: 16),
                alignment: .center
            )!
            text.append(attach)
            text.append(NSAttributedString(string: " overflow truncation check trailing long text to force truncation"))
            text.addAttribute(.font, value: UIFont.systemFont(ofSize: 16), range: NSRange(location: 0, length: text.length))

            let highlight = TextHighlight()
            highlight.tapAction = { _, _, _, _ in
                _ = target
            }
            text.bs_set(textHighlight: highlight, range: NSRange(location: 0, length: 12))

            let container = TextContainer.container(with: CGSize(width: 120, height: 24))
            container.maximumNumberOfRows = 1
            container.truncationType = .end
            container.truncationToken = NSAttributedString(string: "…", attributes: [.font: UIFont.systemFont(ofSize: 16)])

            let layout = TextLayout(container: container, text: text)
            weakLayout = layout
            XCTAssertTrue(layout != nil)
            XCTAssertTrue(layout?.needTruncation == true)
            XCTAssertTrue(layout?.containsHighlight == true)
            XCTAssertEqual(layout?.attachments?.count, 1)
        }

        let drain = expectation(description: "Drain main queue")
        DispatchQueue.main.async { drain.fulfill() }
        wait(for: [drain], timeout: 1.0)

        XCTAssertTrue(weakLayout == nil)
        XCTAssertTrue(weakView == nil, "CoreText side-table must prevent UIView attachment leak")
        XCTAssertTrue(weakTarget == nil, "CoreText side-table must prevent TextHighlight closure capture leak")
    }

    // MARK: - 2. Pure Swift textCGAffineTransformGet

    func testPureSwiftTextCGAffineTransformGetAccuracyAndSingularFallback() {
        let expected = CGAffineTransform(translationX: 17.5, y: -23.25)
            .rotated(by: 0.65)
            .scaledBy(x: 2.25, y: 0.8)

        let before = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 3), CGPoint(x: -4, y: 12)]
        let after = before.map { $0.applying(expected) }
        let solved = TextUtilities.textCGAffineTransformGet(from: before, after)

        XCTAssertEqual(solved.a, expected.a, accuracy: 1e-5)
        XCTAssertEqual(solved.b, expected.b, accuracy: 1e-5)
        XCTAssertEqual(solved.c, expected.c, accuracy: 1e-5)
        XCTAssertEqual(solved.d, expected.d, accuracy: 1e-5)
        XCTAssertEqual(solved.tx, expected.tx, accuracy: 1e-5)
        XCTAssertEqual(solved.ty, expected.ty, accuracy: 1e-5)

        let collinear = [CGPoint(x: 0, y: 0), CGPoint(x: 5, y: 5), CGPoint(x: 10, y: 10)]
        let singular = TextUtilities.textCGAffineTransformGet(from: collinear, after)
        XCTAssertEqual(singular, .identity)
    }

    // MARK: - 3. Zero-YYImage Animated Pasteboard Protocol

    @MainActor
    func testCustomImageLoaderAnimatedPasteboardDataProtocol() {
        let previous = BSTextImagePipeline.shared.loader
        let gifBytes = makeGIFData(frameCount: 2, size: CGSize(width: 4, height: 4)) { $0 == 0 ? .red : .blue }
        BSTextImagePipeline.shared.loader = StubAnimatedPasteboardLoader(payload: gifBytes, uti: "com.compuserve.gif")
        defer { BSTextImagePipeline.shared.loader = previous }

        let pb = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: pb.name) }

        let staticImg = UIImage(data: makeSolidPNGData())!
        let attr = NSMutableAttributedString.bs_attachmentString(
            with: staticImg,
            contentMode: .center,
            attachmentSize: CGSize(width: 8, height: 8),
            alignTo: .systemFont(ofSize: 14),
            alignment: .center
        )!
        pb.bs_AttributedString = attr

        let gifItem = pb.data(forPasteboardType: "com.compuserve.gif", inItemSet: IndexSet(integersIn: 0..<pb.numberOfItems))?.first
        XCTAssertEqual(gifItem, gifBytes)
    }

    // MARK: - 4. Truncation & Bounding Rect Fixes

    func testStartAndMiddleTruncationSingleEllipsisAndBoundingRectOrigin() throws {
        let source = NSAttributedString(
            string: "Alpha Beta Gamma Delta Epsilon Zeta Eta Theta Iota Kappa Lambda",
            attributes: [.font: UIFont.systemFont(ofSize: 16)]
        )
        let token = NSAttributedString(string: "…", attributes: [.font: UIFont.systemFont(ofSize: 16)])

        for mode in [TextTruncationType.start, .middle, .end] {
            let container = TextContainer.container(with: CGSize(width: 120, height: 24))
            container.maximumNumberOfRows = 1
            container.truncationType = mode
            container.truncationToken = token

            let layout = try XCTUnwrap(TextLayout(container: container, text: source))
            XCTAssertTrue(layout.needTruncation)
            let truncated = try XCTUnwrap(layout.truncatedLine)
            let truncatedCTLine = try XCTUnwrap(truncated.ctLine)
            XCTAssertGreaterThan(CTLineGetGlyphCount(truncatedCTLine), 0)

            // Render truncatedLine token with a sentinel attribute so we can count exact token runs.
            let markedToken = NSAttributedString(string: "…", attributes: [
                .font: UIFont.systemFont(ofSize: 16),
                NSAttributedString.Key("BSTestTruncationSentinel"): true
            ])
            let markedContainer = TextContainer.container(with: CGSize(width: 120, height: 24))
            markedContainer.maximumNumberOfRows = 1
            markedContainer.truncationType = mode
            markedContainer.truncationToken = markedToken
            let markedLayout = try XCTUnwrap(TextLayout(container: markedContainer, text: source))
            let markedLine = try XCTUnwrap(markedLayout.truncatedLine)
            let markedCTLine = try XCTUnwrap(markedLine.ctLine)
            let markedRuns = CTLineGetGlyphRuns(markedCTLine) as? [CTRun] ?? []
            let tokenRunCount = markedRuns.reduce(0) { count, run in
                let attrs = CTRunGetAttributes(run) as? [NSAttributedString.Key: Any]
                return count + ((attrs?[NSAttributedString.Key("BSTestTruncationSentinel")] as? Bool == true) ? 1 : 0)
            }
            XCTAssertEqual(tokenRunCount, 1, "Mode \(mode.rawValue) must contain exactly 1 truncation token run")
        }

        // First line empty run must not pull textBoundingRect.origin back to (0, 0)
        let para = NSMutableParagraphStyle()
        para.firstLineHeadIndent = 40
        para.headIndent = 40
        let indented = NSAttributedString(string: "\nIndented", attributes: [
            .font: UIFont.systemFont(ofSize: 16),
            .paragraphStyle: para
        ])
        let indentedLayout = try XCTUnwrap(TextLayout(containerSize: CGSize(width: 240, height: 100), text: indented))
        XCTAssertGreaterThan(indentedLayout.textBoundingRect.origin.x, 30, "Empty leading line must not pull bounding rect origin.x to 0")
    }

    // MARK: - 5. BiDi Mixed Selection & ZWJ Emoji Boundaries

    @MainActor
    func testBiDiSelectionRectsAndZWJEmojiCursorSafety() throws {
        let bidi = NSAttributedString(
            string: "Hello مرحبا World",
            attributes: [.font: UIFont.systemFont(ofSize: 16)]
        )
        let bidiLayout = try XCTUnwrap(TextLayout(containerSize: CGSize(width: 300, height: 50), text: bidi))
        let range = TextRange(range: NSRange(location: 3, length: 9)) // crosses LTR -> RTL
        let rects = bidiLayout.selectionRects(for: range)
        XCTAssertGreaterThanOrEqual(rects.count, 2, "Cross-direction BiDi selection should split into multiple visual rects")

        for emoji in ["👨‍👩‍👧‍👦", "👍🏽", "🇺🇸"] {
            let text = NSAttributedString(string: "A\(emoji)B", attributes: [.font: UIFont.systemFont(ofSize: 20)])
            let layout = try XCTUnwrap(TextLayout(containerSize: CGSize(width: 200, height: 50), text: text))
            let nsStr = text.string as NSString
            let emojiRange = nsStr.range(of: emoji)
            XCTAssertGreaterThan(emojiRange.length, 1)

            // Probing positions inside the composed sequence must snap to start or end, never interior.
            let lineRect = layout.lines[0].bounds
            for frac in stride(from: 0.0, through: 1.0, by: 0.05) {
                let pt = CGPoint(x: lineRect.minX + lineRect.width * frac, y: lineRect.midY)
                if let pos = layout.closestPosition(to: pt) {
                    let isInside = pos.offset > emojiRange.location && pos.offset < (emojiRange.location + emojiRange.length)
                    XCTAssertFalse(isInside, "Cursor offset \(pos.offset) split composed emoji \(emoji) range \(emojiRange)")
                }
            }
        }
    }

    // MARK: - 6. Dynamic Dark Mode Shadow & Value Equality

    func testDynamicShadowDarkModeAndStyleValueEquality() throws {
        let dynamicColor = UIColor { traits in
            traits.userInterfaceStyle == .dark ? .white : .black
        }
        let text = NSMutableAttributedString(string: "Shadow", attributes: [
            .font: UIFont.boldSystemFont(ofSize: 24),
            .foregroundColor: UIColor.gray
        ])
        text.bs_set(textShadow: TextShadow.shadowWithColor(dynamicColor, offset: CGSize(width: 3, height: 3), radius: 2), range: NSRange(location: 0, length: text.length))

        let size = CGSize(width: 140, height: 48)
        let layout = try XCTUnwrap(TextLayout(containerSize: size, text: text))

        let lightPixels = renderToRGBA(size: size, traits: UITraitCollection(userInterfaceStyle: .light)) { ctx in
            UIColor.gray.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            layout.draw(in: ctx, size: size, point: .zero, view: nil, layer: nil, debug: nil, cancel: nil)
        }
        let darkPixels = renderToRGBA(size: size, traits: UITraitCollection(userInterfaceStyle: .dark)) { ctx in
            UIColor.gray.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            layout.draw(in: ctx, size: size, point: .zero, view: nil, layer: nil, debug: nil, cancel: nil)
        }
        XCTAssertNotEqual(averageLuma(of: lightPixels), averageLuma(of: darkPixels), accuracy: 0.5)

        // Value-based equality & hash
        let b1 = TextBorder.border(with: .systemBlue, cornerRadius: 4)
        let b2 = TextBorder.border(with: .systemBlue, cornerRadius: 4)
        XCTAssertTrue(b1.isEqual(b2))
        XCTAssertEqual(b1.hash, b2.hash)

        let d1 = TextDecoration.decoration(with: .single, width: 2, color: .systemRed)
        let d2 = TextDecoration.decoration(with: .single, width: 2, color: .systemRed)
        XCTAssertTrue(d1.isEqual(d2))
        XCTAssertEqual(d1.hash, d2.hash)

        let s1 = TextShadow.shadowWithColor(.black, offset: CGSize(width: 1, height: 2), radius: 3)
        let s2 = TextShadow.shadowWithColor(.black, offset: CGSize(width: 1, height: 2), radius: 3)
        XCTAssertTrue(s1.isEqual(s2))
        XCTAssertEqual(s1.hash, s2.hash)

        let bs1 = TextBackedString.stringWithString("abc")
        let bs2 = TextBackedString.stringWithString("abc")
        XCTAssertTrue(bs1.isEqual(bs2))
        XCTAssertEqual(bs1.hash, bs2.hash)

        let tb1 = TextBinding.binding(with: true)
        let tb2 = TextBinding.binding(with: true)
        XCTAssertTrue(tb1.isEqual(tb2))
        XCTAssertEqual(tb1.hash, tb2.hash)
    }

    // MARK: - 7. BSTextDefaultImageLoader Enhancements

    func testDefaultImageLoaderScaleCacheEXIFSamplingDownsampleAndRequestCoalescing() throws {
        // EXIF orientation preserved
        let orientedData = makeOrientedJPEGData(orientation: .right)
        let oriented = try XCTUnwrap(BSTextDefaultImageLoader.shared.decodeImage(data: orientedData, scale: 2))
        XCTAssertEqual(oriented.image.imageOrientation, .right)

        // 119-frame GIF sampled to 10 frames covering the tail frame
        let loader = BSTextDefaultImageLoader()
        loader.maxAnimatedFrames = 10
        let gif119 = makeGIFData(frameCount: 119, size: CGSize(width: 6, height: 6)) { idx in
            idx == 118 ? .green : .red
        }
        let decoded119 = try XCTUnwrap(loader.decodeImage(data: gif119, scale: 1))
        let frames = try XCTUnwrap(decoded119.image.images)
        XCTAssertEqual(frames.count, 10)
        let lastRGB = pixelRGB(of: frames.last!)
        XCTAssertGreaterThan(lastRGB.g, lastRGB.r, "Evenly sampled frames must cover the tail frame")

        // Oversized animated GIF downsampled to maxAnimatedPixelSize
        loader.maxAnimatedPixelSize = 32
        let bigGif = makeGIFData(frameCount: 3, size: CGSize(width: 120, height: 60)) { _ in .blue }
        let decodedBig = try XCTUnwrap(loader.decodeImage(data: bigGif, scale: 1))
        let bigFrame = try XCTUnwrap(decodedBig.image.images?.first)
        XCTAssertLessThanOrEqual(max(bigFrame.cgImage!.width, bigFrame.cgImage!.height), 32)

        // URLProtocol request coalescing + scale-isolated cache
        let pngData = makeSolidPNGData(size: CGSize(width: 12, height: 12), color: .orange)
        CountingURLProtocol.reset(responseData: pngData)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CountingURLProtocol.self]
        let session = URLSession(configuration: config)
        let netLoader = BSTextDefaultImageLoader(session: session)
        let url = URL(string: "https://bstext-test.invalid/coalesce.png")!

        let group = DispatchGroup()
        let loadedCount = OSAllocatedUnfairLock(initialState: 0)
        for _ in 0..<5 {
            group.enter()
            netLoader.loadImage(from: url, scale: 2) { result in
                if case .success = result {
                    loadedCount.withLock { $0 += 1 }
                }
                group.leave()
            }
        }
        XCTAssertEqual(group.wait(timeout: .now() + 3.0), .success)
        XCTAssertEqual(loadedCount.withLock { $0 }, 5)
        XCTAssertEqual(CountingURLProtocol.requestCount, 1, "Concurrent requests for same (url, scale) must coalesce")

        // Scale cache isolation: scale 3 returns image with scale == 3 without overwriting scale 2
        final class ScaleResultBox: @unchecked Sendable {
            private let lock = NSLock()
            private var value: CGFloat = 0
            func set(_ v: CGFloat) { lock.lock(); value = v; lock.unlock() }
            func get() -> CGFloat { lock.lock(); defer { lock.unlock() }; return value }
        }
        let exp2 = expectation(description: "scale 2 hit")
        let exp3 = expectation(description: "scale 3 fetch")
        let scale2Box = ScaleResultBox()
        let scale3Box = ScaleResultBox()
        netLoader.loadImage(from: url, scale: 2) { res in
            if case .success(let img) = res { scale2Box.set(img.image.scale) }
            exp2.fulfill()
        }
        netLoader.loadImage(from: url, scale: 3) { res in
            if case .success(let img) = res { scale3Box.set(img.image.scale) }
            exp3.fulfill()
        }
        wait(for: [exp2, exp3], timeout: 3.0)
        XCTAssertEqual(scale2Box.get(), 2, accuracy: 0.01)
        XCTAssertEqual(scale3Box.get(), 3, accuracy: 0.01)
    }

    // MARK: - 8. BSLabel / BSTextView / TextContainerView

    @MainActor
    func testLabelTextViewModifierOwnershipImmutableSnapshotDynamicTypeAccessibilityAndContainerView() {
        let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 200, height: 60))
        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 200, height: 80))

        // Strong ownership of temporary linePositionModifier
        autoreleasepool {
            let temp = TextLinePositionSimpleModifier()
            temp.fixedLineHeight = 26
            label.linePositionModifier = temp
            tv.linePositionModifier = temp
        }
        XCTAssertNotNil(label.linePositionModifier)
        XCTAssertNotNil(tv.linePositionModifier)

        // Immutable _attributedText snapshot isolation
        let external = NSMutableAttributedString(string: "Snapshot", attributes: [.font: UIFont.systemFont(ofSize: 15)])
        label.attributedText = external
        tv.attributedText = external
        external.append(NSAttributedString(string: " MUTATED"))
        XCTAssertEqual(label.attributedText?.string, "Snapshot")
        XCTAssertEqual(tv.attributedText?.string, "Snapshot")

        // Dynamic Type preferredFont does not double-scale and updates on font change
        let bodyFont = UIFont.preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.font = bodyFont
        label.text = "Dynamic"
        let firstSize = label.attributedText?.bs_font(at: 0)?.pointSize ?? 0
        XCTAssertEqual(firstSize, bodyFont.pointSize, accuracy: 1.5, "preferredFont must not be double-scaled")

        let titleFont = UIFont.preferredFont(forTextStyle: .title1)
        label.font = titleFont
        let updatedSize = label.attributedText?.bs_font(at: 0)?.pointSize ?? 0
        XCTAssertGreaterThan(updatedSize, firstSize)

        // Icon-only highlight accessibilityCustomActions + prefersSegmentedAccessibility
        var tapped = false
        let iconAttr = NSMutableAttributedString(string: "Start ")
        let attach = NSMutableAttributedString.bs_attachmentString(
            with: UIImage(data: makeSolidPNGData())!,
            contentMode: .center,
            attachmentSize: CGSize(width: 16, height: 16),
            alignTo: .systemFont(ofSize: 16),
            alignment: .center
        )!
        let highlight = TextHighlight()
        highlight.userInfo = ["accessibilityLabel": "Open Profile"]
        highlight.tapAction = { _, _, _, _ in tapped = true }
        attach.bs_set(textHighlight: highlight, range: NSRange(location: 0, length: attach.length))
        iconAttr.append(attach)

        let a11yLabel = BSLabel(frame: CGRect(x: 0, y: 0, width: 200, height: 44))
        a11yLabel.attributedText = iconAttr
        let actions = a11yLabel.accessibilityCustomActions ?? []
        XCTAssertTrue(actions.contains(where: { $0.name == "Open Profile" }))

        a11yLabel.prefersSegmentedAccessibility = true
        XCTAssertFalse(a11yLabel.isAccessibilityElement)
        let elements = (a11yLabel.accessibilityElements as? [UIAccessibilityElement]) ?? []
        let targetEl = elements.first(where: { $0.accessibilityLabel == "Open Profile" })
        XCTAssertNotNil(targetEl)
        XCTAssertTrue(targetEl?.accessibilityActivate() == true)
        XCTAssertTrue(tapped)

        // TextContainerView background forwardingTarget safety
        final class UncheckedContainerViewBox: @unchecked Sendable {
            let view: TextContainerView
            init(_ view: TextContainerView) { self.view = view }
        }
        let containerView = TextContainerView(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
        containerView.hostView = UIView()
        let box = UncheckedContainerViewBox(containerView)
        let bgExp = expectation(description: "Background forwardingTarget")
        DispatchQueue.global().async {
            let target = box.view.forwardingTarget(for: #selector(UIView.layoutSubviews))
            XCTAssertNil(target)
            bgExp.fulfill()
        }
        wait(for: [bgExp], timeout: 2.0)
    }

    // MARK: - 9. SwiftUI BSLabelView & BSTextViewWrapper

    @MainActor
    func testSwiftUIBSLabelViewSizingTruncationAndTextViewWrapperAutoHeight() throws {
        if #available(iOS 16.0, *) {
            // BSLabelView preserves explicit child font when .font modifier is applied
            let mixed = NSMutableAttributedString(string: "Big Default")
            mixed.addAttribute(.font, value: UIFont.boldSystemFont(ofSize: 28), range: NSRange(location: 0, length: 3))
            let labelView = BSLabelView(attributedText: mixed)
                .font(.systemFont(ofSize: 12))
                .numberOfLines(1)
            let host = UIHostingController(rootView: labelView)
            host.view.frame = CGRect(x: 0, y: 0, width: 220, height: 60)
            host.view.layoutIfNeeded()
            let mixedSize = host.sizeThatFits(in: CGSize(width: 220, height: 100))
            XCTAssertGreaterThan(mixedSize.height, 26, "Explicit 28pt child font must be preserved over 12pt fallback")

            // Truncation token change affects measured size on constrained single-line label
            let longStr = "A very long single line string that definitely needs truncation"
            let hostShort = UIHostingController(rootView: BSLabelView(text: longStr, font: .systemFont(ofSize: 15), numberOfLines: 1).truncationToken(NSAttributedString(string: "…", attributes: [.font: UIFont.systemFont(ofSize: 15)])))
            let hostTall = UIHostingController(rootView: BSLabelView(text: longStr, font: .systemFont(ofSize: 15), numberOfLines: 1).truncationToken(NSAttributedString(string: "…MORE", attributes: [.font: UIFont.systemFont(ofSize: 30)])))
            let s1 = hostShort.sizeThatFits(in: CGSize(width: 140, height: 100))
            let s2 = hostTall.sizeThatFits(in: CGSize(width: 140, height: 100))
            XCTAssertGreaterThan(s2.height, s1.height)

            // BSTextViewWrapper isScrollEnabled(false) grows with multiline text
            let singleHost = UIHostingController(rootView: BSTextViewWrapper(text: "One line", font: .systemFont(ofSize: 16)).isScrollEnabled(false))
            let multiHost = UIHostingController(rootView: BSTextViewWrapper(text: "Line 1\nLine 2\nLine 3\nLine 4", font: .systemFont(ofSize: 16)).isScrollEnabled(false))
            let singleSize = singleHost.sizeThatFits(in: CGSize(width: 200, height: 500))
            let multiSize = multiHost.sizeThatFits(in: CGSize(width: 200, height: 500))
            XCTAssertGreaterThan(multiSize.height, singleSize.height * 2.0)
        }
    }

    // MARK: - 10. Bridge Report, Paragraph Style & Orthogonal Line Style

    func testAttributedStringBridgeReportParagraphStyleAndOrthogonalLineStyle() throws {
        // Orthogonal line style
        let opts = BSTextLineStyleOptions(thickness: .double, pattern: .dash)
        XCTAssertEqual(opts.thickness, .double)
        XCTAssertEqual(opts.pattern, .dash)

        // Reverse init(from:) conversions
        let legacyShadow = TextShadow.shadowWithColor(.black, offset: CGSize(width: 2, height: 3), radius: 4)
        let styleShadow = BSTextShadowStyle(from: legacyShadow)
        XCTAssertEqual(styleShadow.offset, CGSize(width: 2, height: 3))
        XCTAssertEqual(styleShadow.radius, 4)

        let legacyDeco = TextDecoration.decoration(with: .single, width: 1.5, color: .systemBlue)
        let styleDeco = BSTextDecorationStyle(from: legacyDeco)
        XCTAssertEqual(styleDeco.width, 1.5)
        XCTAssertEqual(styleDeco.color, .systemBlue)

        let legacyBorder = TextBorder.border(with: .systemGreen, cornerRadius: 6)
        let styleBorder = BSTextBorderStyle(from: legacyBorder)
        XCTAssertEqual(styleBorder.fillColor, .systemGreen)
        XCTAssertEqual(styleBorder.cornerRadius, 6)

        // ParagraphStyle CoreText round-trip & immutability (CTParagraphStyle lacks hyphenationFactor natively)
        let mutablePara = NSMutableParagraphStyle()
        mutablePara.lineSpacing = 6.5
        mutablePara.defaultTabInterval = 36
        mutablePara.tabStops = [NSTextTab(textAlignment: .left, location: 48)]
        let ctPara = mutablePara.bs_CTStyle()
        let restored = NSParagraphStyle.bs_styleWith(ctStyle: ctPara)
        XCTAssertEqual(restored.lineSpacing, 6.5, accuracy: 0.01)
        XCTAssertEqual(restored.defaultTabInterval, 36, accuracy: 0.01)
        XCTAssertEqual(restored.tabStops.count, 1)
        XCTAssertFalse(restored is NSMutableParagraphStyle, "bs_styleWith(ctStyle:) should return an immutable NSParagraphStyle")

        // tabStops nil clears & NSNull removes attribute
        let withTabs = NSMutableAttributedString(string: "Hello")
        withTabs.bs_set(tabStops: [NSTextTab(textAlignment: .left, location: 40)], range: NSRange(location: 0, length: 5))
        withTabs.bs_set(tabStops: nil, range: NSRange(location: 0, length: 5))
        XCTAssertEqual(withTabs.bs_paragraphStyle(at: 0)?.tabStops.count, 0)

        withTabs.bs_set(attribute: .foregroundColor, value: UIColor.red, range: NSRange(location: 0, length: 5))
        withTabs.bs_set(attribute: .foregroundColor, value: NSNull(), range: NSRange(location: 0, length: 5))
        XCTAssertNil(withTabs.attribute(.foregroundColor, at: 0, effectiveRange: nil))

        // AttributedString bridge report (iOS 15+)
        if #available(iOS 15.0, *) {
            let rich = NSMutableAttributedString(string: "Link Text")
            let full = NSRange(location: 0, length: rich.length)
            let nsShadow = NSShadow()
            nsShadow.shadowBlurRadius = 3
            rich.addAttribute(.shadow, value: nsShadow, range: full)
            rich.addAttribute(.underlineColor, value: UIColor.systemRed, range: full)
            rich.bs_set(textUnderline: TextDecoration.decoration(with: .single, width: 1, color: .systemBlue), range: full)
            rich.bs_set(textBorder: TextBorder.border(with: .yellow, cornerRadius: 2), range: full)
            let linkHighlight = TextHighlight()
            linkHighlight.userInfo = ["entityValue": "https://example.com"]
            rich.bs_set(textHighlight: linkHighlight, range: full)

            let report = rich.bs.toStandardAttributedStringWithReport()
            XCTAssertTrue(report.droppedAttributeKeys.contains(.bsBorder))
            let bridgedBack = report.attributedString.bs.toNSAttributedString()
            XCTAssertNotNil(bridgedBack.attribute(.shadow, at: 0, effectiveRange: nil))
            XCTAssertNotNil(bridgedBack.attribute(.underlineColor, at: 0, effectiveRange: nil))
            XCTAssertNotNil(bridgedBack.attribute(.underlineStyle, at: 0, effectiveRange: nil))
            XCTAssertEqual((bridgedBack.attribute(.link, at: 0, effectiveRange: nil) as? URL)?.absoluteString, "https://example.com")
        }
    }
}
