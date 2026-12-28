import XCTest
import UIKit
import BSTextCore
import BSTextRender

/// Verifies that `BSTextCore` + `BSTextRender` compile and function cleanly in complete isolation,
/// with zero dependency on `BSTextEditor`, `BSTextCompat`, or the `BSText` umbrella module.
final class BSTextRenderIsolationTests: XCTestCase {

    @MainActor
    func testBSLabelRendersAndMeasuresWithoutEditor() {
        let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 200, height: 40))
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        label.font = UIFont.systemFont(ofSize: 16)
        label.text = "BSTextRender standalone check with 中文 and 🚀."

        let size = label.sizeThatFits(CGSize(width: 140, height: 200))
        XCTAssertGreaterThan(size.width, 0)
        XCTAssertGreaterThan(size.height, 0)
        XCTAssertNotNil(label.textLayout)
    }

    func testTextLayoutAndCacheWorkWithoutEditor() {
        let text = NSAttributedString(
            string: "Cached layout in BSTextRender only",
            attributes: [.font: UIFont.systemFont(ofSize: 15), .foregroundColor: UIColor.label]
        )
        let container = TextContainer.container(with: CGSize(width: 240, height: TextContainer.textContainerMaxSize.height))
        let cache = BSTextLayoutCache.shared
        cache.removeAll()

        let first = cache.layout(container: container, text: text)
        let second = cache.layout(container: container, text: text)
        XCTAssertNotNil(first)
        XCTAssertTrue(first === second)
    }

    func testImagePipelineIsAccessibleWithoutEditor() {
        let pipeline = BSTextImagePipeline.shared
        let image = UIGraphicsImageRenderer(size: CGSize(width: 6, height: 6)).image { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 6, height: 6))
        }
        guard let png = image.pngData() else {
            return XCTFail("Expected PNG encoding to succeed")
        }
        let decoded = pipeline.loader.decodeImage(data: png, scale: 1)
        XCTAssertNotNil(decoded)
        XCTAssertEqual(decoded?.isAnimated, false)
    }

    @MainActor
    func testBSAttributedTextDSLAndBSLabelNamespaceWorkWithoutEditor() {
        let built = BSAttributedText {
            "Hello ".bs.font(.systemFont(ofSize: 14))
            "Render".bs.font(.boldSystemFont(ofSize: 14)).color(.systemBlue)
        }.build()

        XCTAssertEqual(built.string, "Hello Render")

        let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 200, height: 40))
        label.bs.setText {
            "DSL ".bs.font(.systemFont(ofSize: 14))
            "OK".bs.color(.systemGreen)
        }
        XCTAssertEqual(label.text, "DSL OK")
    }

    func testEntityParserDetectsURLAndMentionWithoutEditor() {
        let parser = BSTextEntityParser(options: [.url, .mention])
        let text = NSMutableAttributedString(string: "Ping @alice at https://example.com")
        var range: NSRange?
        let changed = parser.parse(text, selectedRange: &range)
        XCTAssertTrue(changed)
    }

    func testTextArchiverRoundTripsAttributedStringWithoutEditor() {
        let input = NSMutableAttributedString(
            string: "Secure archive",
            attributes: [.font: UIFont.systemFont(ofSize: 14), .foregroundColor: UIColor.red]
        )
        let data = TextArchiver.archivedData(withRootObject: input)
        let decoded = TextUnarchiver.unarchiveObject(with: data) as? NSAttributedString
        XCTAssertEqual(decoded?.string, "Secure archive")
    }
}
