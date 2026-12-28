//
//  BSJSONValue.swift
//  BSTextCore
//
//  Strictly finite, Sendable JSON value representation for extensible document payloads.
//

import Foundation
import CoreFoundation

/// Immutable, `Sendable` JSON tree supporting schema-forward unknown extensions.
public enum BSJSONValue: Codable, Hashable, Sendable,
    ExpressibleByNilLiteral,
    ExpressibleByBooleanLiteral,
    ExpressibleByIntegerLiteral,
    ExpressibleByFloatLiteral,
    ExpressibleByStringLiteral,
    ExpressibleByArrayLiteral,
    ExpressibleByDictionaryLiteral {

    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([BSJSONValue])
    case object([String: BSJSONValue])

    // MARK: - Literal Conformances

    public init(nilLiteral: ()) {
        self = .null
    }

    public init(booleanLiteral value: Bool) {
        self = .bool(value)
    }

    public init(integerLiteral value: Int64) {
        self = .int(value)
    }

    public init(floatLiteral value: Double) {
        self = value == 0 ? .double(0.0) : .double(value)
    }

    public init(stringLiteral value: String) {
        self = .string(value)
    }

    public init(arrayLiteral elements: BSJSONValue...) {
        self = .array(elements)
    }

    public init(dictionaryLiteral elements: (String, BSJSONValue)...) {
        var dict = [String: BSJSONValue](minimumCapacity: elements.count)
        for (key, value) in elements {
            dict[key] = value
        }
        self = .object(dict)
    }

    // MARK: - Foundation Interop

    /// Converts a Foundation plist/JSON object into a `BSJSONValue`.
    /// Distinguishes `Bool` from numeric `NSNumber`, rejects non-finite doubles, and normalizes `-0.0` to `0.0`.
    public init?(foundationObject: Any) {
        switch foundationObject {
        case is NSNull:
            self = .null
        case let str as String:
            self = .string(str)
        case let url as URL:
            self = .string(url.absoluteString)
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                self = .bool(number.boolValue)
            } else if CFNumberIsFloatType(number) {
                let d = number.doubleValue
                guard d.isFinite else { return nil }
                self = .double(d == 0 ? 0.0 : d)
            } else {
                self = .int(number.int64Value)
            }
        case let array as NSArray:
            var converted = [BSJSONValue]()
            converted.reserveCapacity(array.count)
            for item in array {
                guard let value = BSJSONValue(foundationObject: item) else { return nil }
                converted.append(value)
            }
            self = .array(converted)
        case let dict as NSDictionary:
            var converted = [String: BSJSONValue](minimumCapacity: dict.count)
            for (rawKey, rawValue) in dict {
                guard let key = rawKey as? String,
                      let value = BSJSONValue(foundationObject: rawValue) else {
                    return nil
                }
                converted[key] = value
            }
            self = .object(converted)
        default:
            return nil
        }
    }

    /// Converts this value back to Foundation objects suitable for `NSDictionary` / `NSArray`.
    public var foundationObject: Any {
        switch self {
        case .null:
            return NSNull()
        case .bool(let b):
            return NSNumber(value: b)
        case .int(let i):
            return NSNumber(value: i)
        case .double(let d):
            return NSNumber(value: d)
        case .string(let s):
            return s
        case .array(let items):
            return items.map { $0.foundationObject }
        case .object(let dict):
            var result = [String: Any](minimumCapacity: dict.count)
            for (key, value) in dict {
                result[key] = value.foundationObject
            }
            return result
        }
    }

    // MARK: - Codable

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? container.decode(Int64.self) {
            self = .int(i)
        } else if let d = try? container.decode(Double.self) {
            guard d.isFinite else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Non-finite Double is not valid JSON."
                )
            }
            self = .double(d == 0 ? 0.0 : d)
        } else if let s = try? container.decode(String.self) {
            self = .string(s)
        } else if let arr = try? container.decode([BSJSONValue].self) {
            self = .array(arr)
        } else if let obj = try? container.decode([String: BSJSONValue].self) {
            self = .object(obj)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported JSON value."
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null:
            try container.encodeNil()
        case .bool(let b):
            try container.encode(b)
        case .int(let i):
            try container.encode(i)
        case .double(let d):
            guard d.isFinite else {
                throw EncodingError.invalidValue(
                    d,
                    EncodingError.Context(
                        codingPath: encoder.codingPath,
                        debugDescription: "Non-finite Double cannot be encoded to JSON."
                    )
                )
            }
            try container.encode(d == 0 ? 0.0 : d)
        case .string(let s):
            try container.encode(s)
        case .array(let arr):
            try container.encode(arr)
        case .object(let obj):
            try container.encode(obj)
        }
    }
}
