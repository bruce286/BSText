//
//  BSTextTokens.swift
//  BSTextCore
//
//  Platform-independent, immutable, Sendable rendering tokens and CoreText handle wrappers.
//

import Foundation
import CoreText
import CoreGraphics

/// Immutable rendering context passed explicitly into layout, cache, and draw pipelines.
public struct BSTextRenderContext: Hashable, Sendable {
    public enum ColorScheme: Int, Hashable, Sendable {
        case unspecified = 0
        case light = 1
        case dark = 2
    }

    public enum Contrast: Int, Hashable, Sendable {
        case unspecified = 0
        case standard = 1
        case high = 2
    }

    public enum LayoutDirection: Int, Hashable, Sendable {
        case leftToRight = 0
        case rightToLeft = 1
    }

    public enum PixelSnapPolicy: Int, Hashable, Sendable {
        case nearestPixel = 0
        case halfPixelStroke = 1
        case none = 2
    }

    public let displayScale: CGFloat
    public let colorScheme: ColorScheme
    public let contrast: Contrast
    public let layoutDirection: LayoutDirection
    public let contentSizeCategory: String
    public let pixelSnapPolicy: PixelSnapPolicy
    public let prefersExtendedRange: Bool

    public init(
        displayScale: CGFloat = 1,
        colorScheme: ColorScheme = .unspecified,
        contrast: Contrast = .unspecified,
        layoutDirection: LayoutDirection = .leftToRight,
        contentSizeCategory: String = "UICTContentSizeCategoryL",
        pixelSnapPolicy: PixelSnapPolicy = .nearestPixel,
        prefersExtendedRange: Bool = false
    ) {
        self.displayScale = displayScale > 0 && displayScale.isFinite ? displayScale : 1
        self.colorScheme = colorScheme
        self.contrast = contrast
        self.layoutDirection = layoutDirection
        self.contentSizeCategory = contentSizeCategory
        self.pixelSnapPolicy = pixelSnapPolicy
        self.prefersExtendedRange = prefersExtendedRange
    }

    /// Returns a copy with `colorScheme` stripped for layout cache keys (dynamic colors do not alter glyph metrics).
    public var layoutMetricsKey: BSTextRenderContext {
        return BSTextRenderContext(
            displayScale: displayScale,
            colorScheme: .unspecified,
            contrast: .unspecified,
            layoutDirection: layoutDirection,
            contentSizeCategory: contentSizeCategory,
            pixelSnapPolicy: pixelSnapPolicy,
            prefersExtendedRange: prefersExtendedRange
        )
    }

    public static let `default` = BSTextRenderContext()

    public var bytesPerPixel: Int {
        return prefersExtendedRange ? 8 : 4
    }

    public var scaleQuantized: Int {
        return max(1, Int((displayScale * 100).rounded()))
    }

    @inline(__always)
    public func pixelRound(_ value: CGFloat) -> CGFloat {
        return BSTextCoreUtilities.cgFloatPixelRound(value, scale: displayScale)
    }

    @inline(__always)
    public func pixelCeil(_ value: CGFloat) -> CGFloat {
        return BSTextCoreUtilities.cgFloatPixelCeil(value, scale: displayScale)
    }

    @inline(__always)
    public func pixelFloor(_ value: CGFloat) -> CGFloat {
        return BSTextCoreUtilities.cgFloatPixelFloor(value, scale: displayScale)
    }

    @inline(__always)
    public func pixelHalf(_ value: CGFloat) -> CGFloat {
        return BSTextCoreUtilities.cgFloatPixelHalf(value, scale: displayScale)
    }

    @inline(__always)
    public func pixelRound(_ point: CGPoint) -> CGPoint {
        return BSTextCoreUtilities.cgPointPixelRound(point, scale: displayScale)
    }

    @inline(__always)
    public func pixelCeil(_ point: CGPoint) -> CGPoint {
        return BSTextCoreUtilities.cgPointPixelCeil(point, scale: displayScale)
    }

    @inline(__always)
    public func pixelFloor(_ point: CGPoint) -> CGPoint {
        return BSTextCoreUtilities.cgPointPixelFloor(point, scale: displayScale)
    }

    @inline(__always)
    public func pixelHalf(_ point: CGPoint) -> CGPoint {
        return BSTextCoreUtilities.cgPointPixelHalf(point, scale: displayScale)
    }

    @inline(__always)
    public func pixelRound(_ size: CGSize) -> CGSize {
        return BSTextCoreUtilities.cgSizePixelRound(size, scale: displayScale)
    }

    @inline(__always)
    public func pixelCeil(_ size: CGSize) -> CGSize {
        return BSTextCoreUtilities.cgSizePixelCeil(size, scale: displayScale)
    }

    @inline(__always)
    public func pixelFloor(_ size: CGSize) -> CGSize {
        return BSTextCoreUtilities.cgSizePixelFloor(size, scale: displayScale)
    }

    @inline(__always)
    public func pixelHalf(_ size: CGSize) -> CGSize {
        return BSTextCoreUtilities.cgSizePixelHalf(size, scale: displayScale)
    }

    @inline(__always)
    public func pixelRound(_ rect: CGRect) -> CGRect {
        return BSTextCoreUtilities.cgRectPixelRound(rect, scale: displayScale)
    }

    @inline(__always)
    public func pixelCeil(_ rect: CGRect) -> CGRect {
        return BSTextCoreUtilities.cgRectPixelCeil(rect, scale: displayScale)
    }

    @inline(__always)
    public func pixelFloor(_ rect: CGRect) -> CGRect {
        return BSTextCoreUtilities.cgRectPixelFloor(rect, scale: displayScale)
    }

    @inline(__always)
    public func pixelHalf(_ rect: CGRect) -> CGRect {
        return BSTextCoreUtilities.cgRectPixelHalf(rect, scale: displayScale)
    }
}

/// Platform-independent color token supporting static sRGBA and dynamic trait-resolved colors.
public enum BSTextColorToken: Hashable, Sendable {
    case rgba(r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat)
    case dynamic(id: String, resolver: @Sendable (BSTextRenderContext) -> CGColor)

    public static func == (lhs: BSTextColorToken, rhs: BSTextColorToken) -> Bool {
        switch (lhs, rhs) {
        case let (.rgba(lr, lg, lb, la), .rgba(rr, rg, rb, ra)):
            return lr == rr && lg == rg && lb == rb && la == ra
        case let (.dynamic(lid, _), .dynamic(rid, _)):
            return lid == rid
        default:
            return false
        }
    }

    public func hash(into hasher: inout Hasher) {
        switch self {
        case let .rgba(r, g, b, a):
            hasher.combine(0)
            hasher.combine(r)
            hasher.combine(g)
            hasher.combine(b)
            hasher.combine(a)
        case let .dynamic(id, _):
            hasher.combine(1)
            hasher.combine(id)
        }
    }

    /// Resolves this token to a `CGColor` for the supplied rendering context.
    public func resolveCGColor(in context: BSTextRenderContext) -> CGColor {
        switch self {
        case let .rgba(r, g, b, a):
            let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            var components: [CGFloat] = [r, g, b, a]
            return CGColor(colorSpace: space, components: &components) ?? CGColor(gray: 0, alpha: a)
        case let .dynamic(_, resolver):
            return resolver(context)
        }
    }

    public static let clear = BSTextColorToken.rgba(r: 0, g: 0, b: 0, a: 0)
    public static let black = BSTextColorToken.rgba(r: 0, g: 0, b: 0, a: 1)
    public static let white = BSTextColorToken.rgba(r: 1, g: 1, b: 1, a: 1)
}

/// Platform-independent semantic color palette for light/dark rendering defaults.
public struct BSTextColorPalette: Hashable, Sendable {
    public let primaryText: BSTextColorToken
    public let secondaryText: BSTextColorToken
    public let link: BSTextColorToken
    public let highlightBackground: BSTextColorToken
    public let selectionBackground: BSTextColorToken

    public init(
        primaryText: BSTextColorToken,
        secondaryText: BSTextColorToken,
        link: BSTextColorToken,
        highlightBackground: BSTextColorToken,
        selectionBackground: BSTextColorToken
    ) {
        self.primaryText = primaryText
        self.secondaryText = secondaryText
        self.link = link
        self.highlightBackground = highlightBackground
        self.selectionBackground = selectionBackground
    }

    public static let lightDefault = BSTextColorPalette(
        primaryText: .rgba(r: 0, g: 0, b: 0, a: 1),
        secondaryText: .rgba(r: 0.235, g: 0.235, b: 0.263, a: 0.6),
        link: .rgba(r: 0, g: 0.478, b: 1, a: 1),
        highlightBackground: .rgba(r: 0, g: 0.478, b: 1, a: 0.12),
        selectionBackground: .rgba(r: 0, g: 0.478, b: 1, a: 0.2)
    )

    public static let darkDefault = BSTextColorPalette(
        primaryText: .rgba(r: 1, g: 1, b: 1, a: 1),
        secondaryText: .rgba(r: 0.922, g: 0.922, b: 0.961, a: 0.6),
        link: .rgba(r: 0.039, g: 0.518, b: 1, a: 1),
        highlightBackground: .rgba(r: 0.039, g: 0.518, b: 1, a: 0.22),
        selectionBackground: .rgba(r: 0.039, g: 0.518, b: 1, a: 0.3)
    )
}

/// Platform-independent font descriptor constructible into a CoreText `CTFont` without UIKit.
public struct BSTextFontDescriptor: Codable, Hashable, Sendable {
    public struct Traits: OptionSet, Codable, Hashable, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        public static let bold = Traits(rawValue: 1 << 0)
        public static let italic = Traits(rawValue: 1 << 1)
        public static let monospace = Traits(rawValue: 1 << 2)
    }

    public let postScriptName: String
    public let size: CGFloat
    public let weight: CGFloat
    public let traits: Traits

    public init(
        postScriptName: String,
        size: CGFloat,
        weight: CGFloat = 0,
        traits: Traits = []
    ) {
        self.postScriptName = postScriptName
        self.size = max(size, 0.1)
        self.weight = weight
        self.traits = traits
    }

    /// Creates a `CTFont` matching this descriptor and applying symbolic traits when available.
    public func makeCTFont() -> CTFont {
        var font = CTFontCreateWithName(postScriptName as CFString, size, nil)
        var ctTraits: CTFontSymbolicTraits = []
        if traits.contains(.bold) {
            ctTraits.insert(.boldTrait)
        }
        if traits.contains(.italic) {
            ctTraits.insert(.italicTrait)
        }
        if traits.contains(.monospace) {
            ctTraits.insert(.monoSpaceTrait)
        }
        if !ctTraits.isEmpty,
           let modified = CTFontCreateCopyWithSymbolicTraits(font, size, nil, ctTraits, ctTraits) {
            font = modified
        }
        return font
    }

    public static func system(size: CGFloat, traits: Traits = []) -> BSTextFontDescriptor {
        let base = CTFontCreateUIFontForLanguage(.system, max(size, 0.1), nil)
        let name = base.map { CTFontCopyPostScriptName($0) as String } ?? "Helvetica"
        return BSTextFontDescriptor(postScriptName: name, size: size, traits: traits)
    }
}

/// Platform-independent edge insets value type.
public struct BSTextEdgeInsets: Codable, Hashable, Sendable {
    public var top: CGFloat
    public var left: CGFloat
    public var bottom: CGFloat
    public var right: CGFloat

    public init(top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0) {
        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }

    public static let zero = BSTextEdgeInsets()

    public var inverted: BSTextEdgeInsets {
        return BSTextEdgeInsets(top: -top, left: -left, bottom: -bottom, right: -right)
    }

    public var rotatedVertical: BSTextEdgeInsets {
        return BSTextEdgeInsets(top: left, left: bottom, bottom: right, right: top)
    }
}

/// Platform-independent content fit mode aligned numerically with `UIView.ContentMode` (0...12).
public enum BSTextContentFitMode: Int, Codable, Hashable, Sendable {
    case scaleToFill = 0
    case scaleAspectFit = 1
    case scaleAspectFill = 2
    case redraw = 3
    case center = 4
    case top = 5
    case bottom = 6
    case left = 7
    case right = 8
    case topLeft = 9
    case topRight = 10
    case bottomLeft = 11
    case bottomRight = 12
}

public typealias BSEdgeInsets = BSTextEdgeInsets
public typealias BSContentMode = BSTextContentFitMode

/// Thin Sendable wrapper around an immutable CoreText `CTLine` handle (approved CoreText exception).
public final class BSImmutableCTLine: @unchecked Sendable {
    public let ctLine: CTLine

    public init(_ ctLine: CTLine) {
        self.ctLine = ctLine
    }
}
