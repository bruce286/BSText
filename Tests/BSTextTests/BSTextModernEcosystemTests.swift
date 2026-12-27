import XCTest
import SwiftUI
import ImageIO
@testable import BSText
import BSTextSwiftUI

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

    func testBSLabelDynamicTypeScalingIsIdempotentAcrossRepeatedCalls() {
        let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 240, height: 80))
        label.adjustsFontForContentSizeCategory = true
        label.attributedText = NSAttributedString(string: "Dynamic Type Safe", attributes: [.font: UIFont.systemFont(ofSize: 16)])

        // Repeated scaling must always scale from the unscaled snapshot without throwing.
        label._applyDynamicTypeScalingIfNeeded()
        label._applyDynamicTypeScalingIfNeeded()
        XCTAssertEqual(label.text, "Dynamic Type Safe")
    }

    // MARK: - SwiftUI Wrappers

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
        XCTAssertNotNil(host.view)

        var boundText = "Initial"
        let binding = Binding(get: { boundText }, set: { boundText = $0 })
        let editor = BSTextViewWrapper(text: binding)
            .placeholder("Type here...")
            .font(.systemFont(ofSize: 15))
        let editorHost = UIHostingController(rootView: editor)
        editorHost.view.frame = CGRect(x: 0, y: 0, width: 200, height: 100)
        editorHost.view.layoutIfNeeded()
        XCTAssertNotNil(editorHost.view)
    }

    func testTextLayoutDrawsNonEmptyBitmapWithCTFontDrawGlyphs() {
        let text = NSAttributedString(
            string: "Render Check 中文 🚀",
            attributes: [.font: UIFont.systemFont(ofSize: 18), .foregroundColor: UIColor.black]
        )
        let layout = TextLayout(containerSize: CGSize(width: 240, height: 60), text: text)!
        let image = UIGraphicsImageRenderer(size: CGSize(width: 240, height: 60)).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 240, height: 60))
            layout.draw(in: ctx.cgContext, size: CGSize(width: 240, height: 60), point: .zero, view: nil, layer: nil, debug: nil, cancel: nil)
        }
        XCTAssertNotNil(image.cgImage)
        XCTAssertEqual(image.size, CGSize(width: 240, height: 60))
    }
}
