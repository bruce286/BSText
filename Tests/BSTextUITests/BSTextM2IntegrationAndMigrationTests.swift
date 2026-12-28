import CoreText
import SwiftUI
import UIKit
import XCTest
@testable import BSTextCore
@testable import BSTextRender
@testable import BSTextEditor
@testable import BSTextCompat
#if canImport(BSTextSwiftUI)
import BSTextSwiftUI
#endif

// MARK: - Test Doubles

@MainActor
private final class TrackingAttachmentViewProvider: BSAttachmentViewProvider {
    private(set) var makeCount = 0
    private(set) var updateCount = 0
    private(set) var recycledIDs: [BSAttachmentID] = []
    weak var lastCreatedView: UIView?

    func makeView(for spec: BSAttachmentSpec) -> UIView {
        makeCount += 1
        let view = UIView(frame: CGRect(x: 0, y: 0, width: spec.size.width, height: spec.size.height))
        lastCreatedView = view
        return view
    }

    func updateView(_ view: UIView, for spec: BSAttachmentSpec) {
        updateCount += 1
        view.bounds.size = spec.size.cgSize
    }

    func recycleView(_ view: UIView, for id: BSAttachmentID) {
        recycledIDs.append(id)
    }
}

@MainActor
private final class WeakHostControllerSpy {
    var receivedAction: BSHighlightAction?
    var receivedContext: BSHighlightContext?

    func handle(action: BSHighlightAction, context: BSHighlightContext) {
        receivedAction = action
        receivedContext = context
    }
}

@objc(BSTestM2ForgedClass)
private final class M2ForgedClass: NSObject, NSSecureCoding {
    static var supportsSecureCoding: Bool { true }
    let value: String

    init(value: String) {
        self.value = value
        super.init()
    }

    func encode(with coder: NSCoder) {
        coder.encode(value as NSString, forKey: "value")
    }

    required init?(coder: NSCoder) {
        guard let decoded = coder.decodeObject(of: NSString.self, forKey: "value") else {
            return nil
        }
        self.value = decoded as String
        super.init()
    }
}

// MARK: - M2 Integration & Migration Tests

final class BSTextM2IntegrationAndMigrationTests: XCTestCase {

    // MARK: - 1. AttributeScopes.BSTextAttributes <-> BSTextDocument <-> NSAttributedString

    func testUIKitAttributeScopeRoundTripsWithDocumentAndNSAttributedString() throws {
        var attr = AttributedString("BridgeTest")
        let full = attr.startIndex..<attr.endIndex
        attr[full].uiKit.font = .boldSystemFont(ofSize: 17)
        attr[full].uiKit.foregroundColor = .systemBlue
        attr[full][BSBorderAttribute.self] = BSBorderStyle(fillColor: .srgb(r: 0.9, g: 0.95, b: 1.0), cornerRadius: 5)
        attr[full][BSUnderlineAttribute.self] = BSDecorationStyle(lineStyle: BSLineStyle(thickness: .single, pattern: .dash), width: 1.5, color: .srgb(r: 0.2, g: 0.4, b: 0.9))
        attr[full][BSHighlightAttribute.self] = BSHighlightSpec(
            action: .url(URL(string: "https://example.com")!),
            accessibilityLabel: "Example"
        )

        let doc = BSTextDocument(attributedString: attr, attachments: [:])
        let backToAttr = doc.toAttributedString()
        let rtFull = backToAttr.startIndex..<backToAttr.endIndex
        XCTAssertNotNil(backToAttr[rtFull].uiKit.font)
        XCTAssertNotNil(backToAttr[rtFull].uiKit.foregroundColor)
        XCTAssertEqual(backToAttr[rtFull][BSBorderAttribute.self]?.cornerRadius, 5)
        XCTAssertEqual(backToAttr[rtFull][BSUnderlineAttribute.self]?.lineStyle.pattern, .dash)
        XCTAssertEqual(backToAttr[rtFull][BSHighlightAttribute.self]?.accessibilityLabel, "Example")

        let nsAttr = doc.toNSAttributedString(traitCollection: UITraitCollection(userInterfaceStyle: .light))
        XCTAssertEqual(nsAttr.string, "BridgeTest")
        XCTAssertNotNil(nsAttr.attribute(.bsBorder, at: 0, effectiveRange: nil))
        XCTAssertNotNil(nsAttr.attribute(.bsHighlightSpec, at: 0, effectiveRange: nil))
        XCTAssertNotNil(nsAttr.attribute(.bsHighlight, at: 0, effectiveRange: nil))
    }

    // MARK: - 2. Zero-Leak Destruction for Custom View Provider & onAction

    @MainActor
    func testBSLabelDocumentLifecycleZeroLeakAndActionDispatch() {
        weak var weakController: WeakHostControllerSpy?
        weak var weakAttachmentView: UIView?
        var capturedAction: BSHighlightAction?
        var capturedSubstring: String?

        autoreleasepool {
            let controller = WeakHostControllerSpy()
            weakController = controller
            let provider = TrackingAttachmentViewProvider()
            let attachmentID: BSAttachmentID = "custom-card-1"
            let doc = BSTextDocument(
                schemaVersion: 1,
                plainText: "Tap \u{FFFC} now",
                runs: [
                    BSTextDocumentRun(
                        range: BSTextUTF16Range(location: 0, length: 3),
                        attributes: BSTextAttributes(
                            font: BSFontSpec(size: 16),
                            foregroundColor: .black,
                            highlight: BSHighlightSpec(
                                action: .route(tag: "user", params: ["id": .string("u42")]),
                                accessibilityLabel: "Tap Action"
                            )
                        )
                    ),
                    BSTextDocumentRun(
                        range: BSTextUTF16Range(location: 4, length: 1),
                        attributes: BSTextAttributes(attachmentID: attachmentID)
                    )
                ],
                attachments: [
                    attachmentID: BSAttachmentSpec(
                        id: attachmentID,
                        kind: .customView,
                        size: BSSize(width: 24, height: 24)
                    )
                ]
            )

            let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 220, height: 48))
            label.displaysAsynchronously = false
            label.attachmentViewProvider = provider
            label.onAction = { [weak controller] action, context in
                controller?.handle(action: action, context: context)
            }
            label.document = doc
            label.layer.display()

            weakAttachmentView = provider.lastCreatedView
            XCTAssertEqual(provider.makeCount, 1)

            // Trigger accessibility action on the highlight range
            let actions = label.accessibilityCustomActions ?? []
            if let tapAction = actions.first(where: { $0.name == "Tap Action" }) {
                _ = tapAction.actionHandler?(tapAction)
                capturedAction = controller.receivedAction
                capturedSubstring = controller.receivedContext?.substring
            }

            // Clear document to recycle attachment view
            label.document = nil
            XCTAssertEqual(provider.recycledIDs, [attachmentID])
        }

        let drain = expectation(description: "Drain main queue")
        DispatchQueue.main.async { drain.fulfill() }
        wait(for: [drain], timeout: 1.0)

        XCTAssertEqual(capturedAction, .route(tag: "user", params: ["id": .string("u42")]))
        XCTAssertEqual(capturedSubstring, "Tap")
        XCTAssertNil(weakController, "onAction must not retain host controller after teardown")
        XCTAssertNil(weakAttachmentView, "BSAttachmentViewProvider UIView must be released after teardown")
    }

    // MARK: - 3. Unknown Attachment Kind Safe Fallback

    @MainActor
    func testUnknownAttachmentKindRendersBackedTextSafely() {
        let unknownID: BSAttachmentID = "future-lottie"
        let doc = BSTextDocument(
            schemaVersion: 1,
            plainText: "Hi \u{FFFC}",
            runs: [
                BSTextDocumentRun(
                    range: BSTextUTF16Range(location: 3, length: 1),
                    attributes: BSTextAttributes(attachmentID: unknownID)
                )
            ],
            attachments: [
                unknownID: BSAttachmentSpec(
                    id: unknownID,
                    kind: .unknown("lottie"),
                    size: .zero,
                    backedText: "[anim]"
                )
            ]
        )

        let ns = doc.toNSAttributedString()
        XCTAssertTrue(ns.string.contains("[anim]"))

        let label = BSLabel(frame: CGRect(x: 0, y: 0, width: 160, height: 40))
        label.displaysAsynchronously = false
        label.document = doc
        label.layer.display()
        XCTAssertNotNil(label.textLayout)
    }

    // MARK: - 4. BSTextView.document & SwiftUI BSLabelView(document:)

    @MainActor
    func testBSTextViewAndSwiftUIBSLabelViewSupportDocument() {
        let doc = BSTextDocument(
            schemaVersion: 1,
            plainText: "Document Binding",
            runs: [
                BSTextDocumentRun(
                    range: BSTextUTF16Range(location: 0, length: 8),
                    attributes: BSTextAttributes(
                        font: BSFontSpec(size: 16, traits: [.bold]),
                        foregroundColor: .srgb(r: 0.1, g: 0.3, b: 0.8)
                    )
                )
            ],
            attachments: [:]
        )

        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 220, height: 80))
        tv.document = doc
        XCTAssertEqual(tv.text, "Document Binding")
        XCTAssertEqual(tv.document?.plainText, "Document Binding")

        let labelView = BSLabelView(document: doc)
        let host = UIHostingController(rootView: labelView)
        host.view.frame = CGRect(x: 0, y: 0, width: 220, height: 60)
        host.view.layoutIfNeeded()
        let fitted = host.sizeThatFits(in: CGSize(width: 220, height: 120))
        XCTAssertGreaterThan(fitted.width, 0)
        XCTAssertGreaterThan(fitted.height, 0)
    }

    // MARK: - 5. BSTextLegacyMigrator

    @MainActor
    func testLegacyMigratorImportsReal2xArchiveReportsDropsAndRejectsCorruptedOrForgedData() throws {
        // 1) Binary 2.x TextArchiver archive containing CGColor / CGImage / TextRubyAnnotation / TextBorder / TextHighlight
        let img = UIGraphicsImageRenderer(size: CGSize(width: 6, height: 6)).image { ctx in
            UIColor.systemGreen.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 6, height: 6))
        }
        let source = NSMutableAttributedString(string: "漢字Link")
        let full = NSRange(location: 0, length: source.length)
        source.addAttribute(NSAttributedString.Key(kCTForegroundColorAttributeName as String), value: UIColor.systemBlue.cgColor, range: full)
        source.addAttribute(.font, value: UIFont.systemFont(ofSize: 16), range: full)
        source.bs_set(textBorder: TextBorder.border(with: .yellow, cornerRadius: 3), range: NSRange(location: 0, length: 2))
        let ruby = TextRubyAnnotation()
        ruby.textBefore = "かんじ"
        source.addAttribute(NSAttributedString.Key(kCTRubyAnnotationAttributeName as String), value: ruby.ctRubyAnnotation()!, range: NSRange(location: 0, length: 2))
        let highlight = TextHighlight()
        highlight.userInfo = ["url": "https://legacy.example.com"]
        source.bs_set(textHighlight: highlight, range: NSRange(location: 2, length: 4))
        source.addAttribute(NSAttributedString.Key("BSTestLegacyCGImage"), value: img.cgImage!, range: NSRange(location: 0, length: 1))

        let archived = TextArchiver.archivedData(withRootObject: source)
        let migratedResult = try BSTextLegacyMigrator.migrateArchivedData(archived)
        XCTAssertEqual(migratedResult.document.plainText, "漢字Link")
        XCTAssertGreaterThanOrEqual(migratedResult.report.migratedRunCount, 1)
        XCTAssertTrue(migratedResult.report.droppedItems.contains { $0.kind == .unsupportedAttribute && $0.detailKey == "BSTestLegacyCGImage" })

        // 2) In-memory attributed string with closures and UIView attachment records dropped items
        let liveAttr = NSMutableAttributedString(string: "Live")
        let liveHighlight = TextHighlight()
        liveHighlight.tapAction = { _, _, _, _ in }
        liveHighlight.longPressAction = { _, _, _, _ in }
        liveHighlight.userInfo = ["badObj": NSObject()]
        liveAttr.bs_set(textHighlight: liveHighlight, range: NSRange(location: 0, length: 4))
        let liveViewAttach = NSMutableAttributedString.bs_attachmentString(
            with: UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10)),
            contentMode: .center,
            attachmentSize: CGSize(width: 10, height: 10),
            alignTo: .systemFont(ofSize: 15),
            alignment: .center
        )!
        liveAttr.append(liveViewAttach)
        let liveReport = BSTextLegacyMigrator.migrateAttributedString(liveAttr).report
        XCTAssertTrue(liveReport.droppedItems.contains { $0.kind == .highlightTapClosure })
        XCTAssertTrue(liveReport.droppedItems.contains { $0.kind == .highlightLongPressClosure })
        XCTAssertTrue(liveReport.droppedItems.contains { $0.kind == .attachmentUIView })
        XCTAssertTrue(liveReport.droppedItems.contains { $0.kind == .nonSerializableUserInfoKey })

        // 3) Empty / corrupted archive fails with .corruptedArchive
        if case .failure(.corruptedArchive) = BSTextLegacyMigrator.importArchivedData(Data()) {
            // expected
        } else {
            XCTFail("Expected .corruptedArchive for empty data")
        }
        if case .failure(.corruptedArchive) = BSTextLegacyMigrator.importArchivedData(Data("not-an-archive".utf8)) {
            // expected
        } else {
            XCTFail("Expected .corruptedArchive for invalid bytes")
        }

        // 4) Unallowed forged class fails with .unallowedArchiveClass
        let archiver = NSKeyedArchiver(requiringSecureCoding: true)
        archiver.encode(M2ForgedClass(value: "nope"), forKey: NSKeyedArchiveRootObjectKey)
        archiver.finishEncoding()
        switch BSTextLegacyMigrator.importArchivedData(archiver.encodedData) {
        case .failure(.unallowedArchiveClass):
            break
        default:
            XCTFail("Expected .unallowedArchiveClass for forged class")
        }
    }
}
