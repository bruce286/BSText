import CoreGraphics
import CoreText
import Foundation
import os
import SwiftUI
import UIKit
import XCTest
@testable import BSTextCore
@testable import BSTextRender
@testable import BSTextEditor
@testable import BSTextSwiftUI
@testable import BSTextCompat

// MARK: - Test Doubles

@MainActor
private final class RecordingIncrementalParser: BSTextIncrementalParser {
    var recordedSliceCounts: [Int] = []
    var recordedSlices: [BSDirtyParagraphSlice] = []
    var recordedVersions: [UInt64] = []

    @discardableResult
    func parseDirtyParagraphs(
        _ slices: [BSDirtyParagraphSlice],
        in text: NSMutableAttributedString,
        selectedRange: inout NSRange,
        documentVersion: UInt64
    ) -> Bool {
        recordedSliceCounts.append(slices.count)
        recordedSlices.append(contentsOf: slices)
        recordedVersions.append(documentVersion)
        return true
    }

    func reset() {
        recordedSliceCounts.removeAll()
        recordedSlices.removeAll()
        recordedVersions.removeAll()
    }
}

private final class RecordingLegacyParser: NSObject, TextParser {
    var parseCallCount = 0
    var lastParsedLength = 0

    func parseText(_ text: NSMutableAttributedString?, selectedRange: NSRangePointer?) -> Bool {
        parseCallCount += 1
        lastParsedLength = text?.length ?? 0
        return true
    }
}

// MARK: - M4 Verification Tests (RFC-04 & 3.0.0 GA)

@MainActor
final class BSTextM4InteractionAccessibilitySwiftUITests: XCTestCase {

    // MARK: - 1. Native UITextInteraction, Edit Menu, Scribble, Display Interaction & Zero Extra UIWindow

    func testNativeInteractionsZeroExtraWindowAndKeyCommands() throws {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let baselineWindowCount = scene?.windows.count ?? 0

        let hostWindow: UIWindow
        if let scene = scene {
            hostWindow = UIWindow(windowScene: scene)
            hostWindow.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        } else {
            hostWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        let vc = UIViewController()
        hostWindow.rootViewController = vc
        hostWindow.makeKeyAndVisible()
        defer {
            hostWindow.isHidden = true
            hostWindow.rootViewController = nil
        }

        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 350, height: 400))
        tv.text = String(repeating: "Native interaction text sample. ", count: 30)
        vc.view.addSubview(tv)
        tv.layoutIfNeeded()

        // Editable mode mounts UITextInteraction(.editable), UIEditMenuInteraction, UIScribbleInteraction
        XCTAssertTrue(tv.interactions.contains { ($0 as? UITextInteraction)?.textInteractionMode == .editable })
        XCTAssertTrue(tv.interactions.contains { $0 is UIEditMenuInteraction })
        XCTAssertTrue(tv.interactions.contains { $0 is UIScribbleInteraction })
        if #available(iOS 17.0, *) {
            XCTAssertTrue(tv.interactions.contains { $0 is UITextSelectionDisplayInteraction })
        }

        // Switching to non-editable switches UITextInteraction to .nonEditable
        tv.isEditable = false
        XCTAssertTrue(tv.interactions.contains { ($0 as? UITextInteraction)?.textInteractionMode == .nonEditable })

        // Verify zero extra non-system UIWindow instances created (only our test hostWindow)
        if let scene = scene {
            XCTAssertEqual(scene.windows.count, baselineWindowCount + 1)
        } else {
            XCTAssertEqual(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).count, 0)
        }

        // Verify external keyboard shortcuts (active in editable mode)
        tv.isEditable = true
        let commands = tv.keyCommands ?? []
        XCTAssertTrue(commands.contains { $0.input == "z" && $0.modifierFlags == .command })
        XCTAssertTrue(commands.contains { $0.input == "z" && $0.modifierFlags == [.command, .shift] })
        XCTAssertTrue(commands.contains { $0.input == "b" && $0.modifierFlags == .command })
        XCTAssertTrue(commands.contains { $0.input == "i" && $0.modifierFlags == .command })
        XCTAssertTrue(commands.contains { $0.input == "u" && $0.modifierFlags == .command })
    }

    // MARK: - 2. IME MarkedText Freeze, Dirty Paragraph Slice Parsing & Version Guard

    func testIMEFreezeDirtyParagraphSliceAndLegacyParserAdapter() {
        let paragraphs = (0..<40).map { "Paragraph \($0): IME incremental parsing test line." }.joined(separator: "\n")
        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 340, height: 400))
        tv.font = .systemFont(ofSize: 15)
        tv.text = paragraphs

        let spyParser = RecordingIncrementalParser()
        tv.incrementalParser = spyParser
        tv.selectedRange = NSRange(location: 100, length: 0)

        // IME marked text freezes parser completely (0 invocations)
        tv.setMarkedText("ceshi", selectedRange: NSRange(location: 5, length: 0))
        XCTAssertNotNil(tv.markedTextRange)
        XCTAssertEqual(spyParser.recordedSliceCounts.count, 0, "Parser must stay frozen while markedTextRange != nil")

        // Unmark commits only 1 dirty paragraph slice
        tv.unmarkText()
        XCTAssertNil(tv.markedTextRange)
        XCTAssertEqual(spyParser.recordedSliceCounts.count, 1)
        XCTAssertEqual(spyParser.recordedSliceCounts.first, 1, "Only the edited paragraph slice should be parsed")

        // Stale document version guard on BSTextContentCoordinator
        let staleVersion = tv.contentCoordinator.documentVersion
        _ = tv.contentCoordinator.recordMutation(
            attributedText: NSAttributedString(string: "Updated document"),
            editedRange: NSRange(location: 0, length: 7)
        )
        XCTAssertFalse(tv.contentCoordinator.isCurrentVersion(staleVersion))
        XCTAssertTrue(tv.contentCoordinator.isCurrentVersion(tv.contentCoordinator.documentVersion))

        // BSLegacyParserAdapter executes only on dirty paragraph slice
        let legacy = RecordingLegacyParser()
        let adapter = BSLegacyParserAdapter(legacy)
        let mutable = NSMutableAttributedString(string: paragraphs)
        let firstParaRange = (paragraphs as NSString).paragraphRange(for: NSRange(location: 0, length: 1))
        let slice = BSDirtyParagraphSlice(
            paragraphIndex: 0,
            paragraphRange: BSTextUTF16Range(firstParaRange),
            text: (paragraphs as NSString).substring(with: firstParaRange)
        )
        var sel = NSRange(location: 0, length: 0)
        XCTAssertTrue(adapter.parseDirtyParagraphs([slice], in: mutable, selectedRange: &sel, documentVersion: 1))
        XCTAssertEqual(legacy.parseCallCount, 1)
        XCTAssertLessThan(legacy.lastParsedLength, mutable.length)
    }

    // MARK: - 3. BSIncrementalUndoCoordinator Coalescing, IME Grouping & UndoManager Bridge

    func testUndoCoordinatorCoalescingIMEGroupingAndUndoManagerBridge() async throws {
        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        tv.font = .systemFont(ofSize: 15)
        tv.undoCoalesceInterval = 0.45
        tv.text = "Base"
        tv.selectedRange = NSRange(location: 4, length: 0)

        // 5 typing characters separated by 0.1s coalesce into 1 undo step
        for ch in [" ", "a", "b", "c", "d"] {
            tv.insertText(ch)
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertEqual(tv.text, "Base abcd")

        // Bridge through UIResponder.undoManager
        XCTAssertNotNil(tv.undoManager)
        tv.undoManager?.undo()
        XCTAssertEqual(tv.text, "Base")

        // Waiting beyond 0.45s starts a new undo group
        tv.insertText("1")
        try await Task.sleep(nanoseconds: 600_000_000)
        tv.insertText("2")
        XCTAssertEqual(tv.text, "Base12")
        tv.undoManager?.undo()
        XCTAssertEqual(tv.text, "Base1")

        // IME marked composition commits as 1 single undo step
        tv.setMarkedText("nihao", selectedRange: NSRange(location: 5, length: 0))
        tv.setMarkedText("你好", selectedRange: NSRange(location: 2, length: 0))
        tv.unmarkText()
        XCTAssertEqual(tv.text, "Base1你好")
        tv.undoManager?.undo()
        XCTAssertEqual(tv.text, "Base1")

        // Verify undo coordinator directly seals on edit kind switch
        let coord = BSIncrementalUndoCoordinator(maximumUndoLevel: 20, coalesceInterval: 0.45, maxCoalescedCharacters: 64)
        let baseline = NSAttributedString(string: "Hello")
        coord.reset(baseline: baseline, selectedRange: NSRange(location: 5, length: 0))
        let afterType = NSAttributedString(string: "Hello!")
        coord.recordEdit(
            kind: .typing,
            beforeText: baseline,
            afterText: afterType,
            beforeSelectedRange: NSRange(location: 5, length: 0),
            afterSelectedRange: NSRange(location: 6, length: 0)
        )
        let afterPaste = NSAttributedString(string: "Hello!PASTE")
        coord.recordEdit(
            kind: .paste,
            beforeText: afterType,
            afterText: afterPaste,
            beforeSelectedRange: NSRange(location: 6, length: 0),
            afterSelectedRange: NSRange(location: 11, length: 0)
        )
        XCTAssertEqual(coord.undoCount, 2)
    }

    // MARK: - 4. KeyboardLayoutGuide Avoidance & Zero-Read Pasteboard Document Round-Trip

    func testKeyboardLayoutGuideAndPasteboardDocumentRoundTrip() throws {
        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
        XCTAssertTrue(tv.keyboardLayoutGuide.followsUndockedKeyboard)

        let baselineInset = UIEdgeInsets(top: 8, left: 8, bottom: 12, right: 8)
        tv.contentInset = baselineInset
        tv.keyboardAvoidanceMode = .manual
        XCTAssertEqual(tv.contentInset, baselineInset)

        // Unique isolated pasteboard with BSTextDocument JSON + plain text
        let pb = UIPasteboard.withUniqueName()
        defer { pb.items = [] }

        let accent = BSColorValue(light: BSColorValue.RGBA(r: 0.1, g: 0.45, b: 0.91, a: 1.0))
        let doc = BSTextDocument(
            plainText: "Pasteboard 3.0 Document",
            runs: [
                BSTextDocumentRun(
                    range: BSTextUTF16Range(location: 0, length: 10),
                    attributes: BSTextAttributes(
                        foregroundColor: accent
                    )
                )
            ]
        )
        pb.bs_Document = doc
        XCTAssertTrue(pb.contains(pasteboardTypes: [UIPasteboard.UTTypeBSTextDocument]))
        XCTAssertNotNil(pb.bs_Document)
        XCTAssertEqual(pb.bs_Document?.plainText, "Pasteboard 3.0 Document")
        XCTAssertEqual(pb.bs_Document?.runs.first?.attributes.foregroundColor, accent)

        // Zero-read probe returns true for both new UTTypeBSTextDocument and plain text
        XCTAssertTrue(tv._canPaste(from: pb))
    }

    // MARK: - 5. BSAccessibilityContainer Automatic Split, Rotors, RTL Order & BSDynamicTypeScaler

    func testAccessibilityAutomaticTreeRotorsRTLAndDynamicTypeScaler() {
        // Pure static label stays single element
        let staticLabel = BSLabel(frame: CGRect(x: 0, y: 0, width: 300, height: 60))
        staticLabel.attributedText = NSAttributedString(
            string: "Plain static sentence",
            attributes: [.font: UIFont.systemFont(ofSize: 16)]
        )
        XCTAssertEqual(staticLabel.accessibilityMode, .automatic)
        XCTAssertTrue(staticLabel.isAccessibilityElement)

        // Label with highlight + icon-only attachment switches to segmented tree + custom rotors
        let rich = NSMutableAttributedString(string: "Open ", attributes: [.font: UIFont.systemFont(ofSize: 16)])
        let linkHighlight = TextHighlight()
        linkHighlight.userInfo = ["accessibilityLabel": "Docs Link"]
        let linkAttr = NSMutableAttributedString(string: "docs", attributes: [
            .font: UIFont.systemFont(ofSize: 16),
            .bsHighlight: linkHighlight
        ])
        rich.append(linkAttr)
        rich.append(NSAttributedString(string: " ", attributes: [.font: UIFont.systemFont(ofSize: 16)]))
        let iconAttachment = BSAttachmentSpec(
            id: BSAttachmentID(rawValue: "info-icon"),
            kind: .symbol,
            size: BSSize(width: 18, height: 18),
            payload: [
                "systemName": .string("info.circle"),
                "accessibilityLabel": .string("More Info")
            ]
        )
        let iconStr = NSMutableAttributedString(string: "\u{FFFC}", attributes: [
            .font: UIFont.systemFont(ofSize: 16),
            .bsAttachmentSpec: iconAttachment
        ])
        rich.append(iconStr)

        let richLabel = BSLabel(frame: CGRect(x: 0, y: 0, width: 320, height: 80))
        richLabel.attributedText = rich
        XCTAssertFalse(richLabel.isAccessibilityElement)

        let elements = (richLabel.accessibilityElements as? [BSTextVirtualAccessibilityElement]) ?? []
        XCTAssertTrue(elements.contains { $0.kind == .link })
        XCTAssertTrue(elements.contains { $0.kind == .attachment })

        let rotors = richLabel.accessibilityCustomRotors ?? []
        XCTAssertTrue(rotors.contains { $0.systemRotorType == .link })
        XCTAssertTrue(rotors.contains { $0.name == "Attachments" })

        // Verify rotor .next and .previous navigation
        if let linkRotor = rotors.first(where: { $0.systemRotorType == .link }) {
            let nextPredicate = UIAccessibilityCustomRotorSearchPredicate()
            nextPredicate.searchDirection = .next
            XCTAssertNotNil(linkRotor.itemSearchBlock(nextPredicate)?.targetElement)

            let prevPredicate = UIAccessibilityCustomRotorSearchPredicate()
            prevPredicate.searchDirection = .previous
            XCTAssertNotNil(linkRotor.itemSearchBlock(prevPredicate)?.targetElement)
        }

        // Single-element override restores 2.x behavior
        richLabel.accessibilityMode = .singleElement
        XCTAssertTrue(richLabel.isAccessibilityElement)

        // RTL same-line ordering places rightmost element first
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 100))
        let h1 = BSLabel(frame: CGRect(x: 0, y: 0, width: 300, height: 100))
        let rtlText = NSMutableAttributedString(string: "AB CD", attributes: [.font: UIFont.systemFont(ofSize: 16)])
        rtlText.addAttribute(.bsHighlight, value: TextHighlight(), range: NSRange(location: 0, length: 2))
        rtlText.addAttribute(.bsHighlight, value: TextHighlight(), range: NSRange(location: 3, length: 2))
        h1.attributedText = rtlText
        let rtlElements = BSAccessibilityContainer.buildElements(
            container: container,
            sourceText: rtlText,
            snapshot: h1.layoutSnapshot,
            layoutDirection: .rightToLeft,
            convertRectFromLayout: { $0 },
            activateHighlight: { _, _ in false }
        )
        if rtlElements.count >= 2 {
            let sameLine = abs(rtlElements[0].layoutRect.midY - rtlElements[1].layoutRect.midY) <= 10
            if sameLine {
                XCTAssertGreaterThanOrEqual(rtlElements[0].layoutRect.minX, rtlElements[1].layoutRect.minX)
            }
        }

        // Dynamic Type single-scale (no double inflation) & maximumPointSize cap
        let ax3Traits = BSDynamicTypeScaler.traitCollection(base: nil, contentSizeCategory: .accessibilityLarge)
        let preferredBody = UIFont.preferredFont(forTextStyle: .body, compatibleWith: ax3Traits)
        let scaledOnce = BSDynamicTypeScaler.scaledFont(preferredBody, traitCollection: ax3Traits)
        XCTAssertEqual(scaledOnce.pointSize, preferredBody.pointSize, accuracy: 0.5, "TextStyle fonts must not be double-scaled")

        let capped = BSDynamicTypeScaler.scaledFont(
            UIFont.systemFont(ofSize: 16),
            traitCollection: ax3Traits,
            maximumPointSize: 22
        )
        XCTAssertLessThanOrEqual(capped.pointSize, 22.01)
    }

    // MARK: - 6. Second-Gen SwiftUI BSText, Baseline Alignment, Inline Attachments & BSTextEditor

    func testSwiftUIBSTextBaselineInlineAttachmentsAndEditor() {
        // Inline SwiftUI @ViewBuilder attachment stores zero UIView/UIHostingController in NSAttributedString
        let built = BSTextSwiftUIBuilder.buildBlock(
            BSTextSwiftUIBuilder.buildExpression("Hello "),
            BSTextSwiftUIBuilder.buildExpression(
                BSTextInlineAttachment(id: BSAttachmentID(rawValue: "btn"), size: CGSize(width: 44, height: 22), baselineOffset: -4, accessibilityLabel: "Action") {
                    Button("Tap") {}
                }
            ),
            BSTextSwiftUIBuilder.buildExpression(" World")
        )
        XCTAssertEqual(built.attachments.count, 1)
        built.attributedText.enumerateAttributes(in: NSRange(location: 0, length: built.attributedText.length), options: []) { attrs, _, _ in
            for value in attrs.values {
                XCTAssertFalse(value is UIView, "NSAttributedString must never retain UIView")
                XCTAssertFalse(value is UIViewController, "NSAttributedString must never retain UIViewController")
            }
        }

        // BSLayoutSnapshot baseline alignment helpers
        let baseFont = CTFontCreateWithName("Helvetica" as CFString, 17, nil)
        let sample = NSAttributedString(
            string: "Hello Baseline\nSecond Line",
            attributes: [NSAttributedString.Key(kCTFontAttributeName as String): baseFont]
        )
        let snapshot = BSParagraphLayoutEngine.layout(
            text: sample,
            container: BSContainerSpec(size: CGSize(width: 240, height: 200)),
            metrics: BSTextRenderContext(displayScale: 2, colorScheme: .light)
        ).snapshot
        let firstBase = snapshot.firstLineBaselineY
        let lastBase = snapshot.lastLineBaselineY
        XCTAssertNotNil(firstBase)
        XCTAssertNotNil(lastBase)
        XCTAssertGreaterThan(lastBase ?? 0, firstBase ?? 0)

        // Mount SwiftUI BSRichText inside HStack(alignment: .firstTextBaseline) and verify zero crash across proposals
        let hostView = UIHostingController(
            rootView: VStack(alignment: .leading) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Hello")
                    BSRichText("Hello")
                        .bsFont(.systemFont(ofSize: 17))
                }
                BSRichText("Long text wrapping inside constrained width proposal for SwiftUI v2 verification.")
                    .frame(width: 160)
                    .environment(\.dynamicTypeSize, .accessibility3)
            }
        )
        hostView.view.frame = CGRect(x: 0, y: 0, width: 390, height: 400)
        hostView.view.layoutIfNeeded()
        XCTAssertGreaterThan(hostView.view.bounds.height, 0)

        // Verify BSRichTextEditor view compiles and renders with String & BSTextDocument bindings + scrollDisabled + bsFocused
        var textValue = "Editable text"
        var docValue = BSTextDocument(plainText: "Editable document")
        var focused = false
        let editorHost = UIHostingController(
            rootView: VStack {
                BSRichTextEditor(text: Binding(get: { textValue }, set: { textValue = $0 }), placeholder: "Type...")
                    .bsFocused(Binding(get: { focused }, set: { focused = $0 }))
                    .keyboardAvoidanceMode(.layoutGuide)
                    .undoCoalesceInterval(0.45)
                    .scrollDisabled(true)
                BSRichTextEditor(document: Binding(get: { docValue }, set: { docValue = $0 }), placeholder: "Doc...")
            }
        )
        editorHost.view.frame = CGRect(x: 0, y: 0, width: 390, height: 400)
        editorHost.view.layoutIfNeeded()
        XCTAssertGreaterThan(editorHost.view.bounds.width, 0)
    }

    // MARK: - 7. Legacy Compat Stubs Perform Zero Window Allocation

    @available(*, deprecated)
    func testLegacyInteractionCompatStubsAreZeroWindowNoOps() {
        XCTAssertNil(TextEffectWindow.shared)
        XCTAssertNil(TextEffectWindow.window(for: nil))
        XCTAssertNil(TextKeyboardManager.default.keyboardWindow)
        XCTAssertNil(TextKeyboardManager.default.keyboardView)

        let caret = TextMagnifier.magnifier(with: .caret)
        XCTAssertEqual(caret?.fitSize, CGSize(width: 127, height: 127))
        XCTAssertEqual(caret?.snapshotSize, CGSize(width: 94, height: 94))

        let ranged = TextMagnifier.magnifier(with: .ranged)
        XCTAssertEqual(ranged?.fitSize, CGSize(width: 141, height: 60))
        XCTAssertEqual(ranged?.snapshotSize, CGSize(width: 106, height: 32))
    }
}
