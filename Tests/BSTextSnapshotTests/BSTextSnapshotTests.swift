import XCTest
import UIKit
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers
@testable import BSTextCore
@testable import BSTextRender
@testable import BSTextCompat

/// Zero-dependency offscreen CoreGraphics RGBA PNG golden-image snapshot test suite.
/// - Record baselines with `TEST_RUNNER_BSTEXT_RECORD_SNAPSHOTS=1` (or `BSTEXT_RECORD_SNAPSHOTS=1`).
/// - Verification mode strictly requires each PNG baseline to exist and checks:
///   per-channel diff `<= 2` and differing pixel ratio `<= 0.001`.
final class BSTextSnapshotTests: XCTestCase {

    private static let channelTolerance = 2
    private static let maxDiffPixelRatio = 0.001

    private struct RGBAImage {
        let width: Int
        let height: Int
        let bytes: [UInt8]
    }

    private struct DiffResult {
        let diffPixelCount: Int
        let totalPixels: Int
        let maxChannelDelta: Int
        var diffRatio: Double {
            guard totalPixels > 0 else { return 0 }
            return Double(diffPixelCount) / Double(totalPixels)
        }
    }

    private var snapshotsDirectoryURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("__Snapshots__", isDirectory: true)
    }

    private var isRecording: Bool {
        ProcessInfo.processInfo.environment["BSTEXT_RECORD_SNAPSHOTS"] == "1"
    }

    private func renderRGBA(
        size: CGSize,
        scale: CGFloat = 2,
        backgroundColor: UIColor = .white,
        userInterfaceStyle: UIUserInterfaceStyle = .light,
        draw: (CGContext, CGSize) -> Void
    ) -> RGBAImage {
        let pixelWidth = max(1, Int((size.width * scale).rounded()))
        let pixelHeight = max(1, Int((size.height * scale).rounded()))
        var bytes = [UInt8](repeating: 0, count: pixelWidth * pixelHeight * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

        guard let context = CGContext(
            data: &bytes,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: pixelWidth * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            fatalError("Failed to create offscreen RGBA CGContext")
        }

        // Flip to UIKit top-left coordinates.
        context.translateBy(x: 0, y: CGFloat(pixelHeight))
        context.scaleBy(x: scale, y: -scale)

        let traits = UITraitCollection(traitsFrom: [
            UITraitCollection(displayScale: scale),
            UITraitCollection(userInterfaceStyle: userInterfaceStyle)
        ])
        traits.performAsCurrent {
            context.setFillColor(backgroundColor.resolvedColor(with: traits).cgColor)
            context.fill(CGRect(origin: .zero, size: size))
            draw(context, size)
        }

        return RGBAImage(width: pixelWidth, height: pixelHeight, bytes: bytes)
    }

    private func renderLayout(
        text: NSAttributedString,
        container: TextContainer,
        canvasSize: CGSize,
        scale: CGFloat = 2,
        backgroundColor: UIColor = .white,
        userInterfaceStyle: UIUserInterfaceStyle = .light
    ) -> RGBAImage {
        let traits = UITraitCollection(traitsFrom: [
            UITraitCollection(displayScale: scale),
            UITraitCollection(userInterfaceStyle: userInterfaceStyle)
        ])
        var layout: TextLayout?
        traits.performAsCurrent {
            layout = TextLayout(container: container, text: text)
        }
        return renderRGBA(
            size: canvasSize,
            scale: scale,
            backgroundColor: backgroundColor,
            userInterfaceStyle: userInterfaceStyle
        ) { ctx, size in
            layout?.draw(in: ctx, size: size, point: .zero, view: nil, layer: nil, debug: nil, cancel: nil)
        }
    }

    private func writePNG(_ image: RGBAImage, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(image.bytes) as CFData),
              let cgImage = CGImage(
                  width: image.width,
                  height: image.height,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: image.width * 4,
                  space: colorSpace,
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: false,
                  intent: .defaultIntent
              ),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "BSTextSnapshotTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(domain: "BSTextSnapshotTests", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to finalize PNG"])
        }
    }

    private func readPNG(from url: URL) throws -> RGBAImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw NSError(domain: "BSTextSnapshotTests", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to decode PNG at \(url.path)"])
        }
        let width = cgImage.width
        let height = cgImage.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw NSError(domain: "BSTextSnapshotTests", code: 4, userInfo: [NSLocalizedDescriptionKey: "Failed to decode RGBA buffer"])
        }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return RGBAImage(width: width, height: height, bytes: bytes)
    }

    private func compare(_ actual: RGBAImage, with expected: RGBAImage) -> DiffResult? {
        guard actual.width == expected.width && actual.height == expected.height else {
            return nil
        }
        let totalPixels = actual.width * actual.height
        var diffCount = 0
        var maxDelta = 0
        for i in 0..<totalPixels {
            let offset = i * 4
            let dr = abs(Int(actual.bytes[offset]) - Int(expected.bytes[offset]))
            let dg = abs(Int(actual.bytes[offset + 1]) - Int(expected.bytes[offset + 1]))
            let db = abs(Int(actual.bytes[offset + 2]) - Int(expected.bytes[offset + 2]))
            let da = abs(Int(actual.bytes[offset + 3]) - Int(expected.bytes[offset + 3]))
            let pixelMax = max(max(dr, dg), max(db, da))
            if pixelMax > maxDelta {
                maxDelta = pixelMax
            }
            if pixelMax > Self.channelTolerance {
                diffCount += 1
            }
        }
        return DiffResult(diffPixelCount: diffCount, totalPixels: totalPixels, maxChannelDelta: maxDelta)
    }

    private func assertMatchesSnapshot(
        _ image: RGBAImage,
        named name: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let url = snapshotsDirectoryURL.appendingPathComponent("\(name).png")
        if isRecording {
            do {
                try writePNG(image, to: url)
            } catch {
                XCTFail("Failed to record snapshot \(name): \(error)", file: file, line: line)
            }
            return
        }

        guard FileManager.default.fileExists(atPath: url.path) else {
            XCTFail("Missing snapshot baseline \(url.path). Record with TEST_RUNNER_BSTEXT_RECORD_SNAPSHOTS=1.", file: file, line: line)
            return
        }

        do {
            let baseline = try readPNG(from: url)
            guard let diff = compare(image, with: baseline) else {
                XCTFail("Snapshot \(name) size mismatch: actual \(image.width)x\(image.height) vs baseline \(baseline.width)x\(baseline.height)", file: file, line: line)
                return
            }
            XCTAssertLessThanOrEqual(
                diff.diffRatio,
                Self.maxDiffPixelRatio,
                "Snapshot \(name) exceeded diff threshold: \(diff.diffPixelCount)/\(diff.totalPixels) (\(diff.diffRatio)), maxChannelDelta=\(diff.maxChannelDelta)",
                file: file,
                line: line
            )
        } catch {
            XCTFail("Snapshot \(name) comparison failed: \(error)", file: file, line: line)
        }
    }

    private func makeBadgeImage(text: String, color: UIColor, size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            color.setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: 4).fill()
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 10),
                .foregroundColor: UIColor.white
            ]
            let nsText = text as NSString
            let textSize = nsText.size(withAttributes: attrs)
            nsText.draw(
                at: CGPoint(x: (size.width - textSize.width) * 0.5, y: (size.height - textSize.height) * 0.5),
                withAttributes: attrs
            )
        }
    }

    // MARK: - Negative Self-Test

    func testSnapshotEngineDetectsDeliberatePixelPerturbation() {
        let size = CGSize(width: 40, height: 24)
        let baseline = renderRGBA(size: size, scale: 1) { ctx, _ in
            ctx.setFillColor(UIColor.black.cgColor)
            ctx.fill(CGRect(x: 10, y: 6, width: 12, height: 12))
        }
        let shifted = renderRGBA(size: size, scale: 1) { ctx, _ in
            ctx.setFillColor(UIColor.black.cgColor)
            ctx.fill(CGRect(x: 12, y: 6, width: 12, height: 12)) // Deliberate 2px shift
        }
        let diff = compare(shifted, with: baseline)
        XCTAssertNotNil(diff)
        XCTAssertGreaterThan(diff?.diffRatio ?? 0, Self.maxDiffPixelRatio)
    }

    // MARK: - 8 Representative Golden Snapshots

    func testSnapshot01_MixedCJKLatinEmoji() {
        let text = NSMutableAttributedString(string: "BSText 3.0 排版引擎 🚀👨‍👩‍👧‍👦👍🏽\nMixed English & 中文 baseline check.")
        text.bs_font = UIFont.systemFont(ofSize: 15)
        text.bs_color = UIColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 1)
        let container = TextContainer.container(with: CGSize(width: 260, height: 100))
        container.insets = UIEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        assertMatchesSnapshot(
            renderLayout(text: text, container: container, canvasSize: CGSize(width: 260, height: 90)),
            named: "01_mixed_cjk_latin_emoji"
        )
    }

    func testSnapshot02_VerticalCJKEmoji() {
        let text = NSMutableAttributedString(string: "纵排中文测试🌸\n第二列文本🎯")
        text.bs_font = UIFont.systemFont(ofSize: 16)
        text.bs_color = UIColor.black
        let container = TextContainer.container(with: CGSize(width: 140, height: 180))
        container.isVerticalForm = true
        container.insets = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        assertMatchesSnapshot(
            renderLayout(text: text, container: container, canvasSize: CGSize(width: 140, height: 180)),
            named: "02_vertical_cjk_emoji"
        )
    }

    func testSnapshot03_BiDiArabicMixed() {
        let text = NSMutableAttributedString(string: "Hello مرحبا بالعالم 2026! اختبار اتجاه النص.")
        text.bs_font = UIFont.systemFont(ofSize: 15)
        text.bs_color = UIColor.black
        text.bs_alignment = .natural
        let container = TextContainer.container(with: CGSize(width: 260, height: 80))
        container.insets = UIEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        assertMatchesSnapshot(
            renderLayout(text: text, container: container, canvasSize: CGSize(width: 260, height: 80)),
            named: "03_bidi_arabic_mixed"
        )
    }

    func testSnapshot04_SolidDashedRoundedBackgroundBorders() {
        let text = NSMutableAttributedString(string: "Solid  Dashed  Rounded Tag")
        text.bs_font = UIFont.systemFont(ofSize: 15)
        text.bs_color = UIColor.black

        let solid = TextBorder.border(with: .single, lineWidth: 1, strokeColor: .systemBlue)
        solid.insets = UIEdgeInsets(top: -2, left: -3, bottom: -2, right: -3)
        solid.cornerRadius = 3
        text.bs_set(textBackgroundBorder: solid, range: (text.string as NSString).range(of: "Solid"))

        let dashedStyle = TextLineStyle(rawValue: TextLineStyle.single.rawValue | TextLineStyle.patternDash.rawValue) ?? .single
        let dashed = TextBorder.border(with: dashedStyle, lineWidth: 1, strokeColor: .systemOrange)
        dashed.insets = UIEdgeInsets(top: -2, left: -3, bottom: -2, right: -3)
        dashed.cornerRadius = 3
        text.bs_set(textBackgroundBorder: dashed, range: (text.string as NSString).range(of: "Dashed"))

        let rounded = TextBorder.border(with: UIColor.systemGreen.withAlphaComponent(0.2), cornerRadius: 6)
        rounded.insets = UIEdgeInsets(top: -2, left: -4, bottom: -2, right: -4)
        text.bs_set(textBackgroundBorder: rounded, range: (text.string as NSString).range(of: "Rounded Tag"))

        let container = TextContainer.container(with: CGSize(width: 260, height: 60))
        container.insets = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        assertMatchesSnapshot(
            renderLayout(text: text, container: container, canvasSize: CGSize(width: 260, height: 60)),
            named: "04_borders_solid_dashed_rounded"
        )
    }

    func testSnapshot05_UnderlineStrikethroughAndFloatStroke() {
        let text = NSMutableAttributedString(string: "Underline  Strike  FloatStroke")
        text.bs_font = UIFont.boldSystemFont(ofSize: 16)
        text.bs_color = UIColor.black

        let underline = TextDecoration.decoration(with: .single, width: 1.5, color: .systemBlue)
        text.bs_set(textUnderline: underline, range: (text.string as NSString).range(of: "Underline"))

        let dottedStyle = TextLineStyle(rawValue: TextLineStyle.single.rawValue | TextLineStyle.patternDot.rawValue) ?? .single
        let strike = TextDecoration.decoration(with: dottedStyle, width: 1.5, color: .systemRed)
        text.bs_set(textStrikethrough: strike, range: (text.string as NSString).range(of: "Strike"))

        let strokeRange = (text.string as NSString).range(of: "FloatStroke")
        text.addAttribute(NSAttributedString.Key(kCTStrokeWidthAttributeName as String), value: NSNumber(value: -2.5), range: strokeRange)
        text.addAttribute(NSAttributedString.Key(kCTStrokeColorAttributeName as String), value: UIColor.systemPurple.cgColor, range: strokeRange)
        text.addAttribute(.foregroundColor, value: UIColor.systemYellow, range: strokeRange)

        let container = TextContainer.container(with: CGSize(width: 280, height: 60))
        container.insets = UIEdgeInsets(top: 12, left: 10, bottom: 12, right: 10)
        assertMatchesSnapshot(
            renderLayout(text: text, container: container, canvasSize: CGSize(width: 280, height: 60)),
            named: "05_underline_strike_float_stroke"
        )
    }

    func testSnapshot06_DynamicShadowLightAndDark() {
        let dynamicShadowColor = UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor.cyan : UIColor.black.withAlphaComponent(0.55)
        }
        let dynamicTextColor = UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor.white : UIColor.black
        }
        let text = NSMutableAttributedString(string: "Dynamic Shadow 光影")
        text.bs_font = UIFont.boldSystemFont(ofSize: 18)
        text.bs_color = dynamicTextColor
        let shadow = TextShadow.shadowWithColor(dynamicShadowColor, offset: CGSize(width: 1.5, height: 2), radius: 3)
        text.bs_textShadow = shadow

        let container = TextContainer.container(with: CGSize(width: 240, height: 56))
        container.insets = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)

        assertMatchesSnapshot(
            renderLayout(text: text, container: container, canvasSize: CGSize(width: 240, height: 56), backgroundColor: .white, userInterfaceStyle: .light),
            named: "06_dynamic_shadow_light"
        )
        assertMatchesSnapshot(
            renderLayout(text: text, container: container, canvasSize: CGSize(width: 240, height: 56), backgroundColor: UIColor(white: 0.1, alpha: 1), userInterfaceStyle: .dark),
            named: "06_dynamic_shadow_dark"
        )
    }

    func testSnapshot07_TruncationModesAndTallBadgeToken() {
        let baseStr = "This is a long sentence for truncation verification across start middle end."
        let badge = makeBadgeImage(text: "MORE", color: .systemBlue, size: CGSize(width: 40, height: 18))
        let font = UIFont.systemFont(ofSize: 14)

        let canvas = renderRGBA(size: CGSize(width: 240, height: 110), scale: 2) { ctx, size in
            let modes: [TextTruncationType] = [.start, .middle, .end]
            for (idx, mode) in modes.enumerated() {
                let text = NSMutableAttributedString(string: baseStr, attributes: [.font: font, .foregroundColor: UIColor.black])
                let container = TextContainer.container(with: CGSize(width: 220, height: 28))
                container.maximumNumberOfRows = 1
                container.truncationType = mode
                if mode == .end {
                    let token = NSMutableAttributedString.bs_attachmentString(
                        with: badge,
                        contentMode: .center,
                        attachmentSize: badge.size,
                        alignTo: font,
                        alignment: .center
                    )
                    container.truncationToken = token
                }
                let layout = TextLayout(container: container, text: text)
                layout?.draw(in: ctx, size: CGSize(width: 220, height: 28), point: CGPoint(x: 10, y: CGFloat(10 + idx * 32)), view: nil, layer: nil, debug: nil, cancel: nil)
            }
        }
        assertMatchesSnapshot(canvas, named: "07_truncation_modes_and_tall_badge")
    }

    func testSnapshot08_InlineImageAndBadgeAlignment() {
        let font = UIFont.systemFont(ofSize: 15)
        let badge = makeBadgeImage(text: "VIP", color: .systemPink, size: CGSize(width: 30, height: 16))
        let icon = makeBadgeImage(text: "★", color: .systemOrange, size: CGSize(width: 18, height: 18))

        let text = NSMutableAttributedString()
        if let badgeAttachment = NSAttributedString.bs_attachmentString(with: badge, contentMode: .center, attachmentSize: badge.size, alignTo: font, alignment: .center) {
            text.append(badgeAttachment)
        }
        text.append(NSAttributedString(string: " Alice ", attributes: [.font: font, .foregroundColor: UIColor.black]))
        if let iconAttachment = NSAttributedString.bs_attachmentString(with: icon, contentMode: .center, attachmentSize: icon.size, alignTo: font, alignment: .center) {
            text.append(iconAttachment)
        }
        text.append(NSAttributedString(string: " Joined the channel", attributes: [.font: font, .foregroundColor: UIColor.darkGray]))

        let container = TextContainer.container(with: CGSize(width: 260, height: 50))
        container.insets = UIEdgeInsets(top: 12, left: 10, bottom: 12, right: 10)
        assertMatchesSnapshot(
            renderLayout(text: text, container: container, canvasSize: CGSize(width: 260, height: 50)),
            named: "08_inline_image_and_badge_alignment"
        )
    }
}
