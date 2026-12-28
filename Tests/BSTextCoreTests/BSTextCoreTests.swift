import XCTest
import Foundation
import CoreText
import CoreGraphics
@testable import BSTextCore

@objc(BSTextCoreTestsCustomSecureMarker)
private final class CustomSecureMarker: NSObject, NSSecureCoding {
    static var supportsSecureCoding: Bool { true }
    func encode(with coder: NSCoder) {}
    required init?(coder: NSCoder) { super.init() }
}

final class BSTextCoreTests: XCTestCase {

    // MARK: - Tokens

    func testRenderContextLayoutMetricsKeyIgnoresAppearance() {
        let light = BSTextRenderContext(displayScale: 3, colorScheme: .light, contrast: .standard, layoutDirection: .rightToLeft)
        let dark = BSTextRenderContext(displayScale: 3, colorScheme: .dark, contrast: .high, layoutDirection: .rightToLeft)
        XCTAssertNotEqual(light, dark)
        XCTAssertEqual(light.layoutMetricsKey, dark.layoutMetricsKey)
        XCTAssertEqual(light.layoutMetricsKey.hashValue, dark.layoutMetricsKey.hashValue)
    }

    func testColorTokenDynamicResolutionAndHashing() {
        let dynamicToken = BSTextColorToken.dynamic(id: "semantic.body") { ctx in
            let v: CGFloat = (ctx.colorScheme == .dark) ? 1.0 : 0.0
            let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            var comps: [CGFloat] = [v, v, v, 1.0]
            return CGColor(colorSpace: space, components: &comps)!
        }
        let sameID = BSTextColorToken.dynamic(id: "semantic.body") { _ in CGColor(gray: 0.5, alpha: 1) }
        XCTAssertEqual(dynamicToken, sameID)
        XCTAssertEqual(dynamicToken.hashValue, sameID.hashValue)

        let lightColor = dynamicToken.resolveCGColor(in: BSTextRenderContext(colorScheme: .light))
        let darkColor = dynamicToken.resolveCGColor(in: BSTextRenderContext(colorScheme: .dark))
        XCTAssertEqual(lightColor.components?.first ?? -1, 0.0, accuracy: 0.001)
        XCTAssertEqual(darkColor.components?.first ?? -1, 1.0, accuracy: 0.001)

        XCTAssertEqual(BSTextColorPalette.lightDefault.primaryText.resolveCGColor(in: .default).alpha, 1.0, accuracy: 0.001)
        XCTAssertEqual(BSTextColorPalette.darkDefault.primaryText.resolveCGColor(in: .default).components?.first ?? -1, 1.0, accuracy: 0.001)
    }

    func testFontDescriptorEdgeInsetsAndCTLineWrapper() {
        let desc = BSTextFontDescriptor.system(size: 16, traits: [.bold])
        let font = desc.makeCTFont()
        XCTAssertEqual(CTFontGetSize(font), 16, accuracy: 0.1)

        let insets = BSTextEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
        XCTAssertEqual(insets.inverted, BSTextEdgeInsets(top: -1, left: -2, bottom: -3, right: -4))
        XCTAssertEqual(insets.rotatedVertical, BSTextEdgeInsets(top: 2, left: 3, bottom: 4, right: 1))

        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Hello Core"))
        let wrapped = BSImmutableCTLine(line)
        XCTAssertGreaterThan(CTLineGetGlyphCount(wrapped.ctLine), 0)
    }

    // MARK: - Archiver Registry

    func testArchiverRegistryIsIdempotentAndThreadSafe() {
        let before = BSTextCoreArchiverRegistry.allowedClassesSnapshot().count
        BSTextCoreArchiverRegistry.registerAllowedClass(TextBackedString.self)
        let afterDuplicate = BSTextCoreArchiverRegistry.allowedClassesSnapshot().count
        XCTAssertEqual(before, afterDuplicate)

        BSTextCoreArchiverRegistry.registerAllowedClass(CustomSecureMarker.self)
        XCTAssertTrue(BSTextCoreArchiverRegistry.allowedClassesSnapshot().contains { $0 == CustomSecureMarker.self })
    }

    // MARK: - Namespace & Orthogonal Line Styles

    func testNamespaceOrthogonalLineStyleAndStringUtilities() {
        let opts = BSTextLineStyleOptions(thickness: .thick, pattern: .dash)
        XCTAssertEqual(opts.thickness, .thick)
        XCTAssertEqual(opts.pattern, .dash)
        XCTAssertEqual(opts.rawValue, TextLineStyle.thick.rawValue | TextLineStyle.patternDash.rawValue)

        let sample = "a🚀b🚀c"
        XCTAssertEqual(sample.bs.utf16Length, 7)
        XCTAssertEqual(sample.bs.ranges(of: "🚀").count, 2)
        XCTAssertEqual(sample.bs.substring(nsRange: NSRange(location: 1, length: 2)), "🚀")
        XCTAssertNil(sample.bs.substring(nsRange: NSRange(location: 1, length: 1)))
    }

    // MARK: - Core Attributes, Value Equality & Secure Coding

    func testCoreAttributeTypesAndSecureCodingModels() throws {
        XCTAssertEqual(TextAttribute.textAttributeGetType(name: "NSFont"), .all)
        XCTAssertEqual(TextAttribute.textAttributeGetType(name: "NSUnderline"), .uiKitAndCoreText)
        XCTAssertEqual(TextAttribute.textAttributeGetType(name: "CTCharacterShapeAttributeName"), .coreTextAndBSText)
        XCTAssertEqual(TextAttribute.textAttributeGetType(name: "NSCharacterShape"), .coreTextAndBSText)
        XCTAssertEqual(TextAttribute.textAttributeGetType(name: TextAttribute.textBackedStringAttributeName), .bsText)

        let b1 = TextBackedString.stringWithString(":)")
        let b2 = TextBackedString.stringWithString(":)")
        XCTAssertEqual(b1, b2)
        XCTAssertEqual(b1.hash, b2.hash)
        let bData = try NSKeyedArchiver.archivedData(withRootObject: b1, requiringSecureCoding: true)
        let bDecoded = try NSKeyedUnarchiver.unarchivedObject(ofClass: TextBackedString.self, from: bData)
        XCTAssertEqual(bDecoded, b1)

        let bind1 = TextBinding.binding(with: true)
        let bindData = try NSKeyedArchiver.archivedData(withRootObject: bind1, requiringSecureCoding: true)
        let bindDecoded = try NSKeyedUnarchiver.unarchivedObject(ofClass: TextBinding.self, from: bindData)
        XCTAssertEqual(bindDecoded, bind1)
    }

    // MARK: - TextRubyAnnotation & TextRunDelegate

    func testRubyAnnotationAndRunDelegateSafety() throws {
        let ruby = TextRubyAnnotation()
        ruby.textBefore = "zhù yīn"
        ruby.sizeFactor = 0.45
        XCTAssertNotNil(ruby.ctRubyAnnotation())
        let rubyData = try NSKeyedArchiver.archivedData(withRootObject: ruby, requiringSecureCoding: true)
        let rubyDecoded = try NSKeyedUnarchiver.unarchivedObject(ofClass: TextRubyAnnotation.self, from: rubyData)
        XCTAssertEqual(rubyDecoded?.textBefore, "zhù yīn")

        let owned = TextRunDelegate()
        owned.width = 20
        owned.ascent = 14
        owned.descent = 4
        owned.userInfo = NSMutableDictionary(dictionary: ["k": "v"])
        let ownedCT = owned.ctRunDelegate
        XCTAssertNotNil(TextRunDelegate.delegate(from: ownedCT))

        // External non-owned CTRunDelegate must return nil safely.
        var externalCallbacks = CTRunDelegateCallbacks(
            version: kCTRunDelegateVersion1,
            dealloc: { _ in },
            getAscent: { _ in 10 },
            getDescent: { _ in 2 },
            getWidth: { _ in 10 }
        )
        let externalCT = CTRunDelegateCreate(&externalCallbacks, UnsafeMutableRawPointer(bitPattern: 0x1234)!)!
        XCTAssertNil(TextRunDelegate.delegate(from: externalCT))

        let copied = owned.copy() as! TextRunDelegate
        copied.userInfo?["k"] = "mutated"
        XCTAssertEqual(owned.userInfo?["k"] as? String, "v")
    }

    // MARK: - Entity Detection

    func testEntityDetectorPriorityAndNonOverlap() {
        let input = "Ping @alice about https://example.com/@alice #swift6 dev@example.com"
        let matches = BSTextEntityDetector.detectEntities(in: input, options: .all)
        XCTAssertTrue(matches.contains { $0.kind == .mention && $0.value == "@alice" })
        XCTAssertTrue(matches.contains { $0.kind == .url && $0.value.contains("example.com") })
        XCTAssertTrue(matches.contains { $0.kind == .hashtag && $0.value == "#swift6" })
        XCTAssertTrue(matches.contains { $0.kind == .email && $0.value == "dev@example.com" })

        for i in 1..<matches.count {
            XCTAssertLessThanOrEqual(matches[i - 1].range.location + matches[i - 1].range.length, matches[i].range.location)
        }
    }

    // MARK: - Undo Stack

    func testUndoStackDeltaRoundTrip() {
        let stack = BSTextUndoStack(maximumUndoLevel: 10)
        let base = NSAttributedString(string: "Hello World")
        stack.reset(baseline: base, selectedRange: NSRange(location: 11, length: 0))

        let edited = NSAttributedString(string: "Hello Swift 6 World")
        stack.saveCheckpoint(currentText: edited, selectedRange: NSRange(location: 13, length: 0))
        XCTAssertEqual(stack.undoCount, 1)

        let undone = stack.undo(currentText: edited, currentSelectedRange: NSRange(location: 13, length: 0))
        XCTAssertEqual(undone?.text.string, "Hello World")
        let redone = stack.redo(currentText: undone!.text, currentSelectedRange: undone!.selectedRange)
        XCTAssertEqual(redone?.text.string, "Hello Swift 6 World")
    }

    // MARK: - Pure Utilities

    func testAffineTransformAndPixelAlignmentAndContentFit() {
        let expected = CGAffineTransform(translationX: 12, y: -7)
            .rotated(by: BSTextCoreUtilities.radians(fromDegrees: 30))
            .scaledBy(x: 1.5, y: 0.75)
        let before = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 0, y: 10)]
        let after = before.map { $0.applying(expected) }
        let solved = BSTextCoreUtilities.affineTransform(from: before, to: after)
        XCTAssertEqual(solved.a, expected.a, accuracy: 1e-5)
        XCTAssertEqual(solved.b, expected.b, accuracy: 1e-5)
        XCTAssertEqual(solved.c, expected.c, accuracy: 1e-5)
        XCTAssertEqual(solved.d, expected.d, accuracy: 1e-5)
        XCTAssertEqual(solved.tx, expected.tx, accuracy: 1e-5)
        XCTAssertEqual(solved.ty, expected.ty, accuracy: 1e-5)

        let collinear = [CGPoint(x: 0, y: 0), CGPoint(x: 5, y: 5), CGPoint(x: 10, y: 10)]
        XCTAssertEqual(BSTextCoreUtilities.affineTransform(from: collinear, to: after), .identity)

        XCTAssertEqual(BSTextCoreUtilities.cgFloatPixelRound(1.34, scale: 3), 4.0 / 3.0, accuracy: 1e-6)
        XCTAssertEqual(BSTextCoreUtilities.cgFloatPixelHalf(1.0, scale: 2), 1.25, accuracy: 1e-6)
        XCTAssertTrue(BSTextCoreUtilities.isLinebreakString("\r\n"))
        XCTAssertEqual(BSTextCoreUtilities.linebreakTailLength("abc\r\n"), 2)

        let fitted = BSTextCoreUtilities.rectFit(rect: CGRect(x: 0, y: 0, width: 100, height: 100), size: CGSize(width: 20, height: 40), mode: .left)
        XCTAssertEqual(fitted.size, CGSize(width: 20, height: 40))
        XCTAssertEqual(fitted.origin, CGPoint(x: 0, y: 30))

        XCTAssertTrue(BSTextCoreUtilities.verticalFormRotateCharacterSet.contains("中"))
        XCTAssertTrue(BSTextCoreUtilities.verticalFormRotateAndMoveCharacterSet.contains("。"))
    }
}
