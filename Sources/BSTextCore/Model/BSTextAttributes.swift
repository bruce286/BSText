//
//  BSTextAttributes.swift
//  BSTextCore
//
//  Canonical immutable value-type attribute model, attachment descriptor, and highlight action union.
//

import Foundation

// MARK: - Dynamic Coding Key Helper

struct BSStringCodingKey: CodingKey, Hashable {
    let stringValue: String
    let intValue: Int?

    init(stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    init?(intValue: Int) {
        return nil
    }
}

// MARK: - Attachments

/// Strongly typed attachment identifier serializing as a JSON object key in dictionaries.
public struct BSAttachmentID: RawRepresentable, Codable, CodingKeyRepresentable, Hashable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.rawValue = value
    }

    public var codingKey: CodingKey {
        BSStringCodingKey(stringValue: rawValue)
    }

    public init?<T: CodingKey>(codingKey: T) {
        self.init(rawValue: codingKey.stringValue)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.rawValue = try container.decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Open-ended attachment kind preserving unknown future values across round-trips.
public enum BSAttachmentKind: Codable, Hashable, Sendable {
    case image
    case symbol
    case badge
    case remoteImage
    case customView
    case unknown(String)

    public var rawString: String {
        switch self {
        case .image: return "image"
        case .symbol: return "symbol"
        case .badge: return "badge"
        case .remoteImage: return "remoteImage"
        case .customView: return "customView"
        case .unknown(let raw): return raw
        }
    }

    public init(rawString: String) {
        switch rawString {
        case "image": self = .image
        case "symbol": self = .symbol
        case "badge": self = .badge
        case "remoteImage": self = .remoteImage
        case "customView": self = .customView
        default: self = .unknown(rawString)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(rawString: try container.decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawString)
    }
}

/// Pure data descriptor for an inline attachment (no `UIView` / `CALayer` references).
public struct BSAttachmentSpec: Codable, Hashable, Sendable {
    public var id: BSAttachmentID
    public var kind: BSAttachmentKind
    public var size: BSSize
    public var alignment: BSVerticalAlignment
    public var contentMode: BSContentMode
    public var insets: BSEdgeInsets
    public var backedText: String?
    public var deleteConfirm: Bool
    public var payload: [String: BSJSONValue]

    public init(
        id: BSAttachmentID,
        kind: BSAttachmentKind,
        size: BSSize,
        alignment: BSVerticalAlignment = .center,
        contentMode: BSContentMode = .scaleAspectFit,
        insets: BSEdgeInsets = .zero,
        backedText: String? = nil,
        deleteConfirm: Bool = false,
        payload: [String: BSJSONValue] = [:]
    ) {
        self.id = id
        self.kind = kind
        self.size = size
        self.alignment = alignment
        self.contentMode = contentMode
        self.insets = insets
        self.backedText = backedText
        self.deleteConfirm = deleteConfirm
        self.payload = payload
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case kind
        case size
        case alignment
        case contentMode
        case insets
        case backedText
        case deleteConfirm
        case payload
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(BSAttachmentID.self, forKey: .id)
        self.kind = try container.decode(BSAttachmentKind.self, forKey: .kind)
        self.size = try container.decode(BSSize.self, forKey: .size)
        self.alignment = try container.decodeIfPresent(BSVerticalAlignment.self, forKey: .alignment) ?? .center
        self.contentMode = try container.decodeIfPresent(BSContentMode.self, forKey: .contentMode) ?? .scaleAspectFit
        self.insets = try container.decodeIfPresent(BSEdgeInsets.self, forKey: .insets) ?? .zero
        self.backedText = try container.decodeIfPresent(String.self, forKey: .backedText)
        self.deleteConfirm = try container.decodeIfPresent(Bool.self, forKey: .deleteConfirm) ?? false
        self.payload = try container.decodeIfPresent([String: BSJSONValue].self, forKey: .payload) ?? [:]
    }
}

// MARK: - Highlights

/// Pressed-state visual overrides for an interactive highlight range.
public struct BSHighlightVisualStyle: Codable, Hashable, Sendable {
    public var foregroundColor: BSColorValue?
    public var backgroundColor: BSColorValue?
    public var font: BSFontSpec?
    public var underline: BSDecorationStyle?
    public var strikethrough: BSDecorationStyle?
    public var border: BSBorderStyle?
    public var backgroundBorder: BSBorderStyle?
    public var shadow: BSShadowStyle?

    public init(
        foregroundColor: BSColorValue? = nil,
        backgroundColor: BSColorValue? = nil,
        font: BSFontSpec? = nil,
        underline: BSDecorationStyle? = nil,
        strikethrough: BSDecorationStyle? = nil,
        border: BSBorderStyle? = nil,
        backgroundBorder: BSBorderStyle? = nil,
        shadow: BSShadowStyle? = nil
    ) {
        self.foregroundColor = foregroundColor
        self.backgroundColor = backgroundColor
        self.font = font
        self.underline = underline
        self.strikethrough = strikethrough
        self.border = border
        self.backgroundBorder = backgroundBorder
        self.shadow = shadow
    }
}

/// Pure data interaction descriptor replacing embedded non-Sendable closures.
public enum BSHighlightAction: Codable, Hashable, Sendable {
    case url(URL)
    case route(tag: String, params: [String: BSJSONValue])
    case entity(kind: String, value: String)
    case unknown(type: String, payload: BSJSONValue)

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: BSStringCodingKey.self)
        let type = try container.decode(String.self, forKey: BSStringCodingKey(stringValue: "type"))
        switch type {
        case "url":
            let url = try container.decode(URL.self, forKey: BSStringCodingKey(stringValue: "value"))
            self = .url(url)
        case "route":
            let tag = try container.decode(String.self, forKey: BSStringCodingKey(stringValue: "tag"))
            let params = try container.decodeIfPresent([String: BSJSONValue].self, forKey: BSStringCodingKey(stringValue: "params")) ?? [:]
            self = .route(tag: tag, params: params)
        case "entity":
            let kind = try container.decode(String.self, forKey: BSStringCodingKey(stringValue: "kind"))
            let value = try container.decode(String.self, forKey: BSStringCodingKey(stringValue: "value"))
            self = .entity(kind: kind, value: value)
        default:
            var rawObject = [String: BSJSONValue]()
            for key in container.allKeys {
                rawObject[key.stringValue] = try container.decode(BSJSONValue.self, forKey: key)
            }
            self = .unknown(type: type, payload: .object(rawObject))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: BSStringCodingKey.self)
        switch self {
        case .url(let url):
            try container.encode("url", forKey: BSStringCodingKey(stringValue: "type"))
            try container.encode(url, forKey: BSStringCodingKey(stringValue: "value"))
        case .route(let tag, let params):
            try container.encode("route", forKey: BSStringCodingKey(stringValue: "type"))
            try container.encode(tag, forKey: BSStringCodingKey(stringValue: "tag"))
            if !params.isEmpty {
                try container.encode(params, forKey: BSStringCodingKey(stringValue: "params"))
            }
        case .entity(let kind, let value):
            try container.encode("entity", forKey: BSStringCodingKey(stringValue: "type"))
            try container.encode(kind, forKey: BSStringCodingKey(stringValue: "kind"))
            try container.encode(value, forKey: BSStringCodingKey(stringValue: "value"))
        case .unknown(let type, let payload):
            if case .object(let dict) = payload {
                for (key, value) in dict {
                    if key == "type" { continue }
                    try container.encode(value, forKey: BSStringCodingKey(stringValue: key))
                }
            } else if payload != .null {
                try container.encode(payload, forKey: BSStringCodingKey(stringValue: "payload"))
            }
            try container.encode(type, forKey: BSStringCodingKey(stringValue: "type"))
        }
    }
}

/// Declarative highlight attribute combining optional visual override, action, and accessibility label.
public struct BSHighlightSpec: Codable, Hashable, Sendable {
    public var pressedStyle: BSHighlightVisualStyle?
    public var action: BSHighlightAction
    public var accessibilityLabel: String?

    public init(
        pressedStyle: BSHighlightVisualStyle? = nil,
        action: BSHighlightAction,
        accessibilityLabel: String? = nil
    ) {
        self.pressedStyle = pressedStyle
        self.action = action
        self.accessibilityLabel = accessibilityLabel
    }
}

// MARK: - Canonical Attributes Container

/// Canonical immutable value-type attribute container for `BSTextDocument` and `AttributeScope`.
/// Omits `nil` keys when encoding and preserves unrecognized future keys in `unknownAttributes`.
public struct BSTextAttributes: Codable, Hashable, Sendable {
    public var font: BSFontSpec?
    public var foregroundColor: BSColorValue?
    public var backgroundColor: BSColorValue?
    public var kern: Double?
    public var baselineOffset: Double?
    public var strokeColor: BSColorValue?
    public var strokeWidth: Double?
    public var paragraphStyle: BSParagraphSpec?
    public var shadow: BSShadowStyle?
    public var innerShadow: BSShadowStyle?
    public var underline: BSDecorationStyle?
    public var strikethrough: BSDecorationStyle?
    public var border: BSBorderStyle?
    public var backgroundBorder: BSBorderStyle?
    public var blockBorder: BSBorderStyle?
    public var ruby: BSRubySpec?
    public var binding: BSBindingSpec?
    public var backedString: String?
    public var attachmentID: BSAttachmentID?
    public var highlight: BSHighlightSpec?
    public var glyphTransform: BSAffineTransform?
    public var unknownAttributes: [String: BSJSONValue]

    public var isEmpty: Bool {
        return font == nil &&
            foregroundColor == nil &&
            backgroundColor == nil &&
            kern == nil &&
            baselineOffset == nil &&
            strokeColor == nil &&
            strokeWidth == nil &&
            paragraphStyle == nil &&
            shadow == nil &&
            innerShadow == nil &&
            underline == nil &&
            strikethrough == nil &&
            border == nil &&
            backgroundBorder == nil &&
            blockBorder == nil &&
            ruby == nil &&
            binding == nil &&
            backedString == nil &&
            attachmentID == nil &&
            highlight == nil &&
            glyphTransform == nil &&
            unknownAttributes.isEmpty
    }

    public init(
        font: BSFontSpec? = nil,
        foregroundColor: BSColorValue? = nil,
        backgroundColor: BSColorValue? = nil,
        kern: Double? = nil,
        baselineOffset: Double? = nil,
        strokeColor: BSColorValue? = nil,
        strokeWidth: Double? = nil,
        paragraphStyle: BSParagraphSpec? = nil,
        shadow: BSShadowStyle? = nil,
        innerShadow: BSShadowStyle? = nil,
        underline: BSDecorationStyle? = nil,
        strikethrough: BSDecorationStyle? = nil,
        border: BSBorderStyle? = nil,
        backgroundBorder: BSBorderStyle? = nil,
        blockBorder: BSBorderStyle? = nil,
        ruby: BSRubySpec? = nil,
        binding: BSBindingSpec? = nil,
        backedString: String? = nil,
        attachmentID: BSAttachmentID? = nil,
        highlight: BSHighlightSpec? = nil,
        glyphTransform: BSAffineTransform? = nil,
        unknownAttributes: [String: BSJSONValue] = [:]
    ) {
        self.font = font
        self.foregroundColor = foregroundColor
        self.backgroundColor = backgroundColor
        self.kern = kern
        self.baselineOffset = baselineOffset
        self.strokeColor = strokeColor
        self.strokeWidth = strokeWidth
        self.paragraphStyle = paragraphStyle
        self.shadow = shadow
        self.innerShadow = innerShadow
        self.underline = underline
        self.strikethrough = strikethrough
        self.border = border
        self.backgroundBorder = backgroundBorder
        self.blockBorder = blockBorder
        self.ruby = ruby
        self.binding = binding
        self.backedString = backedString
        self.attachmentID = attachmentID
        self.highlight = highlight
        self.glyphTransform = glyphTransform
        self.unknownAttributes = unknownAttributes
    }

    private static let knownKeys: Set<String> = [
        "font",
        "foregroundColor",
        "backgroundColor",
        "kern",
        "baselineOffset",
        "strokeColor",
        "strokeWidth",
        "paragraphStyle",
        "shadow",
        "innerShadow",
        "underline",
        "strikethrough",
        "border",
        "backgroundBorder",
        "blockBorder",
        "ruby",
        "binding",
        "backedString",
        "attachmentID",
        "highlight",
        "glyphTransform"
    ]

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: BSStringCodingKey.self)
        self.font = try container.decodeIfPresent(BSFontSpec.self, forKey: BSStringCodingKey(stringValue: "font"))
        self.foregroundColor = try container.decodeIfPresent(BSColorValue.self, forKey: BSStringCodingKey(stringValue: "foregroundColor"))
        self.backgroundColor = try container.decodeIfPresent(BSColorValue.self, forKey: BSStringCodingKey(stringValue: "backgroundColor"))
        self.kern = try container.decodeIfPresent(Double.self, forKey: BSStringCodingKey(stringValue: "kern"))
        self.baselineOffset = try container.decodeIfPresent(Double.self, forKey: BSStringCodingKey(stringValue: "baselineOffset"))
        self.strokeColor = try container.decodeIfPresent(BSColorValue.self, forKey: BSStringCodingKey(stringValue: "strokeColor"))
        self.strokeWidth = try container.decodeIfPresent(Double.self, forKey: BSStringCodingKey(stringValue: "strokeWidth"))
        self.paragraphStyle = try container.decodeIfPresent(BSParagraphSpec.self, forKey: BSStringCodingKey(stringValue: "paragraphStyle"))
        self.shadow = try container.decodeIfPresent(BSShadowStyle.self, forKey: BSStringCodingKey(stringValue: "shadow"))
        self.innerShadow = try container.decodeIfPresent(BSShadowStyle.self, forKey: BSStringCodingKey(stringValue: "innerShadow"))
        self.underline = try container.decodeIfPresent(BSDecorationStyle.self, forKey: BSStringCodingKey(stringValue: "underline"))
        self.strikethrough = try container.decodeIfPresent(BSDecorationStyle.self, forKey: BSStringCodingKey(stringValue: "strikethrough"))
        self.border = try container.decodeIfPresent(BSBorderStyle.self, forKey: BSStringCodingKey(stringValue: "border"))
        self.backgroundBorder = try container.decodeIfPresent(BSBorderStyle.self, forKey: BSStringCodingKey(stringValue: "backgroundBorder"))
        self.blockBorder = try container.decodeIfPresent(BSBorderStyle.self, forKey: BSStringCodingKey(stringValue: "blockBorder"))
        self.ruby = try container.decodeIfPresent(BSRubySpec.self, forKey: BSStringCodingKey(stringValue: "ruby"))
        self.binding = try container.decodeIfPresent(BSBindingSpec.self, forKey: BSStringCodingKey(stringValue: "binding"))
        self.backedString = try container.decodeIfPresent(String.self, forKey: BSStringCodingKey(stringValue: "backedString"))
        self.attachmentID = try container.decodeIfPresent(BSAttachmentID.self, forKey: BSStringCodingKey(stringValue: "attachmentID"))
        self.highlight = try container.decodeIfPresent(BSHighlightSpec.self, forKey: BSStringCodingKey(stringValue: "highlight"))
        self.glyphTransform = try container.decodeIfPresent(BSAffineTransform.self, forKey: BSStringCodingKey(stringValue: "glyphTransform"))

        var unknown = [String: BSJSONValue]()
        for key in container.allKeys where !Self.knownKeys.contains(key.stringValue) {
            unknown[key.stringValue] = try container.decode(BSJSONValue.self, forKey: key)
        }
        self.unknownAttributes = unknown
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: BSStringCodingKey.self)
        try container.encodeIfPresent(font, forKey: BSStringCodingKey(stringValue: "font"))
        try container.encodeIfPresent(foregroundColor, forKey: BSStringCodingKey(stringValue: "foregroundColor"))
        try container.encodeIfPresent(backgroundColor, forKey: BSStringCodingKey(stringValue: "backgroundColor"))
        try container.encodeIfPresent(kern, forKey: BSStringCodingKey(stringValue: "kern"))
        try container.encodeIfPresent(baselineOffset, forKey: BSStringCodingKey(stringValue: "baselineOffset"))
        try container.encodeIfPresent(strokeColor, forKey: BSStringCodingKey(stringValue: "strokeColor"))
        try container.encodeIfPresent(strokeWidth, forKey: BSStringCodingKey(stringValue: "strokeWidth"))
        try container.encodeIfPresent(paragraphStyle, forKey: BSStringCodingKey(stringValue: "paragraphStyle"))
        try container.encodeIfPresent(shadow, forKey: BSStringCodingKey(stringValue: "shadow"))
        try container.encodeIfPresent(innerShadow, forKey: BSStringCodingKey(stringValue: "innerShadow"))
        try container.encodeIfPresent(underline, forKey: BSStringCodingKey(stringValue: "underline"))
        try container.encodeIfPresent(strikethrough, forKey: BSStringCodingKey(stringValue: "strikethrough"))
        try container.encodeIfPresent(border, forKey: BSStringCodingKey(stringValue: "border"))
        try container.encodeIfPresent(backgroundBorder, forKey: BSStringCodingKey(stringValue: "backgroundBorder"))
        try container.encodeIfPresent(blockBorder, forKey: BSStringCodingKey(stringValue: "blockBorder"))
        try container.encodeIfPresent(ruby, forKey: BSStringCodingKey(stringValue: "ruby"))
        try container.encodeIfPresent(binding, forKey: BSStringCodingKey(stringValue: "binding"))
        try container.encodeIfPresent(backedString, forKey: BSStringCodingKey(stringValue: "backedString"))
        try container.encodeIfPresent(attachmentID, forKey: BSStringCodingKey(stringValue: "attachmentID"))
        try container.encodeIfPresent(highlight, forKey: BSStringCodingKey(stringValue: "highlight"))
        try container.encodeIfPresent(glyphTransform, forKey: BSStringCodingKey(stringValue: "glyphTransform"))

        for (key, value) in unknownAttributes where !Self.knownKeys.contains(key) {
            try container.encode(value, forKey: BSStringCodingKey(stringValue: key))
        }
    }
}
