//
//  BSTextDiagnostics.swift
//  BSTextCore
//
//  Privacy-safe document error codes and injectable diagnostics hook (zero body/URL leakage).
//

import Foundation
import os

/// Strongly typed errors emitted during document validation or legacy archive import.
/// Descriptions intentionally exclude plain text, backed text, userInfo, and URL query strings.
public enum BSTextDocumentError: Error, Hashable, Sendable, CustomStringConvertible, LocalizedError {
    case unsupportedRange(location: Int, length: Int, textUTF16Length: Int)
    case invalidUTF16Boundary(offset: Int, textUTF16Length: Int)
    case corruptedArchive
    case unallowedArchiveClass(className: String)
    case invalidJSONStructure(reason: String)

    public var description: String {
        switch self {
        case let .unsupportedRange(location, length, textUTF16Length):
            return "BSTextDocumentError.unsupportedRange(location: \(location), length: \(length), textUTF16Length: \(textUTF16Length))"
        case let .invalidUTF16Boundary(offset, textUTF16Length):
            return "BSTextDocumentError.invalidUTF16Boundary(offset: \(offset), textUTF16Length: \(textUTF16Length))"
        case .corruptedArchive:
            return "BSTextDocumentError.corruptedArchive"
        case let .unallowedArchiveClass(className):
            return "BSTextDocumentError.unallowedArchiveClass(className: \(className))"
        case let .invalidJSONStructure(reason):
            return "BSTextDocumentError.invalidJSONStructure(reason: \(reason))"
        }
    }

    public var errorDescription: String? {
        return description
    }
}

/// Privacy-safe structured diagnostics event emitted by BSTextCore and BSTextCompat.
public struct BSTextDiagnosticsEvent: Hashable, Sendable {
    public let documentDecodeDurationMs: Double?
    public let legacyMigrationDroppedCount: Int?
    public let unknownSchemaElementCount: Int?
    public let schemaVersion: Int?
    public let detailCode: String?

    public init(
        documentDecodeDurationMs: Double? = nil,
        legacyMigrationDroppedCount: Int? = nil,
        unknownSchemaElementCount: Int? = nil,
        schemaVersion: Int? = nil,
        detailCode: String? = nil
    ) {
        self.documentDecodeDurationMs = documentDecodeDurationMs
        self.legacyMigrationDroppedCount = legacyMigrationDroppedCount
        self.unknownSchemaElementCount = unknownSchemaElementCount
        self.schemaVersion = schemaVersion
        self.detailCode = detailCode
    }
}

/// Thread-safe injectable diagnostics callback hub backed by `OSAllocatedUnfairLock`.
public enum BSTextDiagnostics {
    private static let handlerLock = OSAllocatedUnfairLock<(@Sendable (BSTextDiagnosticsEvent) -> Void)?>(initialState: nil)

    public static var handler: (@Sendable (BSTextDiagnosticsEvent) -> Void)? {
        get { handlerLock.withLock { $0 } }
        set { handlerLock.withLock { $0 = newValue } }
    }

    package static func emit(_ event: BSTextDiagnosticsEvent) {
        let current = handlerLock.withLock { $0 }
        current?(event)
    }
}
