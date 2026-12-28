import XCTest
import UIKit
import CoreText
@testable import BSTextCore
@testable import BSTextRender
@testable import BSTextEditor
@testable import BSTextCompat
import BSText

@objc(BSTestLegacyCGColorPayload)
private final class LegacyCGColorPayload: NSObject, NSCoding {
    let color: UIColor

    init(color: UIColor) {
        self.color = color
        super.init()
    }

    func encode(with coder: NSCoder) {
        coder.encode(color, forKey: "color")
    }

    required init?(coder: NSCoder) {
        guard let decoded = coder.decodeObject(forKey: "color") as? UIColor else {
            return nil
        }
        self.color = decoded
        super.init()
    }
}

private final class FailureCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func increment() {
        lock.lock()
        value += 1
        lock.unlock()
    }
    var count: Int {
        lock.lock()
        let v = value
        lock.unlock()
        return v
    }
}

@MainActor
private final class UndoSpyTextViewDelegate: NSObject, TextViewDelegate {
    var didChangeCount = 0

    func textViewDidChange(_ textView: BSTextView) {
        didChangeCount += 1
    }
}

final class BSTextP2ArchitectureTests: XCTestCase {

    private func makeSampleCGImage() -> CGImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4))
        let image = renderer.image { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        return image.cgImage!
    }

    private func makeSampleRubyAnnotation() -> CTRubyAnnotation {
        let ruby = TextRubyAnnotation()
        ruby.textBefore = "furigana"
        ruby.alignment = .center
        ruby.sizeFactor = 0.5
        return ruby.ctRubyAnnotation()!
    }

    private func makeSampleRunDelegate() -> CTRunDelegate {
        let delegate = TextRunDelegate()
        delegate.ascent = 12
        delegate.descent = 4
        delegate.width = 16
        return delegate.ctRunDelegate
    }

    func testTextArchiverRoundTripsCGColorCGImageRunDelegateAndRubyAnnotation() throws {
        let color = UIColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1.0).cgColor
        let cgImage = makeSampleCGImage()
        let runDelegate = makeSampleRunDelegate()
        let ruby = makeSampleRubyAnnotation()

        let source = NSMutableAttributedString(string: "漢字")
        let fullRange = NSRange(location: 0, length: source.length)
        source.addAttribute(NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String), value: color, range: fullRange)
        source.addAttribute(NSAttributedString.Key(rawValue: "BSTestCGImage"), value: cgImage, range: fullRange)
        source.addAttribute(NSAttributedString.Key(rawValue: kCTRunDelegateAttributeName as String), value: runDelegate, range: fullRange)
        source.addAttribute(NSAttributedString.Key(rawValue: kCTRubyAnnotationAttributeName as String), value: ruby, range: fullRange)

        let data = TextArchiver.archivedData(withRootObject: source)
        let decodedRaw: Any? = autoreleasepool {
            TextUnarchiver.unarchiveObject(with: data)
        }
        let decoded = try XCTUnwrap(decodedRaw as? NSAttributedString)
        XCTAssertEqual(decoded.string, "漢字")

        let decodedColor = try XCTUnwrap(decoded.attribute(NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String), at: 0, effectiveRange: nil))
        XCTAssertEqual(CFGetTypeID(decodedColor as CFTypeRef), CGColor.typeID)

        let decodedImage = try XCTUnwrap(decoded.attribute(NSAttributedString.Key(rawValue: "BSTestCGImage"), at: 0, effectiveRange: nil))
        XCTAssertEqual(CFGetTypeID(decodedImage as CFTypeRef), CGImage.typeID)

        let decodedDelegate = try XCTUnwrap(decoded.attribute(NSAttributedString.Key(rawValue: kCTRunDelegateAttributeName as String), at: 0, effectiveRange: nil))
        XCTAssertEqual(CFGetTypeID(decodedDelegate as CFTypeRef), CTRunDelegateGetTypeID())

        let decodedRuby = try XCTUnwrap(decoded.attribute(NSAttributedString.Key(rawValue: kCTRubyAnnotationAttributeName as String), at: 0, effectiveRange: nil))
        XCTAssertEqual(CFGetTypeID(decodedRuby as CFTypeRef), CTRubyAnnotationGetTypeID())
        let rubyRef = decodedRuby as! CTRubyAnnotation
        XCTAssertEqual(CTRubyAnnotationGetAlignment(rubyRef), .center)
        let rubyText = CTRubyAnnotationGetTextForPosition(rubyRef, .before) as String?
        XCTAssertEqual(rubyText, "furigana")
    }

    func testTextArchiverDecodesLegacyMangledClassNames() throws {
        let expectedColor = UIColor.systemRed
        let legacyNames = [
            "_TtC6BSTextP33_C72E39273DDC44DAA5EC7067D26023719BSCGColor",
            "BSText.BSCGColor",
            "YYCGColor"
        ]

        for legacyName in legacyNames {
            let archiver = NSKeyedArchiver(requiringSecureCoding: false)
            archiver.setClassName(legacyName, for: LegacyCGColorPayload.self)
            archiver.encode(LegacyCGColorPayload(color: expectedColor), forKey: NSKeyedArchiveRootObjectKey)
            archiver.finishEncoding()

            let decoded = try XCTUnwrap(
                TextUnarchiver.unarchiveObject(with: archiver.encodedData),
                "Failed to decode legacy archive class \(legacyName)"
            )
            XCTAssertEqual(CFGetTypeID(decoded as CFTypeRef), CGColor.typeID, "Expected CGColor for \(legacyName)")

            let decodedUIColor = UIColor(cgColor: decoded as! CGColor)
            var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
            var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
            expectedColor.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
            decodedUIColor.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
            XCTAssertEqual(r1, r2, accuracy: 0.01)
            XCTAssertEqual(g1, g2, accuracy: 0.01)
            XCTAssertEqual(b1, b2, accuracy: 0.01)
            XCTAssertEqual(a1, a2, accuracy: 0.01)
        }
    }

    func testTextUnarchiverConcurrentStressDoesNotRace() {
        let source = NSMutableAttributedString(string: "並列")
        let fullRange = NSRange(location: 0, length: source.length)
        source.addAttribute(NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String), value: UIColor.systemOrange.cgColor, range: fullRange)
        source.addAttribute(NSAttributedString.Key(rawValue: kCTRunDelegateAttributeName as String), value: makeSampleRunDelegate(), range: fullRange)
        source.addAttribute(NSAttributedString.Key(rawValue: kCTRubyAnnotationAttributeName as String), value: makeSampleRubyAnnotation(), range: fullRange)
        let data = TextArchiver.archivedData(withRootObject: source)

        let failureBox = FailureCounter()
        DispatchQueue.concurrentPerform(iterations: 20) { _ in
            autoreleasepool {
                guard let decoded = TextUnarchiver.unarchiveObject(with: data) as? NSAttributedString,
                      decoded.string == "並列",
                      let color = decoded.attribute(NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String), at: 0, effectiveRange: nil),
                      CFGetTypeID(color as CFTypeRef) == CGColor.typeID,
                      let delegate = decoded.attribute(NSAttributedString.Key(rawValue: kCTRunDelegateAttributeName as String), at: 0, effectiveRange: nil),
                      CFGetTypeID(delegate as CFTypeRef) == CTRunDelegateGetTypeID(),
                      let ruby = decoded.attribute(NSAttributedString.Key(rawValue: kCTRubyAnnotationAttributeName as String), at: 0, effectiveRange: nil),
                      CFGetTypeID(ruby as CFTypeRef) == CTRubyAnnotationGetTypeID() else {
                    failureBox.increment()
                    return
                }
            }
        }
        XCTAssertEqual(failureBox.count, 0)
    }

    func testDeltaUndoStackMinimalDiffMultiRunSuffixAndAttributeOnlyEdit() throws {
        let doc = NSMutableAttributedString()
        let colors: [UIColor] = [.label, .systemBlue, .systemGreen, .systemOrange]
        for i in 0..<250 {
            let chunk = String(repeating: "a", count: 20)
            doc.append(NSAttributedString(string: chunk, attributes: [
                .font: UIFont.systemFont(ofSize: 14),
                .foregroundColor: colors[i % colors.count]
            ]))
        }
        XCTAssertEqual(doc.length, 5_000)

        let stack = BSTextUndoStack(maximumUndoLevel: 3)
        stack.reset(baseline: doc, selectedRange: NSRange(location: 0, length: 0))

        // 1. Insert 1 character in the middle of a multi-run styled document.
        let insertIndex = 2_505
        doc.insert(NSAttributedString(string: "Z", attributes: [
            .font: UIFont.systemFont(ofSize: 14),
            .foregroundColor: UIColor.systemRed
        ]), at: insertIndex)
        stack.saveCheckpoint(currentText: doc, selectedRange: NSRange(location: insertIndex + 1, length: 0))

        let insertDelta = try XCTUnwrap(stack.lastRecordedDelta)
        XCTAssertEqual(insertDelta.oldSubstring.length, 0)
        XCTAssertEqual(insertDelta.newSubstring.length, 1)
        XCTAssertEqual(insertDelta.newSubstring.string, "Z")

        // 2. Attribute-only edit on a 5-char range.
        let beforeFormat = (doc.copy() as! NSAttributedString)
        let formatRange = NSRange(location: 100, length: 5)
        doc.addAttribute(.foregroundColor, value: UIColor.systemPurple, range: formatRange)
        let afterFormat = (doc.copy() as! NSAttributedString)
        stack.saveCheckpoint(currentText: doc, selectedRange: formatRange)

        let formatDelta = try XCTUnwrap(stack.lastRecordedDelta)
        XCTAssertEqual(formatDelta.range, formatRange)
        XCTAssertEqual(formatDelta.oldSubstring.length, 5)
        XCTAssertEqual(formatDelta.newSubstring.length, 5)

        let undone = try XCTUnwrap(stack.undo(currentText: afterFormat, currentSelectedRange: formatRange))
        XCTAssertTrue(undone.text.isEqual(to: beforeFormat))

        let redone = try XCTUnwrap(stack.redo(currentText: undone.text, currentSelectedRange: undone.selectedRange))
        XCTAssertTrue(redone.text.isEqual(to: afterFormat))

        // 3. Cap enforcement at maximumUndoLevel = 3.
        for i in 0..<4 {
            doc.append(NSAttributedString(string: "\(i)"))
            stack.saveCheckpoint(currentText: doc, selectedRange: NSRange(location: doc.length, length: 0))
        }
        XCTAssertEqual(stack.undoCount, 3)
    }

    @MainActor
    func testBSTextViewUndoRedoUpdatesTextSelectionAndDelegate() {
        let tv = BSTextView(frame: CGRect(x: 0, y: 0, width: 300, height: 120))
        let spy = UndoSpyTextViewDelegate()
        tv.delegate = spy
        tv.allowsUndoAndRedo = true

        tv.text = "Hello"
        tv.selectedRange = NSRange(location: 5, length: 0)
        tv.bs.saveUndoCheckpoint()

        tv.insertText(" World")
        XCTAssertEqual(tv.text, "Hello World")
        XCTAssertTrue(tv.bs.canUndo)
        let countBeforeUndo = spy.didChangeCount

        tv.bs.undo()
        XCTAssertEqual(tv.text, "Hello")
        XCTAssertEqual(tv.selectedRange, NSRange(location: 5, length: 0))
        XCTAssertTrue(tv.bs.canRedo)
        XCTAssertEqual(spy.didChangeCount, countBeforeUndo + 1)

        tv.bs.redo()
        XCTAssertEqual(tv.text, "Hello World")
        XCTAssertEqual(tv.selectedRange, NSRange(location: 11, length: 0))
        XCTAssertTrue(tv.bs.canUndo)
        XCTAssertEqual(spy.didChangeCount, countBeforeUndo + 2)
    }
}
