import XCTest
@testable import BSTextCore
@testable import BSTextRender
@testable import BSTextEditor
@testable import BSTextCompat
import BSText

final class BSTextDSLAndParsersTests: XCTestCase {

    // MARK: - .bs Namespace & String Helpers

    func testStringBSHelpersAreUTF16Safe() {
        let str = "Hi 🚀!"
        XCTAssertEqual(str.bs.utf16Length, str.utf16.count)
        XCTAssertEqual(str.bs.fullNSRange, NSRange(location: 0, length: str.utf16.count))
        XCTAssertEqual("  hello \n".bs.trimmed(), "hello")

        let ranges = "a b a b a".bs.ranges(of: "a")
        XCTAssertEqual(ranges.count, 3)
        XCTAssertEqual(ranges.map(\.location), [0, 4, 8])

        let rocketRange = str.bs.ranges(of: "🚀").first!
        XCTAssertEqual(str.bs.substring(nsRange: rocketRange), "🚀")
        XCTAssertNil(str.bs.substring(nsRange: NSRange(location: 99, length: 5)))
    }

    func testNSAttributedStringAndMutableBSFluentAPIs() {
        let mutable = NSMutableAttributedString(string: "Hello @alice and @bob")
        mutable.bs
            .font(.systemFont(ofSize: 15))
            .color(.darkGray)
            .color(.systemBlue, matching: "@", all: true)
            .highlight(BSTextHighlightStyle(color: .systemRed), matching: "@alice")
            .lineSpacing(5)

        XCTAssertEqual(mutable.bs_font, .systemFont(ofSize: 15))
        XCTAssertEqual(mutable.bs_color(at: 0), .darkGray)
        XCTAssertEqual(mutable.bs_color(at: 6), .systemBlue)
        XCTAssertEqual(mutable.bs_color(at: 17), .systemBlue)
        XCTAssertNotNil(mutable.attribute(.bsHighlight, at: 6, effectiveRange: nil))
        XCTAssertNil(mutable.attribute(.bsHighlight, at: 17, effectiveRange: nil))
        XCTAssertEqual(mutable.bs_lineSpacing, 5, accuracy: 0.01)

        let immutable = NSAttributedString(string: "ReadOnly")
        let styled = immutable.bs.color(.purple).build()
        XCTAssertNil(immutable.bs_color)
        XCTAssertEqual(styled.bs_color, .purple)
    }

    // MARK: - Single-Buffer @BSTextBuilder DSL

    func testBSAttributedTextBuilderSupportsConditionalsLoopsAndDefaults() {
        let showTag = true
        let items = ["one", "two"]

        let result = BSAttributedText {
            if showTag {
                "TAG".bs.color(.white).backgroundBorder(.fill(.systemBlue, cornerRadius: 4))
                " "
            }
            "Title".bs.font(.boldSystemFont(ofSize: 18)).color(.label)
            for item in items {
                " "
                item
            }
        }
        .font(.systemFont(ofSize: 14))
        .color(.secondaryLabel)
        .lineSpacing(4)
        .build()

        XCTAssertEqual(result.string, "TAG Title one two")
        // Default font must NOT clobber explicit child font
        XCTAssertEqual(result.bs_font(at: 4), .boldSystemFont(ofSize: 18))
        // Default color applies where child did not specify one
        XCTAssertEqual(result.bs_font(at: 10), .systemFont(ofSize: 14))
        XCTAssertEqual(result.bs_color(at: 10), .secondaryLabel)
        XCTAssertEqual(result.bs_lineSpacing, 4, accuracy: 0.01)
        XCTAssertNotNil(result.bs_textBackgroundBorder(at: 0))
    }

    func testStyleOptionSetAndValueTypeConversions() {
        let opts: BSTextLineStyleOptions = [.single, .patternDash]
        XCTAssertTrue(opts.contains(.single))
        XCTAssertTrue(opts.contains(.patternDash))

        let shadow = BSTextShadowStyle(
            color: .black,
            offset: CGSize(width: 1, height: 2),
            radius: 3,
            blendMode: .multiply,
            subShadow: [BSTextShadowStyle(color: .gray, offset: .zero, radius: 1)]
        ).toTextShadow()
        XCTAssertEqual(shadow.blendMode, .multiply)
        XCTAssertNotNil(shadow.subShadow)

        let deco = BSTextDecorationStyle(style: .thick, width: 2, color: .red, shadow: BSTextShadowStyle(color: .black)).toTextDecoration()
        XCTAssertEqual(deco.style, .thick)
        XCTAssertEqual(deco.width, 2)
        XCTAssertNotNil(deco.shadow)

        let border = BSTextBorderStyle.stroke(.systemGreen, width: 1.5, cornerRadius: 6).toTextBorder()
        XCTAssertEqual(border.strokeWidth, 1.5)
        XCTAssertEqual(border.cornerRadius, 6)
    }

    func testHighlightContextSubstringIsUTF16Safe() {
        let text = NSAttributedString(string: "Hi 🚀 @dev")
        let targetRange = (text.string as NSString).range(of: "@dev")
        let ctx = BSTextHighlightContext(containerView: nil, text: text, range: targetRange, rect: .zero)
        XCTAssertEqual(ctx.substring, "@dev")

        let invalid = BSTextHighlightContext(containerView: nil, text: text, range: NSRange(location: 100, length: 4), rect: .zero)
        XCTAssertEqual(invalid.substring, "")
    }

    // MARK: - Unified Attachments

    private final class MockImageLoader: BSTextImageLoader, @unchecked Sendable {
        var pending: [(URL, (Result<BSTextLoadedImage, Error>) -> Void)] = []

        func decodeImage(data: Data, scale: CGFloat) -> BSTextLoadedImage? { nil }

        func loadImage(
            from url: URL,
            scale: CGFloat,
            completion: @escaping (Result<BSTextLoadedImage, Error>) -> Void
        ) -> BSTextImageLoadCancellable? {
            pending.append((url, completion))
            return nil
        }
    }

    @MainActor
    func testUnifiedAttachmentFactories() {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12)).image { ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 12, height: 12))
        }
        let imageAtt = BSTextAttachment.image(img, size: CGSize(width: 12, height: 12)).asAttributedString()
        XCTAssertEqual(imageAtt.length, 1)
        XCTAssertNotNil(imageAtt.attribute(.bsAttachment, at: 0, effectiveRange: nil))

        let symbolAtt = BSTextAttachment.symbol("star.fill", font: .systemFont(ofSize: 16), color: .systemYellow).asAttributedString()
        XCTAssertEqual(symbolAtt.length, 1)
        XCTAssertNotNil(symbolAtt.attribute(.bsAttachment, at: 0, effectiveRange: nil))

        let badgeAtt = BSTextAttachment.badge("PRO", fill: .systemOrange, cornerRadius: 4, deleteConfirm: true).asAttributedString()
        XCTAssertEqual(badgeAtt.length, 1)
        XCTAssertEqual((badgeAtt.attribute(.bsBackedString, at: 0, effectiveRange: nil) as? TextBackedString)?.string, "PRO")
        XCTAssertEqual((badgeAtt.attribute(.bsBinding, at: 0, effectiveRange: nil) as? TextBinding)?.deleteConfirm, true)

        let customView = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
        let viewAtt = BSTextAttachment.view(customView).asAttributedString()
        XCTAssertEqual(viewAtt.length, 1)
        XCTAssertTrue(((viewAtt.attribute(.bsAttachment, at: 0, effectiveRange: nil) as? TextAttachment)?.content as? UIView) === customView)
    }

    @MainActor
    func testAsyncImageAttachmentDropsStaleResponseOnReload() {
        let mock = MockImageLoader()
        let img1 = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { ctx in
            UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        let img2 = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { ctx in
            UIColor.blue.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }

        let att = BSTextAttachment.asyncImage(
            url: URL(string: "https://example.com/1.png")!,
            size: CGSize(width: 24, height: 24),
            loader: mock
        ).asAttributedString()
        let host = (att.attribute(.bsAttachment, at: 0, effectiveRange: nil) as? TextAttachment)?.content as! BSTextAsyncImageView
        XCTAssertEqual(host.frame.size, CGSize(width: 24, height: 24))

        // Reload with a second URL before the first finishes
        host.load(url: URL(string: "https://example.com/2.png")!, loader: mock)
        XCTAssertEqual(mock.pending.count, 2)

        // Complete second first, then stale first
        mock.pending[1].1(.success(BSTextLoadedImage(image: img2)))
        mock.pending[0].1(.success(BSTextLoadedImage(image: img1)))
        XCTAssertEqual(host.image?.size, CGSize(width: 8, height: 8))
    }

    // MARK: - Expandable Truncation & Editor Helpers

    @MainActor
    func testBSLabelExpandableToggle() {
        let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 120, height: 80))
        let longText = NSAttributedString(string: String(repeating: "Hello world ", count: 20), attributes: [.font: UIFont.systemFont(ofSize: 15)])

        var observed: [Bool] = []
        label.bs.setExpandable(.expandable(lines: 2, more: "展开", less: "收起"), text: longText) { expanded in
            observed.append(expanded)
        }

        XCTAssertFalse(label.bs.isExpanded)
        XCTAssertEqual(label.numberOfLines, 2)
        XCTAssertNotNil(label.truncationToken)

        label.bs.toggleExpanded()
        XCTAssertTrue(label.bs.isExpanded)
        XCTAssertEqual(label.numberOfLines, 0)
        XCTAssertNil(label.truncationToken)
        XCTAssertTrue(label.attributedText?.string.contains("收起") == true)

        label.bs.toggleExpanded()
        XCTAssertFalse(label.bs.isExpanded)
        XCTAssertEqual(observed, [true, false])
    }

    @MainActor
    func testBSTextViewBSFormattingHelpers() {
        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        tv.attributedText = NSAttributedString(string: "BoldUnderlineStrike", attributes: [.font: UIFont.systemFont(ofSize: 15)])
        tv.selectedRange = NSRange(location: 0, length: 4)

        tv.bs.toggleFontTrait(.traitBold)
        XCTAssertTrue(tv.attributedText?.bs_font(at: 0)?.fontDescriptor.symbolicTraits.contains(.traitBold) == true)

        tv.bs.toggleUnderline()
        XCTAssertNotNil(tv.attributedText?.bs_textUnderline(at: 0))

        tv.bs.toggleStrikethrough()
        XCTAssertNotNil(tv.attributedText?.bs_textStrikethrough(at: 0))

        tv.bs.insertAttachment(BSTextAttachment.badge("TAG", fill: .systemBlue))
        XCTAssertEqual(tv.selectedRange.length, 0)
    }

    // MARK: - Entity Parser & Composite Pipeline

    func testEntityParserPriorityPreventsOverlap() {
        let parser = BSTextEntityParser(options: .all)
        let sample = "Mail user@example.com visit https://example.com/#section ping @alice #swift_lang"
        let matches = parser.detectEntities(in: sample)

        let kindsByValue = Dictionary(uniqueKeysWithValues: matches.map { ($0.value, $0.kind) })
        XCTAssertEqual(kindsByValue["user@example.com"], .email)
        XCTAssertNil(kindsByValue["@example"]) // must not overlap email
        XCTAssertEqual(kindsByValue["https://example.com/#section"], .url)
        XCTAssertNil(kindsByValue["#section"]) // must not overlap URL
        XCTAssertEqual(kindsByValue["@alice"], .mention)
        XCTAssertEqual(kindsByValue["#swift_lang"], .hashtag)

        // Verify strict non-overlap
        for i in 1..<matches.count {
            XCTAssertEqual(NSIntersectionRange(matches[i - 1].range, matches[i].range).length, 0)
        }
    }

    @MainActor
    func testCompositeParserAndBridge() {
        let composite = BSTextCompositeParser([
            BSTextEntityParser(options: .mention),
            BSTextEntityParser(options: .hashtag)
        ])
        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        tv.bs.setParser(composite)
        XCTAssertTrue(tv.textParser is BSTextParserBridge)

        let mutable = NSMutableAttributedString(string: "Hi @alice #news")
        var selected: NSRange? = nil
        XCTAssertTrue(composite.parse(mutable, selectedRange: &selected))
        XCTAssertNotNil(mutable.attribute(.bsHighlight, at: 3, effectiveRange: nil))
        XCTAssertNotNil(mutable.attribute(.bsHighlight, at: 10, effectiveRange: nil))
    }

    // MARK: - Foundation AttributedString 9-Attribute Bridge

    func testAttributedStringBridgeRoundTripsCommonAttributes() {
        guard #available(iOS 15.0, *) else { return }

        let url = URL(string: "https://example.com")!
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 6

        var swiftAttr = AttributedString("Bridge Test")
        swiftAttr.uiKit.font = .boldSystemFont(ofSize: 16)
        swiftAttr.uiKit.foregroundColor = .systemBlue
        swiftAttr.uiKit.backgroundColor = .yellow
        swiftAttr.uiKit.underlineStyle = .single
        swiftAttr.uiKit.strikethroughStyle = .single
        swiftAttr.uiKit.kern = 1.5
        swiftAttr.uiKit.baselineOffset = 2.0
        if let paraAttr = try? AttributedString(NSAttributedString(string: "Bridge Test", attributes: [.paragraphStyle: paragraph]), including: \.uiKit) {
            swiftAttr.mergeAttributes(paraAttr.runs[paraAttr.runs.startIndex].attributes, mergePolicy: .keepCurrent)
        }
        swiftAttr.link = url

        let nsAttr = swiftAttr.bs.toNSAttributedString()
        XCTAssertEqual(nsAttr.string, "Bridge Test")
        XCTAssertEqual(nsAttr.attribute(.font, at: 0, effectiveRange: nil) as? UIFont, .boldSystemFont(ofSize: 16))
        XCTAssertEqual(nsAttr.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor, .systemBlue)
        XCTAssertEqual(nsAttr.attribute(.backgroundColor, at: 0, effectiveRange: nil) as? UIColor, .yellow)
        XCTAssertEqual(nsAttr.attribute(.underlineStyle, at: 0, effectiveRange: nil) as? Int, NSUnderlineStyle.single.rawValue)
        XCTAssertEqual(nsAttr.attribute(.strikethroughStyle, at: 0, effectiveRange: nil) as? Int, NSUnderlineStyle.single.rawValue)
        XCTAssertEqual(nsAttr.attribute(.link, at: 0, effectiveRange: nil) as? URL, url)

        let exported = nsAttr.bs.toStandardAttributedString()
        XCTAssertEqual(String(exported.characters), "Bridge Test")
        XCTAssertEqual(exported.runs.first?.link, url)
        XCTAssertEqual(exported.runs.first?.uiKit.font, .boldSystemFont(ofSize: 16))
    }
}
