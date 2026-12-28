import Foundation
import os
import XCTest
@testable import BSTextCore

final class BSTextValueModelAndDocumentTests: XCTestCase {

    // MARK: - 1. Value Semantics & CoW Isolation

    func testValueModelCopyIsolationAcrossStylesAndAttributedStrings() throws {
        let level3 = BSShadowStyle(color: .srgb(r: 0, g: 0, b: 1, a: 0.5), offset: BSSize(width: 2, height: 2), radius: 6)
        let level2 = BSShadowStyle(color: .srgb(r: 0, g: 1, b: 0, a: 0.6), offset: BSSize(width: 1, height: 1), radius: 4, subShadows: [level3])
        let level1 = BSShadowStyle(color: .black, offset: BSSize(width: 0, height: 1), radius: 2, subShadows: [level2])

        var shadowCopy = level1
        shadowCopy.subShadows[0].subShadows[0].radius = 99
        XCTAssertEqual(level1.subShadows[0].subShadows[0].radius, 6)
        XCTAssertEqual(shadowCopy.subShadows[0].subShadows[0].radius, 99)

        let sharedBorder = BSBorderStyle(
            lineStyle: BSLineStyle(thickness: .single, pattern: .dash),
            strokeWidth: 1.5,
            strokeColor: .srgb(r: 0.2, g: 0.4, b: 0.8),
            fillColor: .srgb(r: 0.9, g: 0.95, b: 1.0),
            cornerRadius: 6
        )

        var attr = AttributedString("Hello World")
        let firstRange = attr.index(attr.startIndex, offsetByCharacters: 0)..<attr.index(attr.startIndex, offsetByCharacters: 5)
        let secondRange = attr.index(attr.startIndex, offsetByCharacters: 6)..<attr.endIndex
        attr[firstRange][BSBorderAttribute.self] = sharedBorder
        attr[secondRange][BSBorderAttribute.self] = sharedBorder

        var mutated = sharedBorder
        mutated.cornerRadius = 20
        attr[firstRange][BSBorderAttribute.self] = mutated

        XCTAssertEqual(attr[firstRange][BSBorderAttribute.self]?.cornerRadius, 20)
        XCTAssertEqual(attr[secondRange][BSBorderAttribute.self]?.cornerRadius, 6)
        XCTAssertEqual(sharedBorder.cornerRadius, 6)
    }

    // MARK: - 2. Schema v1 JSON Round-Trip, Run Coalescing & Nil Omission

    func testBSTextDocumentSchemaV1JSONRoundTripOmitsNullAndCoalescesRuns() throws {
        let boldAttrs = BSTextAttributes(
            font: BSFontSpec(size: 16, weight: 0.4, traits: [.bold]),
            foregroundColor: .black
        )
        let badgeID: BSAttachmentID = "badge-1"
        let badgeSpec = BSAttachmentSpec(
            id: badgeID,
            kind: .badge,
            size: BSSize(width: 24, height: 16),
            payload: ["label": "VIP"]
        )
        let doc = BSTextDocument(
            schemaVersion: BSTextDocument.currentSchemaVersion,
            plainText: "HiVIP!",
            runs: [
                BSTextDocumentRun(range: BSTextUTF16Range(location: 0, length: 1), attributes: boldAttrs),
                BSTextDocumentRun(range: BSTextUTF16Range(location: 1, length: 1), attributes: boldAttrs),
                BSTextDocumentRun(range: BSTextUTF16Range(location: 2, length: 3), attributes: BSTextAttributes(attachmentID: badgeID))
            ],
            attachments: [badgeID: badgeSpec]
        )

        let data = try doc.encodeToJSONData(prettyPrinted: false)
        let jsonString = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertFalse(jsonString.contains(":null"), "Encoded JSON must omit nil optional fields")

        let rawObject = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(rawObject["schemaVersion"] as? Int, 1)
        XCTAssertTrue(rawObject["attachments"] is [String: Any], "attachments must encode as JSON object, not array")
        let encodedRuns = try XCTUnwrap(rawObject["runs"] as? [[String: Any]])
        XCTAssertEqual(encodedRuns.count, 2, "Adjacent identical runs should coalesce on encode")

        let decoded = try BSTextDocument.decode(from: data, rangePolicy: .strict)
        XCTAssertEqual(decoded.schemaVersion, 1)
        XCTAssertEqual(decoded.plainText, "HiVIP!")
        XCTAssertEqual(decoded.runs.count, 2)
        XCTAssertEqual(decoded.attachments[badgeID]?.payload["label"], .string("VIP"))
    }

    // MARK: - 3. Range Validation & Privacy Redaction

    func testRangeValidationStrictAndDropInvalidAndPrivacySafeErrors() throws {
        let secretText = "PRIVATE_USER_MESSAGE_🚀"
        let emojiStart = (secretText as NSString).range(of: "🚀").location

        let outOfBoundsJSON = """
        {
          "schemaVersion": 1,
          "plainText": "\(secretText)",
          "runs": [
            { "range": { "location": 0, "length": 999 }, "attributes": { "kern": 1.0 } }
          ],
          "attachments": {}
        }
        """.data(using: .utf8)!

        XCTAssertThrowsError(try BSTextDocument.decode(from: outOfBoundsJSON, rangePolicy: .strict)) { error in
            let text = String(describing: error) + " " + error.localizedDescription
            XCTAssertFalse(text.contains("PRIVATE_USER_MESSAGE"), "Error message must never leak plainText")
            if case BSTextDocumentError.unsupportedRange = error {
                // expected
            } else {
                XCTFail("Expected unsupportedRange, got \(error)")
            }
        }

        let dropReport = try BSTextDocument.decodeWithReport(from: outOfBoundsJSON, rangePolicy: .dropInvalid)
        XCTAssertEqual(dropReport.droppedRuns.count, 1)
        XCTAssertTrue(dropReport.document.runs.isEmpty)

        // Splitting surrogate pair inside emoji
        let splitEmojiJSON = """
        {
          "schemaVersion": 1,
          "plainText": "\(secretText)",
          "runs": [
            { "range": { "location": \(emojiStart + 1), "length": 1 }, "attributes": { "kern": 0.5 } }
          ],
          "attachments": {}
        }
        """.data(using: .utf8)!

        XCTAssertThrowsError(try BSTextDocument.decode(from: splitEmojiJSON, rangePolicy: .strict)) { error in
            let text = String(describing: error) + " " + error.localizedDescription
            XCTAssertFalse(text.contains("PRIVATE_USER_MESSAGE"))
            if case BSTextDocumentError.invalidUTF16Boundary = error {
                // expected
            } else {
                XCTFail("Expected invalidUTF16Boundary, got \(error)")
            }
        }
    }

    // MARK: - 4. Forward-Compatible Read-Wide / Write-Strict

    func testForwardCompatibilityPreservesUnknownExtensionsKindsActionsAndAttributes() throws {
        let diagEvents = OSAllocatedUnfairLock<[BSTextDiagnosticsEvent]>(initialState: [])
        let previousHandler = BSTextDiagnostics.handler
        BSTextDiagnostics.handler = { event in
            diagEvents.withLock { $0.append(event) }
        }
        defer { BSTextDiagnostics.handler = previousHandler }

        let futureJSON = """
        {
          "schemaVersion": 2,
          "plainText": "Future",
          "futureTopLevel": { "flag": true },
          "runs": [
            {
              "range": { "location": 0, "length": 6 },
              "attributes": {
                "kern": 2.0,
                "futureAttr": "sparkle",
                "attachmentID": "anim-1",
                "highlight": {
                  "action": { "type": "miniapp", "appId": "wx123", "path": "/home" }
                }
              }
            }
          ],
          "attachments": {
            "anim-1": {
              "id": "anim-1",
              "kind": "lottie",
              "size": { "width": 40, "height": 40 },
              "payload": { "asset": "fire.json" }
            }
          }
        }
        """.data(using: .utf8)!

        let report = try BSTextDocument.decodeWithReport(from: futureJSON, rangePolicy: .strict)
        XCTAssertGreaterThan(report.unknownSchemaElementCount, 0)
        XCTAssertEqual(report.document.attachments["anim-1"]?.kind, .unknown("lottie"))
        XCTAssertEqual(report.document.runs[0].attributes.unknownAttributes["futureAttr"], .string("sparkle"))
        XCTAssertEqual(report.document.runs[0].attributes.kern, 2.0)

        if case let .unknown(type, payload)? = report.document.runs[0].attributes.highlight?.action {
            XCTAssertEqual(type, "miniapp")
            XCTAssertEqual(payload.foundationObject as? NSDictionary != nil, true)
        } else {
            XCTFail("Expected unknown highlight action to be preserved")
        }

        let reencoded = try report.document.encodeToJSONData(prettyPrinted: false)
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: reencoded) as? [String: Any])
        XCTAssertEqual(obj["schemaVersion"] as? Int, 1, "Write-strict must output schemaVersion 1")
        XCTAssertNotNil(obj["futureTopLevel"], "Unknown top-level extensions must round-trip")

        let recorded = diagEvents.withLock { $0 }
        XCTAssertTrue(recorded.contains { ($0.unknownSchemaElementCount ?? 0) > 0 })
    }

    // MARK: - 5. AttributeScopes.BSTextCoreAttributes 13-Key Round-Trip

    func testCoreAttributeScopeRoundTripsAll13CustomKeys() throws {
        var attr = AttributedString("CoreScope")
        let full = attr.startIndex..<attr.endIndex
        let shadow = BSShadowStyle(color: .black, offset: BSSize(width: 1, height: 1), radius: 2)
        let deco = BSDecorationStyle(lineStyle: BSLineStyle(thickness: .single, pattern: .dash), width: 1.5, color: .srgb(r: 0, g: 0.5, b: 1))
        let border = BSBorderStyle(fillColor: .srgb(r: 1, g: 0.9, b: 0.2), cornerRadius: 4)
        let ruby = BSRubySpec(textBefore: "かな")
        let binding = BSBindingSpec(deleteConfirm: true)
        let highlight = BSHighlightSpec(action: .route(tag: "profile", params: ["id": .int(42)]), accessibilityLabel: "Open")
        let transform = BSAffineTransform(a: 1, b: 0.2, c: 0, d: 1, tx: 0, ty: 0)

        attr[full][BSBackedStringAttribute.self] = "raw"
        attr[full][BSBindingAttribute.self] = binding
        attr[full][BSShadowAttribute.self] = shadow
        attr[full][BSInnerShadowAttribute.self] = shadow
        attr[full][BSUnderlineAttribute.self] = deco
        attr[full][BSStrikethroughAttribute.self] = deco
        attr[full][BSBorderAttribute.self] = border
        attr[full][BSBackgroundBorderAttribute.self] = border
        attr[full][BSBlockBorderAttribute.self] = border
        attr[full][BSAttachmentAttribute.self] = "att-1"
        attr[full][BSHighlightAttribute.self] = highlight
        attr[full][BSRubyAttribute.self] = ruby
        attr[full][BSGlyphTransformAttribute.self] = transform

        let doc = BSTextDocument(
            coreAttributedString: attr,
            attachments: ["att-1": BSAttachmentSpec(id: "att-1", kind: .symbol, size: BSSize(width: 16, height: 16))]
        )
        let roundTripped = doc.toCoreAttributedString()
        let rtFull = roundTripped.startIndex..<roundTripped.endIndex
        XCTAssertEqual(roundTripped[rtFull][BSBackedStringAttribute.self], "raw")
        XCTAssertEqual(roundTripped[rtFull][BSBindingAttribute.self], binding)
        XCTAssertEqual(roundTripped[rtFull][BSShadowAttribute.self], shadow)
        XCTAssertEqual(roundTripped[rtFull][BSInnerShadowAttribute.self], shadow)
        XCTAssertEqual(roundTripped[rtFull][BSUnderlineAttribute.self], deco)
        XCTAssertEqual(roundTripped[rtFull][BSStrikethroughAttribute.self], deco)
        XCTAssertEqual(roundTripped[rtFull][BSBorderAttribute.self], border)
        XCTAssertEqual(roundTripped[rtFull][BSBackgroundBorderAttribute.self], border)
        XCTAssertEqual(roundTripped[rtFull][BSBlockBorderAttribute.self], border)
        XCTAssertEqual(roundTripped[rtFull][BSAttachmentAttribute.self], "att-1")
        XCTAssertEqual(roundTripped[rtFull][BSHighlightAttribute.self], highlight)
        XCTAssertEqual(roundTripped[rtFull][BSRubyAttribute.self], ruby)
        XCTAssertEqual(roundTripped[rtFull][BSGlyphTransformAttribute.self], transform)
    }

    // MARK: - 6. Concurrent Stress (100 Tasks + BSTextAtomicInt32)

    func testConcurrentDocumentCodableAndAtomicInt32Stress() async throws {
        let baseDoc = BSTextDocument(
            schemaVersion: 1,
            plainText: "Concurrent BSText 3.0 🚀",
            runs: [
                BSTextDocumentRun(
                    range: BSTextUTF16Range(location: 0, length: 10),
                    attributes: BSTextAttributes(
                        font: BSFontSpec(size: 15, traits: [.bold]),
                        foregroundColor: .srgb(r: 0.1, g: 0.3, b: 0.9)
                    )
                )
            ],
            attachments: [:]
        )
        let counter = BSTextAtomicInt32(0)

        try await withThrowingTaskGroup(of: Bool.self) { group in
            for _ in 0..<100 {
                group.addTask {
                    let encoded = try baseDoc.encodeToJSONData(prettyPrinted: false)
                    let decoded = try BSTextDocument.decode(from: encoded, rangePolicy: .strict)
                    counter.increment()
                    return decoded == baseDoc
                }
            }
            for try await ok in group {
                XCTAssertTrue(ok)
            }
        }
        XCTAssertEqual(counter.value, 100)
    }
}
