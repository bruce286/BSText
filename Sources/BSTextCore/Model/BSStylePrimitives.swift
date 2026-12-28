//
//  BSStylePrimitives.swift
//  BSTextCore
//
//  Pure value-type color, font, and paragraph primitives (zero UIKit dependency).
//

import Foundation
import CoreText
import CoreGraphics

// MARK: - Color

/// Serializable light/dark sRGBA color with optional semantic token.
public struct BSColorValue: Codable, Hashable, Sendable {
    public struct RGBA: Codable, Hashable, Sendable {
        public var r: Double
        public var g: Double
        public var b: Double
        public var a: Double

        public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
            self.r = r
            self.g = g
            self.b = b
            self.a = a
        }
    }

    public var light: RGBA
    public var dark: RGBA?
    public var semanticToken: String?

    public init(light: RGBA, dark: RGBA? = nil, semanticToken: String? = nil) {
        self.light = light
        self.dark = dark
        self.semanticToken = semanticToken
    }

    public static func srgb(r: Double, g: Double, b: Double, a: Double = 1.0) -> BSColorValue {
        return BSColorValue(light: RGBA(r: r, g: g, b: b, a: a))
    }

    public static let black = BSColorValue.srgb(r: 0, g: 0, b: 0, a: 1)
    public static let white = BSColorValue.srgb(r: 1, g: 1, b: 1, a: 1)
    public static let clear = BSColorValue.srgb(r: 0, g: 0, b: 0, a: 0)

    /// Converts any `CGColor` into sRGBA using CoreGraphics only.
    public init(cgColor: CGColor) {
        let targetSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let converted = cgColor.converted(to: targetSpace, intent: .defaultIntent, options: nil) ?? cgColor
        let comps = converted.components ?? []
        let alpha = Double(converted.alpha)
        let rgba: RGBA
        if comps.count >= 3 {
            rgba = RGBA(r: Double(comps[0]), g: Double(comps[1]), b: Double(comps[2]), a: alpha)
        } else if comps.count >= 1 {
            let gray = Double(comps[0])
            rgba = RGBA(r: gray, g: gray, b: gray, a: alpha)
        } else {
            rgba = RGBA(r: 0, g: 0, b: 0, a: alpha)
        }
        self.init(light: rgba)
    }

    /// Resolves this color value to a `CGColor` for the given rendering context.
    public func resolveCGColor(in context: BSTextRenderContext = .default) -> CGColor {
        let target = (context.colorScheme == .dark ? (dark ?? light) : light)
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        var components: [CGFloat] = [CGFloat(target.r), CGFloat(target.g), CGFloat(target.b), CGFloat(target.a)]
        return CGColor(colorSpace: space, components: &components) ?? CGColor(gray: 0, alpha: CGFloat(target.a))
    }

    /// Converts this value into a `BSTextColorToken` for layout/render pipelines.
    public func toColorToken() -> BSTextColorToken {
        if let dark = dark {
            let lightRef = light
            let darkRef = dark
            let tokenPrefix = semanticToken ?? "srgb"
            let id = "\(tokenPrefix):\(lightRef.r),\(lightRef.g),\(lightRef.b),\(lightRef.a)|\(darkRef.r),\(darkRef.g),\(darkRef.b),\(darkRef.a)"
            return .dynamic(id: id) { context in
                let chosen = context.colorScheme == .dark ? darkRef : lightRef
                let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
                var comps: [CGFloat] = [CGFloat(chosen.r), CGFloat(chosen.g), CGFloat(chosen.b), CGFloat(chosen.a)]
                return CGColor(colorSpace: space, components: &comps) ?? CGColor(gray: 0, alpha: CGFloat(chosen.a))
            }
        }
        return .rgba(r: CGFloat(light.r), g: CGFloat(light.g), b: CGFloat(light.b), a: CGFloat(light.a))
    }
}

// MARK: - Font

/// Serializable font specification convertible to CoreText `CTFont` without UIKit.
public struct BSFontSpec: Codable, Hashable, Sendable {
    public var family: String?
    public var postScriptName: String?
    public var size: Double
    public var weight: Double?
    public var traits: BSTextFontDescriptor.Traits
    public var textStyle: String?

    public init(
        family: String? = nil,
        postScriptName: String? = nil,
        size: Double,
        weight: Double? = nil,
        traits: BSTextFontDescriptor.Traits = [],
        textStyle: String? = nil
    ) {
        self.family = family
        self.postScriptName = postScriptName
        self.size = size
        self.weight = weight
        self.traits = traits
        self.textStyle = textStyle
    }

    public init(ctFont: CTFont) {
        let psName = CTFontCopyPostScriptName(ctFont) as String
        let famName = CTFontCopyFamilyName(ctFont) as String
        let pointSize = Double(CTFontGetSize(ctFont))
        let symbolic = CTFontGetSymbolicTraits(ctFont)
        var parsedTraits: BSTextFontDescriptor.Traits = []
        if symbolic.contains(.boldTrait) { parsedTraits.insert(.bold) }
        if symbolic.contains(.italicTrait) { parsedTraits.insert(.italic) }
        if symbolic.contains(.monoSpaceTrait) { parsedTraits.insert(.monospace) }
        let ctTraitsDict = CTFontCopyTraits(ctFont) as NSDictionary
        let weightValue = (ctTraitsDict[kCTFontWeightTrait as String] as? NSNumber)?.doubleValue
        self.init(
            family: famName,
            postScriptName: psName,
            size: pointSize,
            weight: weightValue,
            traits: parsedTraits,
            textStyle: nil
        )
    }

    public func toFontDescriptor() -> BSTextFontDescriptor {
        let resolvedName: String
        if let ps = postScriptName, !ps.isEmpty {
            resolvedName = ps
        } else if let fam = family, !fam.isEmpty {
            resolvedName = fam
        } else {
            let system = BSTextFontDescriptor.system(size: CGFloat(max(size, 0.1)), traits: traits)
            return BSTextFontDescriptor(
                postScriptName: system.postScriptName,
                size: CGFloat(max(size, 0.1)),
                weight: CGFloat(weight ?? 0),
                traits: traits
            )
        }
        return BSTextFontDescriptor(
            postScriptName: resolvedName,
            size: CGFloat(max(size, 0.1)),
            weight: CGFloat(weight ?? 0),
            traits: traits
        )
    }

    public func makeCTFont() -> CTFont {
        return toFontDescriptor().makeCTFont()
    }
}

// MARK: - Paragraph

public enum BSTextAlignment: String, Codable, Hashable, Sendable {
    case left
    case center
    case right
    case justified
    case natural

    fileprivate var ctAlignment: CTTextAlignment {
        switch self {
        case .left: return .left
        case .center: return .center
        case .right: return .right
        case .justified: return .justified
        case .natural: return .natural
        }
    }

    fileprivate init(_ ct: CTTextAlignment) {
        switch ct {
        case .left: self = .left
        case .center: self = .center
        case .right: self = .right
        case .justified: self = .justified
        case .natural: self = .natural
        @unknown default: self = .natural
        }
    }
}

public enum BSLineBreakMode: String, Codable, Hashable, Sendable {
    case wordWrapping
    case charWrapping
    case clipping
    case truncatingHead
    case truncatingTail
    case truncatingMiddle

    fileprivate var ctLineBreakMode: CTLineBreakMode {
        switch self {
        case .wordWrapping: return .byWordWrapping
        case .charWrapping: return .byCharWrapping
        case .clipping: return .byClipping
        case .truncatingHead: return .byTruncatingHead
        case .truncatingTail: return .byTruncatingTail
        case .truncatingMiddle: return .byTruncatingMiddle
        }
    }

    fileprivate init(_ ct: CTLineBreakMode) {
        switch ct {
        case .byWordWrapping: self = .wordWrapping
        case .byCharWrapping: self = .charWrapping
        case .byClipping: self = .clipping
        case .byTruncatingHead: self = .truncatingHead
        case .byTruncatingTail: self = .truncatingTail
        case .byTruncatingMiddle: self = .truncatingMiddle
        @unknown default: self = .wordWrapping
        }
    }
}

public enum BSWritingDirection: String, Codable, Hashable, Sendable {
    case natural
    case leftToRight
    case rightToLeft

    fileprivate var ctWritingDirection: CTWritingDirection {
        switch self {
        case .natural: return .natural
        case .leftToRight: return .leftToRight
        case .rightToLeft: return .rightToLeft
        }
    }

    fileprivate init(_ ct: CTWritingDirection) {
        switch ct {
        case .natural: self = .natural
        case .leftToRight: self = .leftToRight
        case .rightToLeft: self = .rightToLeft
        @unknown default: self = .natural
        }
    }
}

public struct BSTextTabSpec: Codable, Hashable, Sendable {
    public var alignment: BSTextAlignment
    public var location: Double

    public init(alignment: BSTextAlignment = .left, location: Double) {
        self.alignment = alignment
        self.location = location
    }
}

/// Platform-independent paragraph specification convertible to/from `CTParagraphStyle`.
public struct BSParagraphSpec: Codable, Hashable, Sendable {
    public var alignment: BSTextAlignment
    public var lineBreakMode: BSLineBreakMode
    public var lineSpacing: Double
    public var paragraphSpacing: Double
    public var paragraphSpacingBefore: Double
    public var firstLineHeadIndent: Double
    public var headIndent: Double
    public var tailIndent: Double
    public var minimumLineHeight: Double
    public var maximumLineHeight: Double
    public var lineHeightMultiple: Double
    public var baseWritingDirection: BSWritingDirection
    public var hyphenationFactor: Float
    public var defaultTabInterval: Double
    public var tabStops: [BSTextTabSpec]?

    public init(
        alignment: BSTextAlignment = .natural,
        lineBreakMode: BSLineBreakMode = .wordWrapping,
        lineSpacing: Double = 0,
        paragraphSpacing: Double = 0,
        paragraphSpacingBefore: Double = 0,
        firstLineHeadIndent: Double = 0,
        headIndent: Double = 0,
        tailIndent: Double = 0,
        minimumLineHeight: Double = 0,
        maximumLineHeight: Double = 0,
        lineHeightMultiple: Double = 0,
        baseWritingDirection: BSWritingDirection = .natural,
        hyphenationFactor: Float = 0,
        defaultTabInterval: Double = 0,
        tabStops: [BSTextTabSpec]? = nil
    ) {
        self.alignment = alignment
        self.lineBreakMode = lineBreakMode
        self.lineSpacing = lineSpacing
        self.paragraphSpacing = paragraphSpacing
        self.paragraphSpacingBefore = paragraphSpacingBefore
        self.firstLineHeadIndent = firstLineHeadIndent
        self.headIndent = headIndent
        self.tailIndent = tailIndent
        self.minimumLineHeight = minimumLineHeight
        self.maximumLineHeight = maximumLineHeight
        self.lineHeightMultiple = lineHeightMultiple
        self.baseWritingDirection = baseWritingDirection
        self.hyphenationFactor = hyphenationFactor
        self.defaultTabInterval = defaultTabInterval
        self.tabStops = tabStops
    }

    private enum CodingKeys: String, CodingKey {
        case alignment, lineBreakMode, lineSpacing, paragraphSpacing, paragraphSpacingBefore
        case firstLineHeadIndent, headIndent, tailIndent
        case minimumLineHeight, maximumLineHeight, lineHeightMultiple
        case baseWritingDirection, hyphenationFactor, defaultTabInterval, tabStops
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.alignment = try c.decodeIfPresent(BSTextAlignment.self, forKey: .alignment) ?? .natural
        self.lineBreakMode = try c.decodeIfPresent(BSLineBreakMode.self, forKey: .lineBreakMode) ?? .wordWrapping
        self.lineSpacing = try c.decodeIfPresent(Double.self, forKey: .lineSpacing) ?? 0
        self.paragraphSpacing = try c.decodeIfPresent(Double.self, forKey: .paragraphSpacing) ?? 0
        self.paragraphSpacingBefore = try c.decodeIfPresent(Double.self, forKey: .paragraphSpacingBefore) ?? 0
        self.firstLineHeadIndent = try c.decodeIfPresent(Double.self, forKey: .firstLineHeadIndent) ?? 0
        self.headIndent = try c.decodeIfPresent(Double.self, forKey: .headIndent) ?? 0
        self.tailIndent = try c.decodeIfPresent(Double.self, forKey: .tailIndent) ?? 0
        self.minimumLineHeight = try c.decodeIfPresent(Double.self, forKey: .minimumLineHeight) ?? 0
        self.maximumLineHeight = try c.decodeIfPresent(Double.self, forKey: .maximumLineHeight) ?? 0
        self.lineHeightMultiple = try c.decodeIfPresent(Double.self, forKey: .lineHeightMultiple) ?? 0
        self.baseWritingDirection = try c.decodeIfPresent(BSWritingDirection.self, forKey: .baseWritingDirection) ?? .natural
        self.hyphenationFactor = try c.decodeIfPresent(Float.self, forKey: .hyphenationFactor) ?? 0
        self.defaultTabInterval = try c.decodeIfPresent(Double.self, forKey: .defaultTabInterval) ?? 0
        self.tabStops = try c.decodeIfPresent([BSTextTabSpec].self, forKey: .tabStops)
    }

    public init(ctParagraphStyle ctStyle: CTParagraphStyle) {
        self.init()
        var alignmentVal: CTTextAlignment = .natural
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .alignment, MemoryLayout<CTTextAlignment>.size, &alignmentVal) {
            self.alignment = BSTextAlignment(alignmentVal)
        }
        var lineBreakVal: CTLineBreakMode = .byWordWrapping
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .lineBreakMode, MemoryLayout<CTLineBreakMode>.size, &lineBreakVal) {
            self.lineBreakMode = BSLineBreakMode(lineBreakVal)
        }
        var lineSpacingVal: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .lineSpacingAdjustment, MemoryLayout<CGFloat>.size, &lineSpacingVal) {
            self.lineSpacing = Double(lineSpacingVal)
        }
        var paragraphSpacingVal: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .paragraphSpacing, MemoryLayout<CGFloat>.size, &paragraphSpacingVal) {
            self.paragraphSpacing = Double(paragraphSpacingVal)
        }
        var paragraphSpacingBeforeVal: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .paragraphSpacingBefore, MemoryLayout<CGFloat>.size, &paragraphSpacingBeforeVal) {
            self.paragraphSpacingBefore = Double(paragraphSpacingBeforeVal)
        }
        var firstIndentVal: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .firstLineHeadIndent, MemoryLayout<CGFloat>.size, &firstIndentVal) {
            self.firstLineHeadIndent = Double(firstIndentVal)
        }
        var headIndentVal: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .headIndent, MemoryLayout<CGFloat>.size, &headIndentVal) {
            self.headIndent = Double(headIndentVal)
        }
        var tailIndentVal: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .tailIndent, MemoryLayout<CGFloat>.size, &tailIndentVal) {
            self.tailIndent = Double(tailIndentVal)
        }
        var minHeightVal: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .minimumLineHeight, MemoryLayout<CGFloat>.size, &minHeightVal) {
            self.minimumLineHeight = Double(minHeightVal)
        }
        var maxHeightVal: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .maximumLineHeight, MemoryLayout<CGFloat>.size, &maxHeightVal) {
            self.maximumLineHeight = Double(maxHeightVal)
        }
        var lineHeightMultipleVal: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .lineHeightMultiple, MemoryLayout<CGFloat>.size, &lineHeightMultipleVal) {
            self.lineHeightMultiple = Double(lineHeightMultipleVal)
        }
        var writingDirVal: CTWritingDirection = .natural
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .baseWritingDirection, MemoryLayout<CTWritingDirection>.size, &writingDirVal) {
            self.baseWritingDirection = BSWritingDirection(writingDirVal)
        }
        // Note: CoreText's CTParagraphStyleSpecifier does not expose `hyphenationFactor`.
        var defaultTabVal: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .defaultTabInterval, MemoryLayout<CGFloat>.size, &defaultTabVal) {
            self.defaultTabInterval = Double(defaultTabVal)
        }
        var rawTabs: Unmanaged<CFArray>?
        if CTParagraphStyleGetValueForSpecifier(ctStyle, .tabStops, MemoryLayout<Unmanaged<CFArray>?>.size, &rawTabs),
           let tabArray = rawTabs?.takeUnretainedValue() as? [Any] {
            var specs: [BSTextTabSpec] = []
            for item in tabArray {
                let cfItem = item as CFTypeRef
                guard CFGetTypeID(cfItem) == CTTextTabGetTypeID() else { continue }
                let ctTab = cfItem as! CTTextTab
                specs.append(BSTextTabSpec(
                    alignment: BSTextAlignment(CTTextTabGetAlignment(ctTab)),
                    location: Double(CTTextTabGetLocation(ctTab))
                ))
            }
            if !specs.isEmpty {
                self.tabStops = specs
            }
        }
    }

    /// Creates a `CTParagraphStyle` mirroring this spec. Note: CoreText omits `hyphenationFactor`.
    public func makeCTParagraphStyle() -> CTParagraphStyle {
        var align = alignment.ctAlignment
        var lineBreak = lineBreakMode.ctLineBreakMode
        var lineSpace = CGFloat(lineSpacing)
        var paraSpace = CGFloat(paragraphSpacing)
        var paraSpaceBefore = CGFloat(paragraphSpacingBefore)
        var firstIndent = CGFloat(firstLineHeadIndent)
        var headInd = CGFloat(headIndent)
        var tailInd = CGFloat(tailIndent)
        var minHeight = CGFloat(minimumLineHeight)
        var maxHeight = CGFloat(maximumLineHeight)
        var heightMult = CGFloat(lineHeightMultiple)
        var writingDir = baseWritingDirection.ctWritingDirection
        var defaultTab = CGFloat(defaultTabInterval)

        let ctTabs: [CTTextTab] = (tabStops ?? []).map { tab in
            CTTextTabCreate(tab.alignment.ctAlignment, tab.location, nil)
        }
        var cfTabs: CFArray = ctTabs as CFArray
        let includeTabs = tabStops != nil && !ctTabs.isEmpty

        return withUnsafePointer(to: &align) { pAlign in
        withUnsafePointer(to: &lineBreak) { pBreak in
        withUnsafePointer(to: &lineSpace) { pLineSpace in
        withUnsafePointer(to: &paraSpace) { pParaSpace in
        withUnsafePointer(to: &paraSpaceBefore) { pParaBefore in
        withUnsafePointer(to: &firstIndent) { pFirstIndent in
        withUnsafePointer(to: &headInd) { pHeadIndent in
        withUnsafePointer(to: &tailInd) { pTailIndent in
        withUnsafePointer(to: &minHeight) { pMinHeight in
        withUnsafePointer(to: &maxHeight) { pMaxHeight in
        withUnsafePointer(to: &heightMult) { pHeightMult in
        withUnsafePointer(to: &writingDir) { pWritingDir in
        withUnsafePointer(to: &defaultTab) { pDefaultTab in
        withUnsafePointer(to: &cfTabs) { pTabs in
            var settings: [CTParagraphStyleSetting] = [
                CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: pAlign),
                CTParagraphStyleSetting(spec: .lineBreakMode, valueSize: MemoryLayout<CTLineBreakMode>.size, value: pBreak),
                CTParagraphStyleSetting(spec: .lineSpacingAdjustment, valueSize: MemoryLayout<CGFloat>.size, value: pLineSpace),
                CTParagraphStyleSetting(spec: .paragraphSpacing, valueSize: MemoryLayout<CGFloat>.size, value: pParaSpace),
                CTParagraphStyleSetting(spec: .paragraphSpacingBefore, valueSize: MemoryLayout<CGFloat>.size, value: pParaBefore),
                CTParagraphStyleSetting(spec: .firstLineHeadIndent, valueSize: MemoryLayout<CGFloat>.size, value: pFirstIndent),
                CTParagraphStyleSetting(spec: .headIndent, valueSize: MemoryLayout<CGFloat>.size, value: pHeadIndent),
                CTParagraphStyleSetting(spec: .tailIndent, valueSize: MemoryLayout<CGFloat>.size, value: pTailIndent),
                CTParagraphStyleSetting(spec: .minimumLineHeight, valueSize: MemoryLayout<CGFloat>.size, value: pMinHeight),
                CTParagraphStyleSetting(spec: .maximumLineHeight, valueSize: MemoryLayout<CGFloat>.size, value: pMaxHeight),
                CTParagraphStyleSetting(spec: .lineHeightMultiple, valueSize: MemoryLayout<CGFloat>.size, value: pHeightMult),
                CTParagraphStyleSetting(spec: .baseWritingDirection, valueSize: MemoryLayout<CTWritingDirection>.size, value: pWritingDir),
                CTParagraphStyleSetting(spec: .defaultTabInterval, valueSize: MemoryLayout<CGFloat>.size, value: pDefaultTab),
            ]
            if includeTabs {
                settings.append(CTParagraphStyleSetting(spec: .tabStops, valueSize: MemoryLayout<CFArray>.size, value: pTabs))
            }
            return CTParagraphStyleCreate(settings, settings.count)
        }}}}}}}}}}}}}}
    }
}
