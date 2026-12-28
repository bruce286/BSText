//
//  BSTextDecorations.swift
//  BSTextCore
//
//  Pure value-type shadow, line style, decoration, border, ruby, and binding specs.
//

import Foundation
import CoreText

// MARK: - Shadow

/// Recursive immutable shadow specification preserving arbitrary multi-shadow chains.
public struct BSShadowStyle: Codable, Hashable, Sendable {
    public var color: BSColorValue?
    public var offset: BSSize
    public var radius: Double
    public var blendMode: BSBlendMode
    public var subShadows: [BSShadowStyle]

    public init(
        color: BSColorValue? = nil,
        offset: BSSize = BSSize(width: 0, height: 1),
        radius: Double = 2,
        blendMode: BSBlendMode = .normal,
        subShadows: [BSShadowStyle] = []
    ) {
        self.color = color
        self.offset = offset
        self.radius = radius
        self.blendMode = blendMode
        self.subShadows = subShadows
    }

    private enum CodingKeys: String, CodingKey {
        case color, offset, radius, blendMode, subShadows
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.color = try c.decodeIfPresent(BSColorValue.self, forKey: .color)
        self.offset = try c.decodeIfPresent(BSSize.self, forKey: .offset) ?? BSSize(width: 0, height: 1)
        self.radius = try c.decodeIfPresent(Double.self, forKey: .radius) ?? 2
        self.blendMode = try c.decodeIfPresent(BSBlendMode.self, forKey: .blendMode) ?? .normal
        self.subShadows = try c.decodeIfPresent([BSShadowStyle].self, forKey: .subShadows) ?? []
    }
}

// MARK: - Line Style

public enum BSLineThickness: String, Codable, Hashable, Sendable {
    case none
    case single
    case thick
    case double

    public var rawBitmask: Int {
        switch self {
        case .none: return BSTextLineThickness.none.rawValue
        case .single: return BSTextLineThickness.single.rawValue
        case .thick: return BSTextLineThickness.thick.rawValue
        case .double: return BSTextLineThickness.double.rawValue
        }
    }

    public init(legacyThickness: BSTextLineThickness) {
        switch legacyThickness {
        case .none: self = .none
        case .single: self = .single
        case .thick: self = .thick
        case .double: self = .double
        }
    }

    public var legacyThickness: BSTextLineThickness {
        switch self {
        case .none: return .none
        case .single: return .single
        case .thick: return .thick
        case .double: return .double
        }
    }
}

public enum BSLinePattern: String, Codable, Hashable, Sendable {
    case solid
    case dot
    case dash
    case dashDot
    case dashDotDot
    case circleDot

    public var rawBitmask: Int {
        switch self {
        case .solid: return BSTextLinePattern.solid.rawValue
        case .dot: return BSTextLinePattern.dot.rawValue
        case .dash: return BSTextLinePattern.dash.rawValue
        case .dashDot: return BSTextLinePattern.dashDot.rawValue
        case .dashDotDot: return BSTextLinePattern.dashDotDot.rawValue
        case .circleDot: return BSTextLinePattern.circleDot.rawValue
        }
    }

    public init(legacyPattern: BSTextLinePattern) {
        switch legacyPattern {
        case .solid: self = .solid
        case .dot: self = .dot
        case .dash: self = .dash
        case .dashDot: self = .dashDot
        case .dashDotDot: self = .dashDotDot
        case .circleDot: self = .circleDot
        }
    }

    public var legacyPattern: BSTextLinePattern {
        switch self {
        case .solid: return .solid
        case .dot: return .dot
        case .dash: return .dash
        case .dashDot: return .dashDot
        case .dashDotDot: return .dashDotDot
        case .circleDot: return .circleDot
        }
    }
}

/// Orthogonal line style combining thickness and dash pattern without illegal bit combinations.
public struct BSLineStyle: Codable, Hashable, Sendable {
    public var thickness: BSLineThickness
    public var pattern: BSLinePattern

    public static let none = BSLineStyle(thickness: .none, pattern: .solid)
    public static let single = BSLineStyle(thickness: .single, pattern: .solid)
    public static let thick = BSLineStyle(thickness: .thick, pattern: .solid)
    public static let double = BSLineStyle(thickness: .double, pattern: .solid)

    public init(thickness: BSLineThickness = .single, pattern: BSLinePattern = .solid) {
        self.thickness = thickness
        self.pattern = pattern
    }

    public init(options: BSTextLineStyleOptions) {
        self.thickness = BSLineThickness(legacyThickness: options.thickness)
        self.pattern = BSLinePattern(legacyPattern: options.pattern)
    }

    public init(rawValue: Int) {
        self.init(options: BSTextLineStyleOptions(rawValue: rawValue))
    }

    public var options: BSTextLineStyleOptions {
        return BSTextLineStyleOptions(thickness: thickness.legacyThickness, pattern: pattern.legacyPattern)
    }

    public var rawValue: Int {
        return thickness.rawBitmask | pattern.rawBitmask
    }
}

// MARK: - Decoration & Border

public struct BSDecorationStyle: Codable, Hashable, Sendable {
    public var lineStyle: BSLineStyle
    public var width: Double?
    public var color: BSColorValue?
    public var shadow: BSShadowStyle?

    public static let single = BSDecorationStyle(lineStyle: .single)

    public init(
        lineStyle: BSLineStyle = .single,
        width: Double? = nil,
        color: BSColorValue? = nil,
        shadow: BSShadowStyle? = nil
    ) {
        self.lineStyle = lineStyle
        self.width = width
        self.color = color
        self.shadow = shadow
    }

    private enum CodingKeys: String, CodingKey {
        case lineStyle, width, color, shadow
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.lineStyle = try c.decodeIfPresent(BSLineStyle.self, forKey: .lineStyle) ?? .single
        self.width = try c.decodeIfPresent(Double.self, forKey: .width)
        self.color = try c.decodeIfPresent(BSColorValue.self, forKey: .color)
        self.shadow = try c.decodeIfPresent(BSShadowStyle.self, forKey: .shadow)
    }
}

public struct BSBorderStyle: Codable, Hashable, Sendable {
    public var lineStyle: BSLineStyle
    public var strokeWidth: Double
    public var strokeColor: BSColorValue?
    public var fillColor: BSColorValue?
    public var cornerRadius: Double
    public var insets: BSEdgeInsets
    public var lineJoin: BSLineJoin
    public var shadow: BSShadowStyle?

    public init(
        lineStyle: BSLineStyle = .single,
        strokeWidth: Double = 0,
        strokeColor: BSColorValue? = nil,
        fillColor: BSColorValue? = nil,
        cornerRadius: Double = 0,
        insets: BSEdgeInsets = .zero,
        lineJoin: BSLineJoin = .miter,
        shadow: BSShadowStyle? = nil
    ) {
        self.lineStyle = lineStyle
        self.strokeWidth = strokeWidth
        self.strokeColor = strokeColor
        self.fillColor = fillColor
        self.cornerRadius = cornerRadius
        self.insets = insets
        self.lineJoin = lineJoin
        self.shadow = shadow
    }

    private enum CodingKeys: String, CodingKey {
        case lineStyle, strokeWidth, strokeColor, fillColor, cornerRadius, insets, lineJoin, shadow
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.lineStyle = try c.decodeIfPresent(BSLineStyle.self, forKey: .lineStyle) ?? .single
        self.strokeWidth = try c.decodeIfPresent(Double.self, forKey: .strokeWidth) ?? 0
        self.strokeColor = try c.decodeIfPresent(BSColorValue.self, forKey: .strokeColor)
        self.fillColor = try c.decodeIfPresent(BSColorValue.self, forKey: .fillColor)
        self.cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? 0
        self.insets = try c.decodeIfPresent(BSEdgeInsets.self, forKey: .insets) ?? .zero
        self.lineJoin = try c.decodeIfPresent(BSLineJoin.self, forKey: .lineJoin) ?? .miter
        self.shadow = try c.decodeIfPresent(BSShadowStyle.self, forKey: .shadow)
    }

    public static func fill(
        _ color: BSColorValue,
        cornerRadius: Double = 4,
        insets: BSEdgeInsets = BSEdgeInsets(top: -1, left: -3, bottom: -1, right: -3)
    ) -> BSBorderStyle {
        return BSBorderStyle(fillColor: color, cornerRadius: cornerRadius, insets: insets)
    }

    public static func stroke(
        _ color: BSColorValue,
        width: Double = 1,
        cornerRadius: Double = 4,
        insets: BSEdgeInsets = BSEdgeInsets(top: -1, left: -3, bottom: -1, right: -3)
    ) -> BSBorderStyle {
        return BSBorderStyle(strokeWidth: width, strokeColor: color, cornerRadius: cornerRadius, insets: insets)
    }
}

// MARK: - Ruby & Binding

public enum BSRubyAlignment: String, Codable, Hashable, Sendable {
    case auto
    case start
    case center
    case end
    case distributeLetter
    case distributeSpace
    case lineEdge

    fileprivate var ctAlignment: CTRubyAlignment {
        switch self {
        case .auto: return .auto
        case .start: return .start
        case .center: return .center
        case .end: return .end
        case .distributeLetter: return .distributeLetter
        case .distributeSpace: return .distributeSpace
        case .lineEdge: return .lineEdge
        }
    }

    fileprivate init(_ ct: CTRubyAlignment) {
        switch ct {
        case .auto: self = .auto
        case .start: self = .start
        case .center: self = .center
        case .end: self = .end
        case .distributeLetter: self = .distributeLetter
        case .distributeSpace: self = .distributeSpace
        case .lineEdge: self = .lineEdge
        case .invalid: self = .auto
        @unknown default: self = .auto
        }
    }
}

public enum BSRubyOverhang: String, Codable, Hashable, Sendable {
    case auto
    case start
    case end
    case none

    fileprivate var ctOverhang: CTRubyOverhang {
        switch self {
        case .auto: return .auto
        case .start: return .start
        case .end: return .end
        case .none: return .none
        }
    }

    fileprivate init(_ ct: CTRubyOverhang) {
        switch ct {
        case .auto: self = .auto
        case .start: self = .start
        case .end: self = .end
        case .none: self = .none
        case .invalid: self = .auto
        @unknown default: self = .auto
        }
    }
}

/// Pure value-type Ruby annotation descriptor convertible to/from `CTRubyAnnotation`.
public struct BSRubySpec: Codable, Hashable, Sendable {
    public var alignment: BSRubyAlignment
    public var overhang: BSRubyOverhang
    public var sizeFactor: Double
    public var textBefore: String?
    public var textAfter: String?
    public var textInterCharacter: String?
    public var textInline: String?

    public init(
        alignment: BSRubyAlignment = .auto,
        overhang: BSRubyOverhang = .auto,
        sizeFactor: Double = 0.5,
        textBefore: String? = nil,
        textAfter: String? = nil,
        textInterCharacter: String? = nil,
        textInline: String? = nil
    ) {
        self.alignment = alignment
        self.overhang = overhang
        self.sizeFactor = sizeFactor
        self.textBefore = textBefore
        self.textAfter = textAfter
        self.textInterCharacter = textInterCharacter
        self.textInline = textInline
    }

    private enum CodingKeys: String, CodingKey {
        case alignment, overhang, sizeFactor, textBefore, textAfter, textInterCharacter, textInline
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.alignment = try c.decodeIfPresent(BSRubyAlignment.self, forKey: .alignment) ?? .auto
        self.overhang = try c.decodeIfPresent(BSRubyOverhang.self, forKey: .overhang) ?? .auto
        self.sizeFactor = try c.decodeIfPresent(Double.self, forKey: .sizeFactor) ?? 0.5
        self.textBefore = try c.decodeIfPresent(String.self, forKey: .textBefore)
        self.textAfter = try c.decodeIfPresent(String.self, forKey: .textAfter)
        self.textInterCharacter = try c.decodeIfPresent(String.self, forKey: .textInterCharacter)
        self.textInline = try c.decodeIfPresent(String.self, forKey: .textInline)
    }

    public init(ctRuby: CTRubyAnnotation) {
        self.alignment = BSRubyAlignment(CTRubyAnnotationGetAlignment(ctRuby))
        self.overhang = BSRubyOverhang(CTRubyAnnotationGetOverhang(ctRuby))
        self.sizeFactor = Double(CTRubyAnnotationGetSizeFactor(ctRuby))
        self.textBefore = CTRubyAnnotationGetTextForPosition(ctRuby, .before) as String?
        self.textAfter = CTRubyAnnotationGetTextForPosition(ctRuby, .after) as String?
        self.textInterCharacter = CTRubyAnnotationGetTextForPosition(ctRuby, .interCharacter) as String?
        self.textInline = CTRubyAnnotationGetTextForPosition(ctRuby, .inline) as String?
    }

    public func makeCTRubyAnnotation() -> CTRubyAnnotation? {
        let beforeCF = textBefore.map { $0 as CFString }
        let afterCF = textAfter.map { $0 as CFString }
        let interCF = textInterCharacter.map { $0 as CFString }
        let inlineCF = textInline.map { $0 as CFString }

        var textArray: [Unmanaged<CFString>?] = Array(repeating: nil, count: Int(CTRubyPosition.count.rawValue))
        if let s = beforeCF { textArray[Int(CTRubyPosition.before.rawValue)] = Unmanaged.passUnretained(s) }
        if let s = afterCF { textArray[Int(CTRubyPosition.after.rawValue)] = Unmanaged.passUnretained(s) }
        if let s = interCF { textArray[Int(CTRubyPosition.interCharacter.rawValue)] = Unmanaged.passUnretained(s) }
        if let s = inlineCF { textArray[Int(CTRubyPosition.inline.rawValue)] = Unmanaged.passUnretained(s) }

        return withExtendedLifetime((beforeCF, afterCF, interCF, inlineCF)) {
            textArray.withUnsafeMutableBufferPointer { buf in
                CTRubyAnnotationCreate(alignment.ctAlignment, overhang.ctOverhang, CGFloat(sizeFactor), buf.baseAddress!)
            }
        }
    }
}

/// Atomic range editing binding descriptor.
public struct BSBindingSpec: Codable, Hashable, Sendable {
    public var deleteConfirm: Bool

    public init(deleteConfirm: Bool = false) {
        self.deleteConfirm = deleteConfirm
    }

    private enum CodingKeys: String, CodingKey {
        case deleteConfirm
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.deleteConfirm = try c.decodeIfPresent(Bool.self, forKey: .deleteConfirm) ?? false
    }
}
