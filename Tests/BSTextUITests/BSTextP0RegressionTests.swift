import XCTest
import CoreText
@testable import BSTextCore
@testable import BSTextRender
@testable import BSTextEditor
@testable import BSTextCompat
import BSText
#if canImport(BSTextSwiftUI)
import BSTextSwiftUI
#endif

final class BSTextP0RegressionTests: XCTestCase {

    // MARK: - TextSentinel / Async Layer

    func testTextSentinelHasReferenceSemanticsAndThreadSafety() {
        let sentinel = TextSentinel()
        let snapshot = sentinel.value
        let isCancelled: () -> Bool = { sentinel.value != snapshot }

        XCTAssertFalse(isCancelled())
        sentinel.increase()
        XCTAssertTrue(isCancelled())

        let group = DispatchGroup()
        let queue = DispatchQueue(label: "bstext.sentinel.test", attributes: .concurrent)
        for _ in 0..<100 {
            group.enter()
            queue.async {
                sentinel.increase()
                group.leave()
            }
        }
        group.wait()
        XCTAssertEqual(sentinel.value, 101)
    }

    func testTextAsyncLayerCancelDoesNotDisableAsyncDisplay() {
        let layer = TextAsyncLayer()
        XCTAssertTrue(layer.displaysAsynchronously)
        layer.cancelAsyncDisplay()
        XCTAssertTrue(layer.displaysAsynchronously)
    }

    @MainActor
    func testBSLabelPrepareForReusePreservesAsyncDisplayFlag() {
        let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 120, height: 40))
        label.displaysAsynchronously = true
        label.text = "Reuse me"
        _ = label.sizeThatFits(CGSize(width: 120, height: 40))

        label.prepareForReuse()

        XCTAssertTrue(label.displaysAsynchronously)
        XCTAssertNil(label.layer.contents)
        XCTAssertNil(label.innerLayout)
    }

    @MainActor
    func testBSLabelAsyncDisplayTaskDoesNotStronglyRetainSelf() {
        weak var weakLabel: BSLabel?
        var task: TextAsyncLayerDisplayTask?
        autoreleasepool {
            let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
            label.text = "Memory test"
            weakLabel = label
            task = label.newAsyncDisplayTask()
        }
        XCTAssertNotNil(task)
        XCTAssertNil(weakLabel)
    }

    @MainActor
    func testBSLabelSizeThatFitsDoesNotCrashWhenIgnoreCommonPropertiesWithoutLayout() {
        let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
        label.ignoreCommonProperties = true
        label.textLayout = nil
        XCTAssertEqual(label.sizeThatFits(CGSize(width: 100, height: 40)), .zero)
    }

    @MainActor
    func testBSLabelAccessibilityLabelOverrideReturnsPlainText() {
        let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 200, height: 44))
        label.text = "Hello VoiceOver"
        XCTAssertEqual(label.accessibilityLabel, "Hello VoiceOver")

        label.accessibilityLabel = "Custom label"
        XCTAssertEqual(label.accessibilityLabel, "Custom label")
    }

    // MARK: - TextLayout & TextContainer

    private final class FixedHeightModifier: NSObject, TextLinePositionModifier {
        func modifyLines(_ lines: [TextLine]?, fromText text: NSAttributedString?, in container: TextContainer?) {
            guard let lines = lines else { return }
            for (idx, line) in lines.enumerated() {
                line.position = CGPoint(x: line.position.x, y: CGFloat(idx + 1) * 30)
            }
        }
        func copy(with zone: NSZone? = nil) -> Any {
            return FixedHeightModifier()
        }
    }

    func testTextContainerLinePositionModifierSetterCopiesNewValue() {
        let container = TextContainer.container(with: CGSize(width: 200, height: 200))
        let modifier = FixedHeightModifier()
        container.linePositionModifier = modifier
        XCTAssertNotNil(container.linePositionModifier)

        let text = NSAttributedString(string: "Line 1\nLine 2\nLine 3", attributes: [.font: UIFont.systemFont(ofSize: 14)])
        let layout = TextLayout(container: container, text: text)
        XCTAssertEqual(layout?.lines.count, 3)
        XCTAssertEqual(layout?.lines[0].position.y ?? 0, 30, accuracy: 0.5)
        XCTAssertEqual(layout?.lines[1].position.y ?? 0, 60, accuracy: 0.5)
    }

    func testTextLayoutSnapshotsImmutableText() {
        let mutable = NSMutableAttributedString(string: "Snapshot", attributes: [.font: UIFont.systemFont(ofSize: 14)])
        let layout = TextLayout(containerSize: CGSize(width: 200, height: 100), text: mutable)
        mutable.replaceCharacters(in: NSRange(location: 0, length: mutable.length), with: "Mutated")
        XCTAssertEqual(layout?.text?.string, "Snapshot")
    }

    @MainActor
    func testTextLayoutFirstRectSpansMultiLineRange() {
        let text = NSAttributedString(
            string: "First line text here\nSecond line text here\nThird line text here",
            attributes: [.font: UIFont.systemFont(ofSize: 15)]
        )
        let layout = TextLayout(containerSize: CGSize(width: 240, height: 200), text: text)!
        let start = TextPosition.position(with: 0)
        let end = TextPosition.position(with: text.length)
        let range = TextRange.range(with: start, end: end)
        let rect = layout.firstRect(for: range)
        XCTAssertFalse(rect.isNull)
        XCTAssertGreaterThan(rect.width, 0)
        XCTAssertGreaterThan(rect.height, 0)
    }

    // MARK: - Attributes & Paragraph Style

    func testAttributedStringParagraphStyleSettersPreserveImmutableStyle() {
        let baseStyle = NSMutableParagraphStyle()
        baseStyle.lineSpacing = 8
        let immutable = baseStyle.copy() as! NSParagraphStyle

        let attr = NSMutableAttributedString(string: "Hello\nWorld")
        attr.addAttribute(.paragraphStyle, value: immutable, range: NSRange(location: 0, length: attr.length))

        attr.bs_alignment = .center
        attr.bs_paragraphSpacingBefore = 12
        attr.bs_paragraphSpacing = 6

        XCTAssertEqual(attr.bs_alignment, .center)
        XCTAssertEqual(attr.bs_lineSpacing, 8, accuracy: 0.01)
        XCTAssertEqual(attr.bs_paragraphSpacingBefore, 12, accuracy: 0.01)
        XCTAssertEqual(attr.bs_paragraphSpacing, 6, accuracy: 0.01)
    }

    func testAttributedStringBackgroundBorderKeyMatches() {
        let attr = NSMutableAttributedString(string: "Badge")
        let border = TextBorder.border(with: .systemBlue, cornerRadius: 4)
        attr.bs_textBackgroundBorder = border
        XCTAssertNotNil(attr.bs_textBackgroundBorder(at: 0))
        XCTAssertEqual(attr.bs_textBackgroundBorder(at: 0)?.cornerRadius, 4)
    }

    func testAttributedStringStyleGettersDoNotCrashWhenMissing() {
        let attr = NSAttributedString(string: "Plain")
        XCTAssertEqual(attr.bs_strikethroughStyle, [])
        XCTAssertEqual(attr.bs_underlineStyle, [])
        XCTAssertEqual(attr.bs_textGlyphTransform, .identity)
        XCTAssertNil(attr.bs_color)
        XCTAssertNil(attr.bs_strokeColor)
        XCTAssertNil(attr.bs_underlineColor)
    }

    func testAttributedStringInsertAndAppendUseUTF16LengthForEmoji() {
        let attr = NSMutableAttributedString(string: "A")
        attr.bs_append(string: "👨‍👩‍👧‍👧B")
        XCTAssertEqual(attr.length, ("A" + "👨‍👩‍👧‍👧B").utf16.count)
        attr.bs_insert(string: "🚀", at: 1)
        XCTAssertEqual(attr.length, ("A🚀👨‍👩‍👧‍👧B").utf16.count)
    }

    func testTextHighlightGettersReturnStoredValuesAndArchiveUserInfo() {
        let highlight = TextHighlight()
        let shadow = TextShadow.shadowWithColor(.black, offset: CGSize(width: 1, height: 1), radius: 2)
        let inner = TextShadow.shadowWithColor(.white, offset: .zero, radius: 1)
        let deco = TextDecoration.decoration(with: .single, width: 1, color: .red)
        deco.shadow = shadow
        let border = TextBorder.border(with: .yellow, cornerRadius: 3)
        let att = TextAttachment.attachmentWithContent(content: "stub")
        att.contentMode = .scaleAspectFit

        highlight.shadow = shadow
        highlight.innerShadow = inner
        highlight.underline = deco
        highlight.strikethrough = deco
        highlight.backgroundBorder = border
        highlight.border = border
        highlight.attachment = att
        highlight.userInfo = ["id": "42"]

        XCTAssertNotNil(highlight.shadow)
        XCTAssertNotNil(highlight.innerShadow)
        XCTAssertNotNil(highlight.underline)
        XCTAssertNotNil(highlight.strikethrough)
        XCTAssertNotNil(highlight.backgroundBorder)
        XCTAssertNotNil(highlight.border)
        XCTAssertNotNil(highlight.attachment)

        let copied = highlight.copy() as! TextHighlight
        XCTAssertEqual(copied.userInfo?["id"] as? String, "42")
        XCTAssertEqual(copied.attachment?.contentMode, .scaleAspectFit)
        XCTAssertNotNil(copied.underline?.shadow)
    }

    // MARK: - Parser, Utilities, Selection, Magnifier, Transaction, DebugOption

    func testEmoticonParserEscapesSpecialCharactersWithoutCrashing() {
        let parser = TextSimpleEmoticonParser()
        let img = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in }
        parser.emoticonMapper = [":)": img, "[*+]": img, "a(b)c": img]
        let text = NSMutableAttributedString(string: "hi :) [*] [*+] a(b)c")
        XCTAssertTrue(parser.parseText(text, selectedRange: nil))
    }

    func testMarkdownParserHandlesEmojiWithoutUTF16Crash() {
        let parser = TextSimpleMarkdownParser()
        let text = NSMutableAttributedString(string: "# Hello 🚀\n**bold** and `code 🎉`")
        XCTAssertTrue(parser.parseText(text, selectedRange: nil))
    }

    func testTextUtilitiesLinebreakTailLengthHandlesCRLF() {
        XCTAssertEqual(TextUtilities.textLinebreakTailLength("abc\r\n"), 2)
        XCTAssertEqual(TextUtilities.textLinebreakTailLength("abc\n"), 1)
        XCTAssertEqual(TextUtilities.textLinebreakTailLength("abc\r"), 1)
        XCTAssertEqual(TextUtilities.textLinebreakTailLength("abc"), 0)
    }

    func testTextScreenScaleIsSafeFromBackgroundThread() {
        let exp = expectation(description: "background scale")
        DispatchQueue.global(qos: .userInitiated).async {
            let scale = TextUtilities.textScreenScale
            XCTAssertGreaterThan(scale, 0)
            exp.fulfill()
        }
        wait(for: [exp], timeout: 2.0)
    }

    @MainActor
    @available(*, deprecated)
    func testMagnifierAndSelectionDotOverridesWork() {
        let caret = TextMagnifier.magnifier(with: .caret)!
        let ranged = TextMagnifier.magnifier(with: .ranged)!
        XCTAssertEqual(caret.type, .caret)
        XCTAssertGreaterThan(caret.fitSize.width, 0)
        XCTAssertGreaterThan(caret.snapshotSize.width, 0)
        XCTAssertEqual(ranged.type, .ranged)
        XCTAssertGreaterThan(ranged.fitSize.width, 0)
        XCTAssertGreaterThan(ranged.snapshotSize.width, 0)

        let dot = SelectionGrabberDot(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        dot.backgroundColor = .systemRed
        XCTAssertEqual(dot.mirror.backgroundColor, .systemRed)
    }

    @MainActor
    func testTextDebugOptionDoesNotDeadlockOnReentrantSet() {
        final class ReentrantTarget: NSObject, TextDebugTarget {
            var debugOption: TextDebugOption? {
                didSet {
                    TextDebugOption.remove(self)
                }
            }
        }
        let target = ReentrantTarget()
        TextDebugOption.add(target)
        let opt = TextDebugOption()
        opt.baselineColor = .red
        TextDebugOption.setSharedDebugOption(opt)
        TextDebugOption.setSharedDebugOption(TextDebugOption())
    }

    func testTextTransactionUsesStableIdentityHash() {
        let obj = NSObject()
        let t1 = TextTransaction(target: obj, selector: #selector(NSObject.description))
        let t2 = TextTransaction(target: obj, selector: #selector(NSObject.description))
        XCTAssertEqual(t1, t2)
        XCTAssertEqual(t1.hash, t2.hash)
    }

    @MainActor
    func testTextViewTokenizerReferencesSelf() {
        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        XCTAssertNotNil(tv.tokenizer)
        tv.text = "Hello tokenizer"
        XCTAssertEqual(tv.text, "Hello tokenizer")
    }

    func testTextRunDelegateDeinitializesProperly() {
        weak var weakDelegate: TextRunDelegate?
        autoreleasepool {
            var ctDelegate: CTRunDelegate?
            autoreleasepool {
                let delegate = TextRunDelegate()
                delegate.ascent = 10
                delegate.descent = 2
                delegate.width = 12
                weakDelegate = delegate
                ctDelegate = delegate.ctRunDelegate
            }
            XCTAssertNotNil(ctDelegate)
            ctDelegate = nil
        }
        XCTAssertNil(weakDelegate)
    }

    // MARK: - Migrated from Framework/BSTextTests/BSTextTests.swift

    @MainActor
    func testLabelSizeThatFitsExpandsWhenTextOverflowsWithoutTruncationToken() {
        let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 120, height: 44))
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        label.font = UIFont.systemFont(ofSize: 17)
        label.text = "BSText should measure all wrapped lines even when the current bounds are too short."

        let fittedSize = label.sizeThatFits(CGSize(width: 120, height: 44))

        XCTAssertGreaterThan(fittedSize.height, label.bounds.height)
    }

    @MainActor
    func testLabelHighlightTapIsSuppressedWhenTouchIsCancelled() {
        XCTAssertFalse(BSLabel._shouldInvokeHighlightTap(wasTouchCancelled: true, touchMoved: false, touchStillInsideHighlight: true))
        XCTAssertTrue(BSLabel._shouldInvokeHighlightTap(wasTouchCancelled: false, touchMoved: false, touchStillInsideHighlight: true))
        XCTAssertTrue(BSLabel._shouldInvokeHighlightTap(wasTouchCancelled: false, touchMoved: true, touchStillInsideHighlight: true))
        XCTAssertFalse(BSLabel._shouldInvokeHighlightTap(wasTouchCancelled: false, touchMoved: true, touchStillInsideHighlight: false))
    }

    func testMarkdownParserDoesNotCrashWhenEscapingText() {
        let parser = TextSimpleMarkdownParser()
        let text = NSMutableAttributedString(string: "# Markdown Editor\nThis is **bold** text based on `BSTextView`.")

        XCTAssertTrue(parser.parseText(text, selectedRange: nil))
    }
}
