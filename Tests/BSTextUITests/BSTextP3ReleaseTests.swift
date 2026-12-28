import XCTest
import UIKit
import CoreText
@testable import BSTextCore
@testable import BSTextRender
@testable import BSTextEditor
@testable import BSTextCompat
import BSText

@MainActor
private final class ShouldEndEditingSpyDelegate: NSObject, TextViewDelegate {
    var allowEndEditing = true

    func textViewShouldEndEditing(_ textView: BSTextView) -> Bool {
        return allowEndEditing
    }
}

@MainActor
private final class AlwaysFirstResponderBSTextView: BSTextView {
    override var isFirstResponder: Bool {
        return true
    }
}

final class BSTextP3ReleaseTests: XCTestCase {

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

    private func averageLuma(of pixels: [UInt8]) -> Double {
        let pixelCount = pixels.count / 4
        var sum = 0.0
        var count = 0.0
        for i in 0..<pixelCount {
            let offset = i * 4
            let a = Double(pixels[offset + 3])
            if a > 20 {
                let r = Double(pixels[offset])
                let g = Double(pixels[offset + 1])
                let b = Double(pixels[offset + 2])
                sum += 0.299 * r + 0.587 * g + 0.114 * b
                count += 1
            }
        }
        return count > 0 ? sum / count : 0
    }

    func testVerticalCJKWithEmojiDoesNotCrash() throws {
        let text = NSAttributedString(
            string: "竖排测试🚀👨‍👩‍👧‍👦中文\n第二行abc",
            attributes: [.font: UIFont.systemFont(ofSize: 18), .foregroundColor: UIColor.black]
        )
        let container = TextContainer.container(with: CGSize(width: 240, height: 240))
        container.isVerticalForm = true
        let layout = try XCTUnwrap(TextLayout(container: container, text: text))
        XCTAssertGreaterThan(layout.lines.count, 0)

        let size = CGSize(width: 240, height: 240)
        let pixels = renderToRGBA(size: size) { ctx in
            layout.draw(in: ctx, size: size, point: .zero, view: nil, layer: nil, debug: nil, cancel: nil)
        }
        let nonTransparent = stride(from: 3, to: pixels.count, by: 4).contains { pixels[$0] > 0 }
        XCTAssertTrue(nonTransparent)
    }

    func testStrikethroughDrawsWithNonZeroOffsetAndHandlesNilColorWithoutCrash() throws {
        let text = NSMutableAttributedString(string: "StrikeTest")
        let fullRange = NSRange(location: 0, length: text.length)
        text.addAttribute(.font, value: UIFont.systemFont(ofSize: 20), range: fullRange)
        // Intentionally omit both kCTForegroundColorAttributeName and decoration.color
        let deco = TextDecoration.decoration(with: .single)
        deco.width = nil
        deco.color = nil
        text.bs_set(textStrikethrough: deco, range: fullRange)

        let layout = try XCTUnwrap(TextLayout(containerSize: CGSize(width: 200, height: 50), text: text))
        let size = CGSize(width: 200, height: 50)
        let pixels = renderToRGBA(size: size) { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            layout.draw(in: ctx, size: size, point: .zero, view: nil, layer: nil, debug: nil, cancel: nil)
        }
        let hasDrawnPixel = stride(from: 0, to: pixels.count, by: 4).contains { idx in
            pixels[idx] < 200 || pixels[idx + 1] < 200 || pixels[idx + 2] < 200
        }
        XCTAssertTrue(hasDrawnPixel)
    }

    func testBSTextLineStyleOptionsPreservesCombinedPatternFlags() throws {
        let deco = BSTextDecorationStyle(style: [.single, .patternDash], width: 2, color: .systemBlue).toTextDecoration()
        XCTAssertEqual(deco.styleOptions, [.single, .patternDash])
        let decoCopy = try XCTUnwrap(deco.copy() as? TextDecoration)
        XCTAssertEqual(decoCopy.styleOptions, [.single, .patternDash])

        let border = BSTextBorderStyle(lineStyle: [.double, .patternDot], strokeWidth: 1, strokeColor: .systemRed).toTextBorder()
        XCTAssertEqual(border.lineStyleOptions, [.double, .patternDot])
        let borderCopy = try XCTUnwrap(border.copy() as? TextBorder)
        XCTAssertEqual(borderCopy.lineStyleOptions, [.double, .patternDot])

        let attr = NSMutableAttributedString(string: "Dashed")
        attr.bs_set(textUnderline: deco, range: NSRange(location: 0, length: attr.length))
        attr.bs_set(textBorder: border, range: NSRange(location: 0, length: attr.length))
        let data = TextArchiver.archivedData(withRootObject: attr)
        let decoded = try XCTUnwrap(TextUnarchiver.unarchiveObject(with: data) as? NSAttributedString)
        XCTAssertEqual(decoded.bs_textUnderline(at: 0)?.styleOptions, [.single, .patternDash])
        XCTAssertEqual(decoded.bs_textBorder(at: 0)?.lineStyleOptions, [.double, .patternDot])
    }

    @MainActor
    func testBSTextViewCanResignFirstResponderRespectsDelegate() {
        let tv = AlwaysFirstResponderBSTextView(frame: CGRect(x: 0, y: 0, width: 200, height: 80))
        let spy = ShouldEndEditingSpyDelegate()
        tv.delegate = spy

        spy.allowEndEditing = false
        XCTAssertFalse(tv.canResignFirstResponder)

        spy.allowEndEditing = true
        XCTAssertTrue(tv.canResignFirstResponder)
    }

    @MainActor
    func testBSTextViewIncrementalEditsAndPastePreserveUndoStack() {
        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 300, height: 120))
        tv.allowsUndoAndRedo = true
        tv.allowsPasteAttributedString = true
        tv.attributedText = NSAttributedString(string: "Base", attributes: [.font: UIFont.systemFont(ofSize: 15)])
        tv.selectedRange = NSRange(location: 4, length: 0)
        tv.bs.saveUndoCheckpoint()

        tv.insertText(" Text")
        tv.bs.saveUndoCheckpoint()

        tv.selectedRange = NSRange(location: 0, length: 4)
        tv.bs.toggleFontTrait(.traitBold)
        XCTAssertTrue(tv.bs.canUndo)

        tv.bs.toggleUnderline()
        XCTAssertTrue(tv.bs.canUndo)

        tv.selectedRange = NSRange(location: tv.text.utf16.count, length: 0)
        tv.bs.insertAttachment(BSTextAttachment.badge("TAG", fill: .systemBlue))
        XCTAssertTrue(tv.bs.canUndo)

        let testPasteboard = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: testPasteboard.name) }
        testPasteboard.bs_AttributedString = NSAttributedString(string: "!", attributes: [.font: UIFont.boldSystemFont(ofSize: 15)])
        tv._paste(from: testPasteboard)

        XCTAssertTrue(tv.text.hasSuffix("!"))
        XCTAssertTrue(tv.bs.canUndo)

        // Repeatedly undoing must walk back all the way to "Base".
        var steps = 0
        while tv.bs.canUndo && steps < 10 {
            tv.bs.undo()
            steps += 1
        }
        XCTAssertEqual(tv.text, "Base")
        XCTAssertGreaterThanOrEqual(steps, 4)
    }

    func testDarkModeDynamicColorRendersDifferentPixelsUnderDarkTraits() throws {
        let dynamicColor = UIColor { traits in
            traits.userInterfaceStyle == .dark ? .white : .black
        }
        let text = NSMutableAttributedString(string: "DARKMODE")
        text.addAttribute(.font, value: UIFont.boldSystemFont(ofSize: 22), range: NSRange(location: 0, length: text.length))
        // Deliberately freeze light CGColor into kCTForegroundColorAttributeName, matching real bs_set(color:) behavior.
        text.bs_set(color: dynamicColor, range: NSRange(location: 0, length: text.length))

        let layout = try XCTUnwrap(TextLayout(containerSize: CGSize(width: 220, height: 50), text: text))
        let size = CGSize(width: 220, height: 50)

        var lightPixels: [UInt8] = []
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            lightPixels = renderToRGBA(size: size) { ctx in
                layout.draw(in: ctx, size: size, point: .zero, view: nil, layer: nil, debug: nil, cancel: nil)
            }
        }
        var darkPixels: [UInt8] = []
        UITraitCollection(userInterfaceStyle: .dark).performAsCurrent {
            darkPixels = renderToRGBA(size: size) { ctx in
                layout.draw(in: ctx, size: size, point: .zero, view: nil, layer: nil, debug: nil, cancel: nil)
            }
        }

        let lightLuma = averageLuma(of: lightPixels)
        let darkLuma = averageLuma(of: darkPixels)
        XCTAssertLessThan(lightLuma, 60)
        XCTAssertGreaterThan(darkLuma, 150)
        XCTAssertGreaterThan(darkLuma - lightLuma, 120)
    }

    func testLayoutCacheAndImageLoaderConcurrentConfigMutationsAreTSanClean() {
        let cache = BSTextLayoutCache(totalCostLimit: 100_000, countLimit: 50)
        let loader = BSTextDefaultImageLoader(memoryCostLimit: 1024 * 1024, countLimit: 10)
        let container = TextContainer.container(with: CGSize(width: 200, height: 100))
        let imgData = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).pngData { ctx in
            UIColor.systemTeal.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }

        DispatchQueue.concurrentPerform(iterations: 20) { i in
            if i.isMultiple(of: 2) {
                cache.isEnabled = (i % 4 == 0)
                cache.maxCharacterLength = 500 + i
                loader.maxAnimatedFrames = 10 + i
            } else {
                let localText = NSAttributedString(string: "Concurrent safety check", attributes: [.font: UIFont.systemFont(ofSize: 14)])
                _ = cache.layout(container: container, text: localText, displayScale: 2)
                _ = loader.decodeImage(data: imgData, scale: 2)
            }
        }
        XCTAssertGreaterThanOrEqual(loader.maxAnimatedFrames, 10)
    }

    func testTextRubyAnnotationPreservesNilPositionsAndSecureCoding() throws {
        let ruby = TextRubyAnnotation()
        ruby.textBefore = "かな"
        ruby.alignment = .center
        ruby.overhang = .auto
        XCTAssertNil(ruby.textAfter)

        let data = try NSKeyedArchiver.archivedData(withRootObject: ruby, requiringSecureCoding: true)
        let unarchiver = try NSKeyedUnarchiver(forReadingFrom: data)
        unarchiver.requiresSecureCoding = true
        let decoded = try XCTUnwrap(unarchiver.decodeObject(of: TextRubyAnnotation.self, forKey: NSKeyedArchiveRootObjectKey))
        unarchiver.finishDecoding()

        XCTAssertEqual(decoded.textBefore, "かな")
        XCTAssertNil(decoded.textAfter)
        XCTAssertEqual(decoded.alignment, .center)

        let ctRuby = try XCTUnwrap(decoded.ctRubyAnnotation())
        XCTAssertEqual(CTRubyAnnotationGetTextForPosition(ctRuby, .before) as String?, "かな")
        XCTAssertNil(CTRubyAnnotationGetTextForPosition(ctRuby, .after))
    }
}
