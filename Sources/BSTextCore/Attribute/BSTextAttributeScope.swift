//
//  BSTextAttributeScope.swift
//  BSTextCore
//
//  Native Foundation AttributedString AttributeScope exposing all 13 BSText custom keys
//  plus 8 core typography/paragraph keys with lossless BSTextDocument round-tripping.
//

import Foundation

// MARK: - 13 RFC-02 Custom Attribute Keys

public enum BSBorderAttribute: CodableAttributedStringKey {
    public typealias Value = BSBorderStyle
    public static let name = "com.BlueSky.BSText.border"
}

public enum BSBackgroundBorderAttribute: CodableAttributedStringKey {
    public typealias Value = BSBorderStyle
    public static let name = "com.BlueSky.BSText.backgroundBorder"
}

public enum BSBlockBorderAttribute: CodableAttributedStringKey {
    public typealias Value = BSBorderStyle
    public static let name = "com.BlueSky.BSText.blockBorder"
}

public enum BSShadowAttribute: CodableAttributedStringKey {
    public typealias Value = BSShadowStyle
    public static let name = "com.BlueSky.BSText.shadow"
}

public enum BSInnerShadowAttribute: CodableAttributedStringKey {
    public typealias Value = BSShadowStyle
    public static let name = "com.BlueSky.BSText.innerShadow"
}

public enum BSUnderlineAttribute: CodableAttributedStringKey {
    public typealias Value = BSDecorationStyle
    public static let name = "com.BlueSky.BSText.underline"
}

public enum BSStrikethroughAttribute: CodableAttributedStringKey {
    public typealias Value = BSDecorationStyle
    public static let name = "com.BlueSky.BSText.strikethrough"
}

public enum BSRubyAttribute: CodableAttributedStringKey {
    public typealias Value = BSRubySpec
    public static let name = "com.BlueSky.BSText.ruby"
}

public enum BSBindingAttribute: CodableAttributedStringKey {
    public typealias Value = BSBindingSpec
    public static let name = "com.BlueSky.BSText.binding"
}

public enum BSBackedStringAttribute: CodableAttributedStringKey {
    public typealias Value = String
    public static let name = "com.BlueSky.BSText.backedString"
}

public enum BSAttachmentAttribute: CodableAttributedStringKey {
    public typealias Value = BSAttachmentID
    public static let name = "com.BlueSky.BSText.attachment"
}

public enum BSHighlightAttribute: CodableAttributedStringKey {
    public typealias Value = BSHighlightSpec
    public static let name = "com.BlueSky.BSText.highlight"
}

public enum BSGlyphTransformAttribute: CodableAttributedStringKey {
    public typealias Value = BSAffineTransform
    public static let name = "com.BlueSky.BSText.glyphTransform"
}

// MARK: - 8 Core Typography & Paragraph Keys

public enum BSFontAttribute: CodableAttributedStringKey {
    public typealias Value = BSFontSpec
    public static let name = "com.BlueSky.BSText.font"
}

public enum BSForegroundColorAttribute: CodableAttributedStringKey {
    public typealias Value = BSColorValue
    public static let name = "com.BlueSky.BSText.foregroundColor"
}

public enum BSBackgroundColorAttribute: CodableAttributedStringKey {
    public typealias Value = BSColorValue
    public static let name = "com.BlueSky.BSText.backgroundColor"
}

public enum BSStrokeColorAttribute: CodableAttributedStringKey {
    public typealias Value = BSColorValue
    public static let name = "com.BlueSky.BSText.strokeColor"
}

public enum BSStrokeWidthAttribute: CodableAttributedStringKey {
    public typealias Value = Double
    public static let name = "com.BlueSky.BSText.strokeWidth"
}

public enum BSKernAttribute: CodableAttributedStringKey {
    public typealias Value = Double
    public static let name = "com.BlueSky.BSText.kern"
}

public enum BSBaselineOffsetAttribute: CodableAttributedStringKey {
    public typealias Value = Double
    public static let name = "com.BlueSky.BSText.baselineOffset"
}

public enum BSParagraphStyleAttribute: CodableAttributedStringKey {
    public typealias Value = BSParagraphSpec
    public static let name = "com.BlueSky.BSText.paragraphStyle"
}

// MARK: - AttributeScope & Dynamic Lookup

public extension AttributeScopes {
    struct BSTextCoreAttributes: AttributeScope {
        public let border: BSBorderAttribute
        public let backgroundBorder: BSBackgroundBorderAttribute
        public let blockBorder: BSBlockBorderAttribute
        public let shadow: BSShadowAttribute
        public let innerShadow: BSInnerShadowAttribute
        public let underline: BSUnderlineAttribute
        public let strikethrough: BSStrikethroughAttribute
        public let ruby: BSRubyAttribute
        public let binding: BSBindingAttribute
        public let backedString: BSBackedStringAttribute
        public let attachment: BSAttachmentAttribute
        public let highlight: BSHighlightAttribute
        public let glyphTransform: BSGlyphTransformAttribute

        public let font: BSFontAttribute
        public let foregroundColor: BSForegroundColorAttribute
        public let backgroundColor: BSBackgroundColorAttribute
        public let strokeColor: BSStrokeColorAttribute
        public let strokeWidth: BSStrokeWidthAttribute
        public let kern: BSKernAttribute
        public let baselineOffset: BSBaselineOffsetAttribute
        public let paragraphStyle: BSParagraphStyleAttribute

        public let foundation: FoundationAttributes
    }

    var bsTextCore: BSTextCoreAttributes.Type { BSTextCoreAttributes.self }
}

public extension AttributeDynamicLookup {
    subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.BSTextCoreAttributes, T>) -> T {
        return self[T.self]
    }
}

// MARK: - Lossless BSTextDocument <-> AttributedString Conversion

public extension BSTextDocument {
    /// Builds a `BSTextDocument` from a `Foundation.AttributedString` using `AttributeScopes.BSTextCoreAttributes`.
    init(coreAttributedString: AttributedString, attachments: [BSAttachmentID: BSAttachmentSpec] = [:]) {
        let plainText = String(coreAttributedString.characters)
        var runs = [BSTextDocumentRun]()
        runs.reserveCapacity(coreAttributedString.runs.count)

        for run in coreAttributedString.runs {
            let nsRange = NSRange(run.range, in: coreAttributedString)
            guard nsRange.location != NSNotFound, nsRange.length > 0 else { continue }
            var attrs = BSTextAttributes()
            attrs.font = run[BSFontAttribute.self]
            attrs.foregroundColor = run[BSForegroundColorAttribute.self]
            attrs.backgroundColor = run[BSBackgroundColorAttribute.self]
            attrs.strokeColor = run[BSStrokeColorAttribute.self]
            attrs.strokeWidth = run[BSStrokeWidthAttribute.self]
            attrs.kern = run[BSKernAttribute.self]
            attrs.baselineOffset = run[BSBaselineOffsetAttribute.self]
            attrs.paragraphStyle = run[BSParagraphStyleAttribute.self]
            attrs.shadow = run[BSShadowAttribute.self]
            attrs.innerShadow = run[BSInnerShadowAttribute.self]
            attrs.underline = run[BSUnderlineAttribute.self]
            attrs.strikethrough = run[BSStrikethroughAttribute.self]
            attrs.border = run[BSBorderAttribute.self]
            attrs.backgroundBorder = run[BSBackgroundBorderAttribute.self]
            attrs.blockBorder = run[BSBlockBorderAttribute.self]
            attrs.ruby = run[BSRubyAttribute.self]
            attrs.binding = run[BSBindingAttribute.self]
            attrs.backedString = run[BSBackedStringAttribute.self]
            attrs.attachmentID = run[BSAttachmentAttribute.self]
            attrs.highlight = run[BSHighlightAttribute.self]
            attrs.glyphTransform = run[BSGlyphTransformAttribute.self]

            if !attrs.isEmpty {
                runs.append(BSTextDocumentRun(range: BSTextUTF16Range(nsRange), attributes: attrs))
            }
        }

        self.init(
            schemaVersion: Self.currentSchemaVersion,
            plainText: plainText,
            runs: runs,
            attachments: attachments
        )
    }

    /// Exports this document into a `Foundation.AttributedString` carrying all 21 core attributes losslessly.
    func toCoreAttributedString() -> AttributedString {
        var result = AttributedString(plainText)
        let utf16Count = plainText.utf16.count
        for run in runs {
            let loc = run.range.location
            let len = run.range.length
            guard loc >= 0, len > 0, loc <= utf16Count, len <= utf16Count - loc else { continue }
            let start16 = plainText.utf16.index(plainText.utf16.startIndex, offsetBy: loc)
            let end16 = plainText.utf16.index(start16, offsetBy: len)
            guard let startStr = start16.samePosition(in: plainText),
                  let endStr = end16.samePosition(in: plainText),
                  let startAttr = AttributedString.Index(startStr, within: result),
                  let endAttr = AttributedString.Index(endStr, within: result) else {
                continue
            }
            let range = startAttr..<endAttr
            let attrs = run.attributes
            if let v = attrs.font { result[range][BSFontAttribute.self] = v }
            if let v = attrs.foregroundColor { result[range][BSForegroundColorAttribute.self] = v }
            if let v = attrs.backgroundColor { result[range][BSBackgroundColorAttribute.self] = v }
            if let v = attrs.strokeColor { result[range][BSStrokeColorAttribute.self] = v }
            if let v = attrs.strokeWidth { result[range][BSStrokeWidthAttribute.self] = v }
            if let v = attrs.kern { result[range][BSKernAttribute.self] = v }
            if let v = attrs.baselineOffset { result[range][BSBaselineOffsetAttribute.self] = v }
            if let v = attrs.paragraphStyle { result[range][BSParagraphStyleAttribute.self] = v }
            if let v = attrs.shadow { result[range][BSShadowAttribute.self] = v }
            if let v = attrs.innerShadow { result[range][BSInnerShadowAttribute.self] = v }
            if let v = attrs.underline { result[range][BSUnderlineAttribute.self] = v }
            if let v = attrs.strikethrough { result[range][BSStrikethroughAttribute.self] = v }
            if let v = attrs.border { result[range][BSBorderAttribute.self] = v }
            if let v = attrs.backgroundBorder { result[range][BSBackgroundBorderAttribute.self] = v }
            if let v = attrs.blockBorder { result[range][BSBlockBorderAttribute.self] = v }
            if let v = attrs.ruby { result[range][BSRubyAttribute.self] = v }
            if let v = attrs.binding { result[range][BSBindingAttribute.self] = v }
            if let v = attrs.backedString { result[range][BSBackedStringAttribute.self] = v }
            if let v = attrs.attachmentID { result[range][BSAttachmentAttribute.self] = v }
            if let v = attrs.highlight { result[range][BSHighlightAttribute.self] = v }
            if let v = attrs.glyphTransform { result[range][BSGlyphTransformAttribute.self] = v }
        }
        return result
    }
}
