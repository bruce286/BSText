//
//  BSTextDocument.swift
//  BSTextCore
//
//  Cross-platform Codable, Sendable rich-text document schema (v1) with read-wide/write-strict rules.
//

import Foundation

/// A single styled UTF-16 range inside a `BSTextDocument`.
public struct BSTextDocumentRun: Codable, Hashable, Sendable {
    public var range: BSTextUTF16Range
    public var attributes: BSTextAttributes

    public init(range: BSTextUTF16Range, attributes: BSTextAttributes) {
        self.range = range
        self.attributes = attributes
    }
}

/// Diagnostic summary returned by `BSTextDocument.decodeWithReport(from:rangePolicy:)`.
public struct BSTextDocumentDecodeReport: Hashable, Sendable {
    public let document: BSTextDocument
    public let decodedSchemaVersion: Int
    public let droppedRuns: [BSTextDocumentError]
    public let unknownSchemaElementCount: Int
    public let decodeDurationMs: Double

    public init(
        document: BSTextDocument,
        decodedSchemaVersion: Int,
        droppedRuns: [BSTextDocumentError],
        unknownSchemaElementCount: Int,
        decodeDurationMs: Double
    ) {
        self.document = document
        self.decodedSchemaVersion = decodedSchemaVersion
        self.droppedRuns = droppedRuns
        self.unknownSchemaElementCount = unknownSchemaElementCount
        self.decodeDurationMs = decodeDurationMs
    }
}

/// Canonical serializable rich-text document (Schema v1).
/// Read-wide: retains unknown top-level extensions, attribute keys, attachment kinds, and highlight actions.
/// Write-strict: always emits `schemaVersion = 1` and coalesces adjacent identical runs.
public struct BSTextDocument: Codable, Hashable, Sendable {
    public enum RangeValidationPolicy: Sendable {
        case strict
        case dropInvalid
    }

    public static let currentSchemaVersion = 1
    public static let rangeValidationPolicyUserInfoKey = CodingUserInfoKey(
        rawValue: "com.BlueSky.BSText.RangeValidationPolicy"
    )!

    public var schemaVersion: Int
    public var plainText: String
    public var runs: [BSTextDocumentRun]
    public var attachments: [BSAttachmentID: BSAttachmentSpec]
    public var unknownExtensions: [String: BSJSONValue]

    public init(
        schemaVersion: Int = BSTextDocument.currentSchemaVersion,
        plainText: String,
        runs: [BSTextDocumentRun] = [],
        attachments: [BSAttachmentID: BSAttachmentSpec] = [:],
        unknownExtensions: [String: BSJSONValue] = [:]
    ) {
        self.schemaVersion = schemaVersion
        self.plainText = plainText
        self.runs = runs
        self.attachments = attachments
        self.unknownExtensions = unknownExtensions
    }

    // MARK: - Convenience Encode / Decode

    public static func decode(
        from data: Data,
        rangePolicy: RangeValidationPolicy = .strict
    ) throws -> BSTextDocument {
        return try decodeWithReport(from: data, rangePolicy: rangePolicy).document
    }

    public static func decodeWithReport(
        from data: Data,
        rangePolicy: RangeValidationPolicy = .strict
    ) throws -> BSTextDocumentDecodeReport {
        let start = CFAbsoluteTimeGetCurrent()
        let decoder = JSONDecoder()
        decoder.userInfo[rangeValidationPolicyUserInfoKey] = rangePolicy
        let document: BSTextDocument
        do {
            document = try decoder.decode(BSTextDocument.self, from: data)
        } catch let docError as BSTextDocumentError {
            throw docError
        } catch let decodingError as DecodingError {
            if case let .dataCorrupted(context) = decodingError,
               let underlying = context.underlyingError as? BSTextDocumentError {
                throw underlying
            }
            throw BSTextDocumentError.invalidJSONStructure(reason: Self.sanitizedDecodingReason(decodingError))
        } catch {
            throw BSTextDocumentError.invalidJSONStructure(reason: "decodeFailed")
        }

        let utf16Count = document.plainText.utf16.count
        var validRuns = [BSTextDocumentRun]()
        validRuns.reserveCapacity(document.runs.count)
        var droppedErrors = [BSTextDocumentError]()

        for run in document.runs {
            if let error = Self.validateRange(run.range, in: document.plainText, utf16Count: utf16Count) {
                switch rangePolicy {
                case .strict:
                    throw error
                case .dropInvalid:
                    droppedErrors.append(error)
                }
            } else {
                validRuns.append(run)
            }
        }

        let normalized = BSTextDocument(
            schemaVersion: document.schemaVersion,
            plainText: document.plainText,
            runs: validRuns,
            attachments: document.attachments,
            unknownExtensions: document.unknownExtensions
        )
        let unknownCount = normalized.unknownSchemaElementCount
        let durationMs = max(0, (CFAbsoluteTimeGetCurrent() - start) * 1000.0)
        BSTextDiagnostics.emit(BSTextDiagnosticsEvent(
            documentDecodeDurationMs: durationMs,
            unknownSchemaElementCount: unknownCount,
            schemaVersion: normalized.schemaVersion,
            detailCode: droppedErrors.isEmpty ? nil : "droppedInvalidRuns:\(droppedErrors.count)"
        ))

        return BSTextDocumentDecodeReport(
            document: normalized,
            decodedSchemaVersion: normalized.schemaVersion,
            droppedRuns: droppedErrors,
            unknownSchemaElementCount: unknownCount,
            decodeDurationMs: durationMs
        )
    }

    public func encodeToJSONData(prettyPrinted: Bool = false) throws -> Data {
        let encoder = JSONEncoder()
        var formatting: JSONEncoder.OutputFormatting = [.sortedKeys]
        if prettyPrinted {
            formatting.insert(.prettyPrinted)
        }
        encoder.outputFormatting = formatting
        return try encoder.encode(self)
    }

    /// Merges adjacent runs sharing identical `BSTextAttributes` and sorts runs by ascending location.
    public func coalescingRuns() -> BSTextDocument {
        guard runs.count > 1 else {
            return BSTextDocument(
                schemaVersion: Self.currentSchemaVersion,
                plainText: plainText,
                runs: runs.filter { !$0.attributes.isEmpty && $0.range.length > 0 },
                attachments: attachments,
                unknownExtensions: unknownExtensions
            )
        }
        let sorted = runs
            .filter { !$0.attributes.isEmpty && $0.range.length > 0 }
            .sorted { lhs, rhs in
                if lhs.range.location != rhs.range.location {
                    return lhs.range.location < rhs.range.location
                }
                return lhs.range.length < rhs.range.length
            }
        var merged = [BSTextDocumentRun]()
        merged.reserveCapacity(sorted.count)
        for run in sorted {
            if let last = merged.last,
               last.range.location + last.range.length == run.range.location,
               last.attributes == run.attributes {
                merged[merged.count - 1].range.length += run.range.length
            } else {
                merged.append(run)
            }
        }
        return BSTextDocument(
            schemaVersion: Self.currentSchemaVersion,
            plainText: plainText,
            runs: merged,
            attachments: attachments,
            unknownExtensions: unknownExtensions
        )
    }

    // MARK: - Codable

    private static let knownKeys: Set<String> = [
        "schemaVersion",
        "plainText",
        "runs",
        "attachments"
    ]

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: BSStringCodingKey.self)
        let decodedVersion = try container.decodeIfPresent(Int.self, forKey: BSStringCodingKey(stringValue: "schemaVersion")) ?? Self.currentSchemaVersion
        let decodedText = try container.decode(String.self, forKey: BSStringCodingKey(stringValue: "plainText"))
        let decodedRuns = try container.decodeIfPresent([BSTextDocumentRun].self, forKey: BSStringCodingKey(stringValue: "runs")) ?? []
        let decodedAttachments = try container.decodeIfPresent([BSAttachmentID: BSAttachmentSpec].self, forKey: BSStringCodingKey(stringValue: "attachments")) ?? [:]

        var unknown = [String: BSJSONValue]()
        for key in container.allKeys where !Self.knownKeys.contains(key.stringValue) {
            unknown[key.stringValue] = try container.decode(BSJSONValue.self, forKey: key)
        }

        if let policy = decoder.userInfo[Self.rangeValidationPolicyUserInfoKey] as? RangeValidationPolicy,
           policy == .strict {
            let utf16Count = decodedText.utf16.count
            for run in decodedRuns {
                if let error = Self.validateRange(run.range, in: decodedText, utf16Count: utf16Count) {
                    throw error
                }
            }
        }

        self.schemaVersion = decodedVersion
        self.plainText = decodedText
        self.runs = decodedRuns
        self.attachments = decodedAttachments
        self.unknownExtensions = unknown
    }

    public func encode(to encoder: Encoder) throws {
        let normalized = coalescingRuns()
        var container = encoder.container(keyedBy: BSStringCodingKey.self)
        try container.encode(Self.currentSchemaVersion, forKey: BSStringCodingKey(stringValue: "schemaVersion"))
        try container.encode(normalized.plainText, forKey: BSStringCodingKey(stringValue: "plainText"))
        try container.encode(normalized.runs, forKey: BSStringCodingKey(stringValue: "runs"))
        if !normalized.attachments.isEmpty {
            try container.encode(normalized.attachments, forKey: BSStringCodingKey(stringValue: "attachments"))
        }
        for (key, value) in normalized.unknownExtensions where !Self.knownKeys.contains(key) {
            try container.encode(value, forKey: BSStringCodingKey(stringValue: key))
        }
    }

    // MARK: - Internal Helpers

    var unknownSchemaElementCount: Int {
        var count = unknownExtensions.count
        for run in runs {
            count += run.attributes.unknownAttributes.count
            if let action = run.attributes.highlight?.action, case .unknown = action {
                count += 1
            }
        }
        for spec in attachments.values {
            if case .unknown = spec.kind {
                count += 1
            }
        }
        return count
    }

    private static func validateRange(_ range: BSTextUTF16Range, in text: String, utf16Count: Int) -> BSTextDocumentError? {
        guard range.location >= 0,
              range.length > 0,
              range.location <= utf16Count,
              range.length <= utf16Count - range.location else {
            return .unsupportedRange(location: range.location, length: range.length, textUTF16Length: utf16Count)
        }
        let start16 = text.utf16.index(text.utf16.startIndex, offsetBy: range.location)
        guard start16.samePosition(in: text) != nil else {
            return .invalidUTF16Boundary(offset: range.location, textUTF16Length: utf16Count)
        }
        let endOffset = range.location + range.length
        let end16 = text.utf16.index(text.utf16.startIndex, offsetBy: endOffset)
        guard end16.samePosition(in: text) != nil else {
            return .invalidUTF16Boundary(offset: endOffset, textUTF16Length: utf16Count)
        }
        return nil
    }

    private static func sanitizedDecodingReason(_ error: DecodingError) -> String {
        switch error {
        case .typeMismatch: return "typeMismatch"
        case .valueNotFound: return "valueNotFound"
        case .keyNotFound: return "keyNotFound"
        case .dataCorrupted: return "dataCorrupted"
        @unknown default: return "unknownDecodingError"
        }
    }
}
