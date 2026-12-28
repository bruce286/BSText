import XCTest
import SwiftUI
import ImageIO
@testable import BSTextCore
@testable import BSTextRender
@testable import BSTextEditor
@testable import BSTextCompat
import BSText
#if canImport(BSTextSwiftUI)
import BSTextSwiftUI
#endif

final class BSTextModernEcosystemTests: XCTestCase {

    // MARK: - ImageIO Default Loader (Static PNG & Animated GIF)

    func testDefaultImageLoaderDecodesStaticPNGAndAnimatedGIF() {
        let loader = BSTextDefaultImageLoader()
        loader.maxAnimatedFrames = 2

        let frame1 = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { ctx in
            UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        let pngData = frame1.pngData()!
        let staticResult = loader.decodeImage(data: pngData, scale: 2)
        XCTAssertNotNil(staticResult)
        XCTAssertFalse(staticResult!.isAnimated)

        // Synthesize a 3-frame animated GIF in memory via ImageIO.
        let gifData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(gifData, "com.compuserve.gif" as CFString, 3, nil) else {
            return XCTFail("Failed to create GIF destination")
        }
        let gifProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary
        CGImageDestinationSetProperties(dest, gifProps)
        let frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.1]] as CFDictionary
        for color in [UIColor.red, UIColor.green, UIColor.blue] {
            let img = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { ctx in
                color.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
            }
            CGImageDestinationAddImage(dest, img.cgImage!, frameProps)
        }
        XCTAssertTrue(CGImageDestinationFinalize(dest))

        let animResult = loader.decodeImage(data: gifData as Data, scale: 1)
        XCTAssertNotNil(animResult)
        XCTAssertTrue(animResult!.isAnimated)
        XCTAssertLessThanOrEqual(animResult!.image.images?.count ?? 0, 2)
    }

    // MARK: - Bounded Safe Layout Cache

    @MainActor
    func testLayoutCacheHitsAndEnforcesSafetyExclusions() {
        let cache = BSTextLayoutCache(totalCostLimit: 100_000, countLimit: 50)
        cache.maxCharacterLength = 500
        let container = TextContainer.container(with: CGSize(width: 240, height: 200))
        let text = NSAttributedString(string: "Cacheable rich text", attributes: [.font: UIFont.systemFont(ofSize: 15)])

        let first = cache.layout(container: container, text: text, displayScale: 2)
        let second = cache.layout(container: container, text: text, displayScale: 2)
        XCTAssertNotNil(first)
        XCTAssertTrue(first === second)

        // Exclusion 1: UIView attachment must NOT enter shared cache
        let withView = BSTextAttachment.view(UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))).asAttributedString()
        XCTAssertFalse(cache.isEligible(container: container, text: withView, range: NSRange(location: 0, length: withView.length)))

        // Exclusion 2: Highlight with tapAction closure must NOT enter shared cache
        let withClosure = "Tap".bs.onTap { _ in }.build()
        XCTAssertFalse(cache.isEligible(container: container, text: withClosure, range: NSRange(location: 0, length: withClosure.length)))

        // Exclusion 3: Very long text bypassed
        let tooLong = NSAttributedString(string: String(repeating: "a", count: 501))
        XCTAssertFalse(cache.isEligible(container: container, text: tooLong, range: NSRange(location: 0, length: tooLong.length)))

        // Exclusion 4: Custom path bypassed
        let pathContainer = TextContainer.container(with: CGSize(width: 200, height: 200))
        pathContainer.path = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 100, height: 100))
        XCTAssertFalse(cache.isEligible(container: pathContainer, text: text, range: NSRange(location: 0, length: text.length)))
    }

    // MARK: - Cooperative Async Layout

    func testTextLayoutAsyncComputesAndBSLabelCommits() async {
        BSTextLayoutCache.shared.removeAll()
        let container = TextContainer.container(with: CGSize(width: 200, height: 200))
        let text = NSAttributedString(string: "Async background layout", attributes: [.font: UIFont.systemFont(ofSize: 15)])

        let layout = await TextLayout.layoutAsync(container: container, text: text)
        XCTAssertNotNil(layout)
        XCTAssertEqual(layout?.text?.string, "Async background layout")

        let label = await MainActor.run { BSLabel(frame: CGRect(x: 0, y: 0, width: 200, height: 80)) }
        let exp = expectation(description: "setLayoutAsync completes")
        let task = await MainActor.run {
            let mainText = NSAttributedString(string: "Async background layout", attributes: [.font: UIFont.systemFont(ofSize: 15)])
            return label.bs.setLayoutAsync(text: mainText, container: container) { result in
                XCTAssertNotNil(result)
                exp.fulfill()
            }
        }
        await fulfillment(of: [exp], timeout: 3.0)
        _ = task
    }

    // MARK: - BSLabel Accessibility & Dynamic Type

    @MainActor
    func testBSLabelAccessibilityCustomActionsInvokeHighlight() {
        let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 200, height: 44))
        var tappedSubstring: String?
        let text = BSAttributedText {
            "Read "
            "Terms".bs.color(.systemBlue).onTap { ctx in
                tappedSubstring = ctx.substring
            }
        }
        .font(.systemFont(ofSize: 15))
        .build()
        label.attributedText = text

        let actions = label.accessibilityCustomActions ?? []
        XCTAssertEqual(actions.count, 1)
        XCTAssertEqual(actions[0].name, "Terms")
        XCTAssertTrue(actions[0].actionHandler!(actions[0]))
        XCTAssertEqual(tappedSubstring, "Terms")
    }

    @MainActor
    func testBSLabelDynamicTypeScalingIsIdempotentAcrossRepeatedCalls() {
        let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 240, height: 80))
        let baseFont = UIFont.preferredFont(forTextStyle: .body)
        label.attributedText = NSAttributedString(string: "Dynamic Type Safe", attributes: [.font: baseFont])

        let baselineSize = label.attributedText?.bs_font(at: 0)?.pointSize ?? 0
        label.adjustsFontForContentSizeCategory = true
        let scaledOnce = label.attributedText?.bs_font(at: 0)?.pointSize ?? 0

        // Repeated scaling must always scale from the unscaled snapshot (idempotent).
        label._applyDynamicTypeScalingIfNeeded()
        label._applyDynamicTypeScalingIfNeeded()
        let scaledRepeated = label.attributedText?.bs_font(at: 0)?.pointSize ?? 0
        XCTAssertEqual(scaledOnce, scaledRepeated, accuracy: 0.01)
        XCTAssertGreaterThan(scaledOnce, 0)

        // Turning off must restore the unscaled baseline font size.
        label.adjustsFontForContentSizeCategory = false
        let restoredSize = label.attributedText?.bs_font(at: 0)?.pointSize ?? 0
        XCTAssertEqual(restoredSize, baselineSize, accuracy: 0.01)
        XCTAssertEqual(label.text, "Dynamic Type Safe")
    }

    // MARK: - SwiftUI Wrappers

    @MainActor
    func testSwiftUIBSLabelViewInitDSLAndSizing() {
        let dslView = BSLabelView {
            "Hello ".bs.color(.label)
            BSTextAttachment.badge("NEW", fill: .systemBlue)
        }
        .numberOfLines(2)
        .displaysAsynchronously(false)

        let host = UIHostingController(rootView: dslView)
        host.view.frame = CGRect(x: 0, y: 0, width: 200, height: 60)
        host.view.layoutIfNeeded()
        let fitted = host.sizeThatFits(in: CGSize(width: 200, height: 200))
        XCTAssertGreaterThan(fitted.width, 0)
        XCTAssertGreaterThan(fitted.height, 0)

        var boundText = "Initial"
        let binding = Binding(get: { boundText }, set: { boundText = $0 })
        let editor = BSTextViewWrapper(text: binding)
            .placeholder("Type here...")
            .font(.systemFont(ofSize: 15))
        let coordinator = editor.makeCoordinator()
        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        tv.delegate = coordinator
        tv.text = "Initial"
        tv.insertText("!")
        XCTAssertEqual(boundText, "Initial!")

        let editorHost = UIHostingController(rootView: editor)
        editorHost.view.frame = CGRect(x: 0, y: 0, width: 200, height: 100)
        editorHost.view.layoutIfNeeded()
        XCTAssertGreaterThan(editorHost.sizeThatFits(in: CGSize(width: 200, height: 100)).height, 0)
    }

    func testTextLayoutDrawsNonEmptyBitmapWithCTFontDrawGlyphs() throws {
        let text = NSAttributedString(
            string: "Render Check 中文 🚀",
            attributes: [.font: UIFont.systemFont(ofSize: 18), .foregroundColor: UIColor.black]
        )
        let layout = try XCTUnwrap(TextLayout(containerSize: CGSize(width: 240, height: 60), text: text))
        let size = CGSize(width: 240, height: 60)
        let width = Int(size.width)
        let height = Int(size.height)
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
            ctx.translateBy(x: 0, y: size.height)
            ctx.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(ctx)
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            layout.draw(in: ctx, size: size, point: .zero, view: nil, layer: nil, debug: nil, cancel: nil)
            UIGraphicsPopContext()
        }
        let nonWhiteCount = stride(from: 0, to: pixels.count, by: 4).filter { idx in
            pixels[idx] < 240 || pixels[idx + 1] < 240 || pixels[idx + 2] < 240
        }.count
        XCTAssertGreaterThan(nonWhiteCount, 50)
    }
}
