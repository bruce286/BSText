//
//  BSTextDocumentUIKitBridge.swift
//  BSTextRender
//
//  Bidirectional UIKit <-> BSTextCore value-model bridges and zero-leak BSTextDocument conversion.
//

import BSTextCore
import UIKit
import CoreText

package extension NSAttributedString.Key {
    /// Pure value-type `BSAttachmentSpec` metadata stored alongside a `CTRunDelegate` placeholder.
    static let bsAttachmentSpec = NSAttributedString.Key("BSTextAttachmentSpec")
    /// Pure value-type `BSHighlightSpec` metadata paired with a closure-free visual `TextHighlight`.
    static let bsHighlightSpec = NSAttributedString.Key("BSTextHighlightSpec")
}

// MARK: - Semantic Color Tokens

private let bsSemanticColorMap: [(token: String, color: UIColor)] = [
    ("label", .label),
    ("secondaryLabel", .secondaryLabel),
    ("tertiaryLabel", .tertiaryLabel),
    ("systemBlue", .systemBlue),
    ("link", .link),
    ("systemRed", .systemRed),
    ("systemGreen", .systemGreen),
    ("systemGray", .systemGray)
]

private func bsSemanticColor(for token: String) -> UIColor? {
    for entry in bsSemanticColorMap where entry.token == token {
        return entry.color
    }
    return nil
}

private func bsSemanticToken(for color: UIColor) -> String? {
    for entry in bsSemanticColorMap where color === entry.color {
        return entry.token
    }
    return nil
}

// MARK: - BSColorValue <-> UIColor

public extension BSColorValue {
    /// Converts a `UIColor` into a serializable light/dark sRGBA `BSColorValue`.
    init(uiColor: UIColor) {
        let lightTraits = UITraitCollection(userInterfaceStyle: .light)
        let darkTraits = UITraitCollection(userInterfaceStyle: .dark)
        let lightColor = uiColor.resolvedColor(with: lightTraits)
        let darkColor = uiColor.resolvedColor(with: darkTraits)

        var lr: CGFloat = 0, lg: CGFloat = 0, lb: CGFloat = 0, la: CGFloat = 0
        if !lightColor.getRed(&lr, green: &lg, blue: &lb, alpha: &la) {
            let fallback = BSColorValue(cgColor: lightColor.cgColor).light
            lr = CGFloat(fallback.r); lg = CGFloat(fallback.g); lb = CGFloat(fallback.b); la = CGFloat(fallback.a)
        }
        var dr: CGFloat = 0, dg: CGFloat = 0, db: CGFloat = 0, da: CGFloat = 0
        if !darkColor.getRed(&dr, green: &dg, blue: &db, alpha: &da) {
            let fallback = BSColorValue(cgColor: darkColor.cgColor).light
            dr = CGFloat(fallback.r); dg = CGFloat(fallback.g); db = CGFloat(fallback.b); da = CGFloat(fallback.a)
        }

        let lightRGBA = RGBA(r: Double(lr), g: Double(lg), b: Double(lb), a: Double(la))
        let isDynamic = lr != dr || lg != dg || lb != db || la != da
        let darkRGBA = isDynamic ? RGBA(r: Double(dr), g: Double(dg), b: Double(db), a: Double(da)) : nil
        self.init(light: lightRGBA, dark: darkRGBA, semanticToken: bsSemanticToken(for: uiColor))
    }

    /// Converts this `BSColorValue` into a dynamic or static `UIColor`.
    func toUIColor() -> UIColor {
        if let token = semanticToken, let systemColor = bsSemanticColor(for: token) {
            return systemColor
        }
        if let dark = dark {
            let lightRef = light
            let darkRef = dark
            return UIColor { traits in
                let c = traits.userInterfaceStyle == .dark ? darkRef : lightRef
                return UIColor(red: CGFloat(c.r), green: CGFloat(c.g), blue: CGFloat(c.b), alpha: CGFloat(c.a))
            }
        }
        return UIColor(red: CGFloat(light.r), green: CGFloat(light.g), blue: CGFloat(light.b), alpha: CGFloat(light.a))
    }
}

// MARK: - BSFontSpec <-> UIFont

public extension BSFontSpec {
    init(uiFont: UIFont) {
        let descriptor = uiFont.fontDescriptor
        let symbolic = descriptor.symbolicTraits
        var parsedTraits: BSTextFontDescriptor.Traits = []
        if symbolic.contains(.traitBold) { parsedTraits.insert(.bold) }
        if symbolic.contains(.traitItalic) { parsedTraits.insert(.italic) }
        if symbolic.contains(.traitMonoSpace) { parsedTraits.insert(.monospace) }
        let traitsDict = descriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
        let weightValue = (traitsDict?[.weight] as? NSNumber)?.doubleValue
        let textStyleValue = (descriptor.object(forKey: .textStyle) as? UIFont.TextStyle)?.rawValue
        self.init(
            family: uiFont.familyName,
            postScriptName: uiFont.fontName,
            size: Double(uiFont.pointSize),
            weight: weightValue,
            traits: parsedTraits,
            textStyle: textStyleValue
        )
    }

    func toUIFont(compatibleWith traitCollection: UITraitCollection? = nil) -> UIFont {
        let pointSize = CGFloat(max(size, 0.1))
        if let styleRaw = textStyle, !styleRaw.isEmpty {
            let style = UIFont.TextStyle(rawValue: styleRaw)
            let preferred = UIFont.preferredFont(forTextStyle: style, compatibleWith: traitCollection)
            var symbolic: UIFontDescriptor.SymbolicTraits = []
            if traits.contains(.bold) { symbolic.insert(.traitBold) }
            if traits.contains(.italic) { symbolic.insert(.traitItalic) }
            if !symbolic.isEmpty, let styled = preferred.fontDescriptor.withSymbolicTraits(symbolic) {
                return UIFont(descriptor: styled, size: preferred.pointSize)
            }
            return preferred
        }
        if let ps = postScriptName, !ps.isEmpty, let font = UIFont(name: ps, size: pointSize) {
            return font
        }
        if let fam = family, !fam.isEmpty {
            var fontAttrs: [UIFontDescriptor.AttributeName: Any] = [.family: fam]
            if let weight = weight {
                fontAttrs[.traits] = [UIFontDescriptor.TraitKey.weight: CGFloat(weight)]
            }
            var desc = UIFontDescriptor(fontAttributes: fontAttrs)
            var symbolic: UIFontDescriptor.SymbolicTraits = []
            if traits.contains(.bold) { symbolic.insert(.traitBold) }
            if traits.contains(.italic) { symbolic.insert(.traitItalic) }
            if traits.contains(.monospace) { symbolic.insert(.traitMonoSpace) }
            if !symbolic.isEmpty, let updated = desc.withSymbolicTraits(symbolic) {
                desc = updated
            }
            return UIFont(descriptor: desc, size: pointSize)
        }
        let uiWeight: UIFont.Weight = weight.map { UIFont.Weight(rawValue: CGFloat($0)) } ?? (traits.contains(.bold) ? .bold : .regular)
        let base = traits.contains(.monospace)
            ? UIFont.monospacedSystemFont(ofSize: pointSize, weight: uiWeight)
            : UIFont.systemFont(ofSize: pointSize, weight: uiWeight)
        if traits.contains(.italic),
           let italicDesc = base.fontDescriptor.withSymbolicTraits(base.fontDescriptor.symbolicTraits.union(.traitItalic)) {
            return UIFont(descriptor: italicDesc, size: pointSize)
        }
        return base
    }
}

// MARK: - BSParagraphSpec <-> NSParagraphStyle

private func bsTextAlignment(from ns: NSTextAlignment) -> BSTextAlignment {
    switch ns {
    case .left: return .left
    case .center: return .center
    case .right: return .right
    case .justified: return .justified
    case .natural: return .natural
    @unknown default: return .natural
    }
}

private func nsTextAlignment(from bs: BSTextAlignment) -> NSTextAlignment {
    switch bs {
    case .left: return .left
    case .center: return .center
    case .right: return .right
    case .justified: return .justified
    case .natural: return .natural
    }
}

private func bsLineBreakMode(from ns: NSLineBreakMode) -> BSLineBreakMode {
    switch ns {
    case .byWordWrapping: return .wordWrapping
    case .byCharWrapping: return .charWrapping
    case .byClipping: return .clipping
    case .byTruncatingHead: return .truncatingHead
    case .byTruncatingTail: return .truncatingTail
    case .byTruncatingMiddle: return .truncatingMiddle
    @unknown default: return .wordWrapping
    }
}

private func nsLineBreakMode(from bs: BSLineBreakMode) -> NSLineBreakMode {
    switch bs {
    case .wordWrapping: return .byWordWrapping
    case .charWrapping: return .byCharWrapping
    case .clipping: return .byClipping
    case .truncatingHead: return .byTruncatingHead
    case .truncatingTail: return .byTruncatingTail
    case .truncatingMiddle: return .byTruncatingMiddle
    }
}

private func bsWritingDirection(from ns: NSWritingDirection) -> BSWritingDirection {
    switch ns {
    case .natural: return .natural
    case .leftToRight: return .leftToRight
    case .rightToLeft: return .rightToLeft
    @unknown default: return .natural
    }
}

private func nsWritingDirection(from bs: BSWritingDirection) -> NSWritingDirection {
    switch bs {
    case .natural: return .natural
    case .leftToRight: return .leftToRight
    case .rightToLeft: return .rightToLeft
    }
}

public extension BSParagraphSpec {
    init(nsParagraphStyle style: NSParagraphStyle) {
        let tabs: [BSTextTabSpec]? = style.tabStops.isEmpty ? nil : style.tabStops.map {
            BSTextTabSpec(alignment: bsTextAlignment(from: $0.alignment), location: Double($0.location))
        }
        self.init(
            alignment: bsTextAlignment(from: style.alignment),
            lineBreakMode: bsLineBreakMode(from: style.lineBreakMode),
            lineSpacing: Double(style.lineSpacing),
            paragraphSpacing: Double(style.paragraphSpacing),
            paragraphSpacingBefore: Double(style.paragraphSpacingBefore),
            firstLineHeadIndent: Double(style.firstLineHeadIndent),
            headIndent: Double(style.headIndent),
            tailIndent: Double(style.tailIndent),
            minimumLineHeight: Double(style.minimumLineHeight),
            maximumLineHeight: Double(style.maximumLineHeight),
            lineHeightMultiple: Double(style.lineHeightMultiple),
            baseWritingDirection: bsWritingDirection(from: style.baseWritingDirection),
            hyphenationFactor: style.hyphenationFactor,
            defaultTabInterval: Double(style.defaultTabInterval),
            tabStops: tabs
        )
    }

    func toNSParagraphStyle() -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.alignment = nsTextAlignment(from: alignment)
        style.lineBreakMode = nsLineBreakMode(from: lineBreakMode)
        style.lineSpacing = CGFloat(lineSpacing)
        style.paragraphSpacing = CGFloat(paragraphSpacing)
        style.paragraphSpacingBefore = CGFloat(paragraphSpacingBefore)
        style.firstLineHeadIndent = CGFloat(firstLineHeadIndent)
        style.headIndent = CGFloat(headIndent)
        style.tailIndent = CGFloat(tailIndent)
        style.minimumLineHeight = CGFloat(minimumLineHeight)
        style.maximumLineHeight = CGFloat(maximumLineHeight)
        style.lineHeightMultiple = CGFloat(lineHeightMultiple)
        style.baseWritingDirection = nsWritingDirection(from: baseWritingDirection)
        style.hyphenationFactor = hyphenationFactor
        style.defaultTabInterval = CGFloat(defaultTabInterval)
        if let tabStops = tabStops {
            style.tabStops = tabStops.map {
                NSTextTab(textAlignment: nsTextAlignment(from: $0.alignment), location: CGFloat($0.location))
            }
        }
        return style
    }
}

// MARK: - BSShadowStyle <-> TextShadow / NSShadow

public extension BSShadowStyle {
    init(textShadow shadow: TextShadow) {
        var visited = Set<ObjectIdentifier>([ObjectIdentifier(shadow)])
        var children: [BSShadowStyle] = []
        var cursor = shadow.subShadow
        while let node = cursor, visited.insert(ObjectIdentifier(node)).inserted {
            children.append(BSShadowStyle(
                color: node.color.map { BSColorValue(uiColor: $0) },
                offset: BSSize(node.offset),
                radius: Double(node.radius),
                blendMode: BSBlendMode(node.blendMode),
                subShadows: []
            ))
            cursor = node.subShadow
        }
        self.init(
            color: shadow.color.map { BSColorValue(uiColor: $0) },
            offset: BSSize(shadow.offset),
            radius: Double(shadow.radius),
            blendMode: BSBlendMode(shadow.blendMode),
            subShadows: children
        )
    }

    init(nsShadow shadow: NSShadow) {
        let colorValue: BSColorValue?
        if let uiColor = shadow.shadowColor as? UIColor {
            colorValue = BSColorValue(uiColor: uiColor)
        } else if let raw = shadow.shadowColor, CFGetTypeID(raw as CFTypeRef) == CGColor.typeID {
            colorValue = BSColorValue(cgColor: raw as! CGColor)
        } else {
            colorValue = nil
        }
        self.init(
            color: colorValue,
            offset: BSSize(shadow.shadowOffset),
            radius: Double(shadow.shadowBlurRadius),
            blendMode: .normal,
            subShadows: []
        )
    }

    func toTextShadow() -> TextShadow {
        let root = TextShadow()
        root.color = color?.toUIColor()
        root.offset = offset.cgSize
        root.radius = CGFloat(radius)
        root.blendMode = blendMode.cgBlendMode
        var tail: TextShadow = root
        for child in subShadows {
            let next = child.toTextShadow()
            tail.subShadow = next
            while let deeper = tail.subShadow {
                tail = deeper
            }
        }
        return root
    }
}

// MARK: - BSDecorationStyle <-> TextDecoration

public extension BSDecorationStyle {
    init(textDecoration decoration: TextDecoration) {
        self.init(
            lineStyle: BSLineStyle(rawValue: decoration.styleRawValue),
            width: decoration.width.map { $0.doubleValue },
            color: decoration.color.map { BSColorValue(uiColor: $0) },
            shadow: decoration.shadow.map { BSShadowStyle(textShadow: $0) }
        )
    }

    func toTextDecoration() -> TextDecoration {
        let deco = TextDecoration()
        deco.styleRawValue = lineStyle.rawValue
        deco.width = width.map { NSNumber(value: $0) }
        deco.color = color?.toUIColor()
        deco.shadow = shadow?.toTextShadow()
        return deco
    }
}

// MARK: - BSBorderStyle <-> TextBorder

public extension BSBorderStyle {
    init(textBorder border: TextBorder) {
        self.init(
            lineStyle: BSLineStyle(rawValue: border.lineStyleRawValue),
            strokeWidth: Double(border.strokeWidth),
            strokeColor: border.strokeColor.map { BSColorValue(uiColor: $0) },
            fillColor: border.fillColor.map { BSColorValue(uiColor: $0) },
            cornerRadius: Double(border.cornerRadius),
            insets: border.insets.bs_edgeInsets,
            lineJoin: BSLineJoin(border.lineJoin),
            shadow: border.shadow.map { BSShadowStyle(textShadow: $0) }
        )
    }

    func toTextBorder() -> TextBorder {
        let border = TextBorder()
        border.lineStyleRawValue = lineStyle.rawValue
        border.strokeWidth = CGFloat(strokeWidth)
        border.strokeColor = strokeColor?.toUIColor()
        border.fillColor = fillColor?.toUIColor()
        border.cornerRadius = CGFloat(cornerRadius)
        border.insets = UIEdgeInsets(bsEdgeInsets: insets)
        border.lineJoin = lineJoin.cgLineJoin
        border.shadow = shadow?.toTextShadow()
        return border
    }
}

// MARK: - BSRubySpec <-> TextRubyAnnotation

public extension BSRubySpec {
    init(textRuby: TextRubyAnnotation) {
        if let ctRuby = textRuby.ctRubyAnnotation() {
            self.init(ctRuby: ctRuby)
        } else {
            self.init(
                alignment: .auto,
                overhang: .auto,
                sizeFactor: Double(textRuby.sizeFactor),
                textBefore: textRuby.textBefore,
                textAfter: textRuby.textAfter,
                textInterCharacter: textRuby.textInterCharacter,
                textInline: textRuby.textInline
            )
        }
    }

    func toTextRubyAnnotation() -> TextRubyAnnotation {
        if let ctRuby = makeCTRubyAnnotation() {
            return TextRubyAnnotation.ruby(with: ctRuby)
        }
        let one = TextRubyAnnotation()
        one.sizeFactor = CGFloat(sizeFactor)
        one.textBefore = textBefore
        one.textAfter = textAfter
        one.textInterCharacter = textInterCharacter
        one.textInline = textInline
        return one
    }
}

// MARK: - BSHighlightVisualStyle <-> TextHighlight (Visual-Only, Zero Closures)

private extension BSHighlightVisualStyle {
    init?(textHighlight highlight: TextHighlight) {
        let attrs = highlight.attributes
        let fg: BSColorValue? = {
            if let c = attrs[.foregroundColor] as? UIColor { return BSColorValue(uiColor: c) }
            if let raw = attrs[NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String)],
               CFGetTypeID(raw as CFTypeRef) == CGColor.typeID {
                return BSColorValue(cgColor: raw as! CGColor)
            }
            return nil
        }()
        let bg = (attrs[.backgroundColor] as? UIColor).map { BSColorValue(uiColor: $0) }
        let font: BSFontSpec? = {
            if let uiFont = attrs[.font] as? UIFont { return BSFontSpec(uiFont: uiFont) }
            if let raw = attrs[NSAttributedString.Key(rawValue: kCTFontAttributeName as String)],
               CFGetTypeID(raw as CFTypeRef) == CTFontGetTypeID() {
                return BSFontSpec(ctFont: raw as! CTFont)
            }
            return nil
        }()
        let underline = (attrs[.bsUnderline] as? TextDecoration).map { BSDecorationStyle(textDecoration: $0) }
        let strike = (attrs[.bsStrikethrough] as? TextDecoration).map { BSDecorationStyle(textDecoration: $0) }
        let border = (attrs[.bsBorder] as? TextBorder).map { BSBorderStyle(textBorder: $0) }
        let bgBorder = (attrs[.bsBackgroundBorder] as? TextBorder).map { BSBorderStyle(textBorder: $0) }
        let shadow = (attrs[.bsShadow] as? TextShadow).map { BSShadowStyle(textShadow: $0) }

        if fg == nil && bg == nil && font == nil && underline == nil && strike == nil && border == nil && bgBorder == nil && shadow == nil {
            return nil
        }
        self.init(
            foregroundColor: fg,
            backgroundColor: bg,
            font: font,
            underline: underline,
            strikethrough: strike,
            border: border,
            backgroundBorder: bgBorder,
            shadow: shadow
        )
    }

    func toVisualTextHighlight(accessibilityLabel: String?, traitCollection: UITraitCollection?) -> TextHighlight {
        let highlight = TextHighlight()
        highlight.tapAction = nil
        highlight.longPressAction = nil
        if let label = accessibilityLabel, !label.isEmpty {
            highlight.userInfo = ["accessibilityLabel": label] as NSDictionary
        }
        if let fg = foregroundColor {
            let uiColor = fg.toUIColor()
            highlight.color = uiColor
            if let traits = traitCollection {
                highlight.setTextAttribute(kCTForegroundColorAttributeName as String, value: uiColor.resolvedColor(with: traits).cgColor)
            }
        }
        if let bg = backgroundColor {
            highlight.setTextAttribute(NSAttributedString.Key.backgroundColor.rawValue, value: bg.toUIColor())
        }
        if let font = font {
            highlight.font = font.toUIFont(compatibleWith: traitCollection)
        }
        if let underline = underline {
            highlight.underline = underline.toTextDecoration()
        }
        if let strikethrough = strikethrough {
            highlight.strikethrough = strikethrough.toTextDecoration()
        }
        if let border = border {
            highlight.border = border.toTextBorder()
        }
        if let backgroundBorder = backgroundBorder {
            highlight.backgroundBorder = backgroundBorder.toTextBorder()
        }
        if let shadow = shadow {
            highlight.shadow = shadow.toTextShadow()
        }
        return highlight
    }
}

// MARK: - BSTextDocument <-> NSAttributedString

public extension BSTextDocument {
    /// Extracts a pure value-type `BSTextDocument` from an `NSAttributedString`.
    /// Never retains `UIView`, `CALayer`, or highlight closures.
    init(nsAttributedString source: NSAttributedString) {
        let plainText = source.string
        let fullRange = NSRange(location: 0, length: source.length)
        var runs = [BSTextDocumentRun]()
        var attachments = [BSAttachmentID: BSAttachmentSpec]()

        if fullRange.length > 0 {
            source.enumerateAttributes(in: fullRange, options: []) { rawAttrs, nsRange, _ in
                var attrs = BSTextAttributes()

                if let uiFont = rawAttrs[.font] as? UIFont {
                    attrs.font = BSFontSpec(uiFont: uiFont)
                } else if let rawFont = rawAttrs[NSAttributedString.Key(rawValue: kCTFontAttributeName as String)],
                          CFGetTypeID(rawFont as CFTypeRef) == CTFontGetTypeID() {
                    attrs.font = BSFontSpec(ctFont: rawFont as! CTFont)
                }

                if let uiColor = rawAttrs[.foregroundColor] as? UIColor {
                    attrs.foregroundColor = BSColorValue(uiColor: uiColor)
                } else if let rawColor = rawAttrs[NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String)],
                          CFGetTypeID(rawColor as CFTypeRef) == CGColor.typeID {
                    attrs.foregroundColor = BSColorValue(cgColor: rawColor as! CGColor)
                }

                if let bgColor = rawAttrs[.backgroundColor] as? UIColor {
                    attrs.backgroundColor = BSColorValue(uiColor: bgColor)
                }

                if let kernNum = rawAttrs[.kern] as? NSNumber {
                    attrs.kern = kernNum.doubleValue
                }

                if let baselineNum = rawAttrs[.baselineOffset] as? NSNumber {
                    attrs.baselineOffset = baselineNum.doubleValue
                }

                if let strokeColor = rawAttrs[.strokeColor] as? UIColor {
                    attrs.strokeColor = BSColorValue(uiColor: strokeColor)
                } else if let rawStroke = rawAttrs[NSAttributedString.Key(rawValue: kCTStrokeColorAttributeName as String)],
                          CFGetTypeID(rawStroke as CFTypeRef) == CGColor.typeID {
                    attrs.strokeColor = BSColorValue(cgColor: rawStroke as! CGColor)
                }

                if let strokeWidth = rawAttrs[.strokeWidth] as? NSNumber {
                    attrs.strokeWidth = strokeWidth.doubleValue
                }

                if let nsParagraph = rawAttrs[.paragraphStyle] as? NSParagraphStyle {
                    attrs.paragraphStyle = BSParagraphSpec(nsParagraphStyle: nsParagraph)
                } else if let rawPara = rawAttrs[NSAttributedString.Key(rawValue: kCTParagraphStyleAttributeName as String)],
                          CFGetTypeID(rawPara as CFTypeRef) == CTParagraphStyleGetTypeID() {
                    attrs.paragraphStyle = BSParagraphSpec(ctParagraphStyle: rawPara as! CTParagraphStyle)
                }

                if let shadow = rawAttrs[.bsShadow] as? TextShadow {
                    attrs.shadow = BSShadowStyle(textShadow: shadow)
                } else if let nsShadow = rawAttrs[.shadow] as? NSShadow {
                    attrs.shadow = BSShadowStyle(nsShadow: nsShadow)
                }

                if let innerShadow = rawAttrs[.bsInnerShadow] as? TextShadow {
                    attrs.innerShadow = BSShadowStyle(textShadow: innerShadow)
                }

                if let underline = rawAttrs[.bsUnderline] as? TextDecoration {
                    attrs.underline = BSDecorationStyle(textDecoration: underline)
                } else if let rawStyle = (rawAttrs[.underlineStyle] as? NSNumber)?.intValue, rawStyle != 0 {
                    let color = (rawAttrs[.underlineColor] as? UIColor).map { BSColorValue(uiColor: $0) }
                    attrs.underline = BSDecorationStyle(lineStyle: BSLineStyle(rawValue: rawStyle), width: nil, color: color)
                }

                if let strike = rawAttrs[.bsStrikethrough] as? TextDecoration {
                    attrs.strikethrough = BSDecorationStyle(textDecoration: strike)
                } else if let rawStyle = (rawAttrs[.strikethroughStyle] as? NSNumber)?.intValue, rawStyle != 0 {
                    let color = (rawAttrs[.strikethroughColor] as? UIColor).map { BSColorValue(uiColor: $0) }
                    attrs.strikethrough = BSDecorationStyle(lineStyle: BSLineStyle(rawValue: rawStyle), width: nil, color: color)
                }

                if let border = rawAttrs[.bsBorder] as? TextBorder {
                    attrs.border = BSBorderStyle(textBorder: border)
                }
                if let bgBorder = rawAttrs[.bsBackgroundBorder] as? TextBorder {
                    attrs.backgroundBorder = BSBorderStyle(textBorder: bgBorder)
                }
                if let blockBorder = rawAttrs[.bsBlockBorder] as? TextBorder {
                    attrs.blockBorder = BSBorderStyle(textBorder: blockBorder)
                }

                if let rawRuby = rawAttrs[NSAttributedString.Key(rawValue: kCTRubyAnnotationAttributeName as String)] {
                    if let textRuby = rawRuby as? TextRubyAnnotation {
                        attrs.ruby = BSRubySpec(textRuby: textRuby)
                    } else if CFGetTypeID(rawRuby as CFTypeRef) == CTRubyAnnotationGetTypeID() {
                        attrs.ruby = BSRubySpec(ctRuby: rawRuby as! CTRubyAnnotation)
                    }
                }

                if let binding = rawAttrs[.bsBinding] as? TextBinding {
                    attrs.binding = BSBindingSpec(deleteConfirm: binding.deleteConfirm)
                }

                if let backed = rawAttrs[.bsBackedString] as? TextBackedString {
                    attrs.backedString = backed.string
                }

                if let transformValue = rawAttrs[.bsGlyphTransform] as? NSValue {
                    attrs.glyphTransform = BSAffineTransform(transformValue.cgAffineTransformValue)
                }

                if let spec = rawAttrs[.bsAttachmentSpec] as? BSAttachmentSpec {
                    attachments[spec.id] = spec
                    attrs.attachmentID = spec.id
                }

                if let highlightSpec = rawAttrs[.bsHighlightSpec] as? BSHighlightSpec {
                    attrs.highlight = highlightSpec
                } else if let legacyHighlight = rawAttrs[.bsHighlight] as? TextHighlight {
                    let action: BSHighlightAction? = {
                        if let info = legacyHighlight.userInfo {
                            if let url = info["url"] as? URL {
                                return .url(url)
                            }
                            if let kind = info["entityKind"] as? String, let val = info["entityValue"] as? String {
                                return .entity(kind: kind, value: val)
                            }
                        }
                        return nil
                    }()
                    if let action = action {
                        let a11y = legacyHighlight.userInfo?["accessibilityLabel"] as? String
                        attrs.highlight = BSHighlightSpec(
                            pressedStyle: BSHighlightVisualStyle(textHighlight: legacyHighlight),
                            action: action,
                            accessibilityLabel: a11y
                        )
                    }
                } else if let link = rawAttrs[.link] {
                    if let url = link as? URL {
                        attrs.highlight = BSHighlightSpec(action: .url(url))
                    } else if let str = link as? String, let url = URL(string: str), url.scheme != nil {
                        attrs.highlight = BSHighlightSpec(action: .url(url))
                    }
                }

                if !attrs.isEmpty {
                    runs.append(BSTextDocumentRun(range: BSTextUTF16Range(nsRange), attributes: attrs))
                }
            }
        }

        self.init(
            schemaVersion: Self.currentSchemaVersion,
            plainText: plainText,
            runs: runs,
            attachments: attachments
        )
    }

    /// Converts this document to an `NSAttributedString` ready for CoreText layout & rendering.
    ///
    /// Zero-leak invariants:
    /// - `BSHighlightSpec` emits `.bsHighlightSpec` + a closure-free visual-only `TextHighlight`.
    /// - `.customView` / `.remoteImage` / `.badge` / `.unknown` attachments NEVER embed `UIView` or `CALayer`.
    /// - Unknown attachment kinds with non-positive size and `backedText` degrade to displaying `backedText`.
    func toNSAttributedString(traitCollection: UITraitCollection? = nil) -> NSAttributedString {
        let result = NSMutableAttributedString(string: plainText)
        let utf16Count = plainText.utf16.count
        guard utf16Count > 0 else { return result }

        // Collect fallback replacements for unknown zero-size attachments with backedText (processed back-to-front).
        var unknownReplacements: [(range: NSRange, text: String, attributes: [NSAttributedString.Key: Any])] = []

        for run in runs {
            let loc = run.range.location
            let len = run.range.length
            guard loc >= 0, len > 0, loc <= utf16Count, len <= utf16Count - loc else { continue }
            let nsRange = NSRange(location: loc, length: len)
            let attrs = run.attributes

            var uiAttrs = [NSAttributedString.Key: Any]()

            var resolvedFont: UIFont?
            if let fontSpec = attrs.font {
                let uiFont = fontSpec.toUIFont(compatibleWith: traitCollection)
                uiAttrs[.font] = uiFont
                resolvedFont = uiFont
            }
            if let fg = attrs.foregroundColor {
                let uiColor = fg.toUIColor()
                uiAttrs[.foregroundColor] = uiColor
                if let traits = traitCollection {
                    uiAttrs[NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String)] = uiColor.resolvedColor(with: traits).cgColor
                }
            }
            if let bg = attrs.backgroundColor {
                uiAttrs[.backgroundColor] = bg.toUIColor()
            }
            if let kern = attrs.kern {
                uiAttrs[.kern] = NSNumber(value: kern)
            }
            if let baseline = attrs.baselineOffset {
                uiAttrs[.baselineOffset] = NSNumber(value: baseline)
            }
            if let strokeColor = attrs.strokeColor {
                let uiColor = strokeColor.toUIColor()
                uiAttrs[.strokeColor] = uiColor
                if let traits = traitCollection {
                    uiAttrs[NSAttributedString.Key(rawValue: kCTStrokeColorAttributeName as String)] = uiColor.resolvedColor(with: traits).cgColor
                }
            }
            if let strokeWidth = attrs.strokeWidth {
                uiAttrs[.strokeWidth] = NSNumber(value: strokeWidth)
            }
            if let paragraph = attrs.paragraphStyle {
                uiAttrs[.paragraphStyle] = paragraph.toNSParagraphStyle()
            }
            if let shadow = attrs.shadow {
                uiAttrs[.bsShadow] = shadow.toTextShadow()
            }
            if let innerShadow = attrs.innerShadow {
                uiAttrs[.bsInnerShadow] = innerShadow.toTextShadow()
            }
            if let underline = attrs.underline {
                uiAttrs[.bsUnderline] = underline.toTextDecoration()
            }
            if let strikethrough = attrs.strikethrough {
                uiAttrs[.bsStrikethrough] = strikethrough.toTextDecoration()
            }
            if let border = attrs.border {
                uiAttrs[.bsBorder] = border.toTextBorder()
            }
            if let bgBorder = attrs.backgroundBorder {
                uiAttrs[.bsBackgroundBorder] = bgBorder.toTextBorder()
            }
            if let blockBorder = attrs.blockBorder {
                uiAttrs[.bsBlockBorder] = blockBorder.toTextBorder()
            }
            if let ruby = attrs.ruby, let ctRuby = ruby.makeCTRubyAnnotation() {
                uiAttrs[NSAttributedString.Key(rawValue: kCTRubyAnnotationAttributeName as String)] = ctRuby
            }
            if let binding = attrs.binding {
                uiAttrs[.bsBinding] = TextBinding.binding(with: binding.deleteConfirm)
            }
            if let backed = attrs.backedString {
                uiAttrs[.bsBackedString] = TextBackedString.stringWithString(backed)
            }
            if let transform = attrs.glyphTransform {
                uiAttrs[.bsGlyphTransform] = NSValue(cgAffineTransform: transform.cgAffineTransform)
            }
            if let highlightSpec = attrs.highlight {
                uiAttrs[.bsHighlightSpec] = highlightSpec
                let visual = (highlightSpec.pressedStyle ?? BSHighlightVisualStyle()).toVisualTextHighlight(
                    accessibilityLabel: highlightSpec.accessibilityLabel,
                    traitCollection: traitCollection
                )
                uiAttrs[.bsHighlight] = visual
            }

            if let attachmentID = attrs.attachmentID, let spec = attachments[attachmentID] {
                if case .unknown = spec.kind,
                   (spec.size.width <= 0 || spec.size.height <= 0),
                   let backed = spec.backedText,
                   !backed.isEmpty {
                    unknownReplacements.append((range: nsRange, text: backed, attributes: uiAttrs))
                    continue
                }

                uiAttrs[.bsAttachmentSpec] = spec

                if let backed = spec.backedText {
                    uiAttrs[.bsBackedString] = TextBackedString.stringWithString(backed)
                }
                if spec.deleteConfirm {
                    uiAttrs[.bsBinding] = TextBinding.binding(with: true)
                }

                // Build CTRunDelegate placeholder matching attachment size & vertical alignment.
                let refFont = resolvedFont ?? UIFont.systemFont(ofSize: 15)
                let size = spec.size.cgSize
                let delegate = TextRunDelegate()
                delegate.width = max(size.width, 0)
                let totalHeight = max(size.height, 0)
                switch spec.alignment {
                case .top:
                    delegate.ascent = refFont.ascender
                    delegate.descent = max(0, totalHeight - refFont.ascender)
                case .center:
                    let fontHeight = refFont.ascender - refFont.descender
                    let mid = refFont.ascender - fontHeight * 0.5
                    delegate.ascent = max(0, totalHeight * 0.5 + mid)
                    delegate.descent = max(0, totalHeight - delegate.ascent)
                case .bottom:
                    delegate.descent = max(0, -refFont.descender)
                    delegate.ascent = max(0, totalHeight - delegate.descent)
                }
                uiAttrs[NSAttributedString.Key(rawValue: kCTRunDelegateAttributeName as String)] = delegate.ctRunDelegate

                // Only attach pure UIImage content for .image / .symbol; NEVER embed UIView or CALayer.
                if let image = Self.resolvePureImage(for: spec, font: refFont, traitCollection: traitCollection) {
                    let attachment = TextAttachment()
                    attachment.content = image
                    attachment.contentMode = UIView.ContentMode(rawValue: spec.contentMode.rawValue) ?? .scaleAspectFit
                    attachment.contentInsets = UIEdgeInsets(bsEdgeInsets: spec.insets)
                    uiAttrs[.bsAttachment] = attachment
                }
            }

            if !uiAttrs.isEmpty {
                result.addAttributes(uiAttrs, range: nsRange)
            }
        }

        if !unknownReplacements.isEmpty {
            for replacement in unknownReplacements.sorted(by: { $0.range.location > $1.range.location }) {
                result.replaceCharacters(in: replacement.range, with: replacement.text)
                let inserted = NSRange(location: replacement.range.location, length: replacement.text.utf16.count)
                if inserted.length > 0 && !replacement.attributes.isEmpty {
                    result.addAttributes(replacement.attributes, range: inserted)
                }
            }
        }

        return result
    }

    private static func resolvePureImage(
        for spec: BSAttachmentSpec,
        font: UIFont,
        traitCollection: UITraitCollection?
    ) -> UIImage? {
        switch spec.kind {
        case .image:
            guard case .string(let base64)? = spec.payload["data"],
                  let data = Data(base64Encoded: base64) else {
                return nil
            }
            let scale = (traitCollection?.displayScale).flatMap { $0 > 0 ? $0 : nil } ?? TextUtilities.textScreenScale
            return UIImage(data: data, scale: scale)
        case .symbol:
            guard case .string(let systemName)? = spec.payload["systemName"], !systemName.isEmpty else {
                return nil
            }
            let config = UIImage.SymbolConfiguration(font: font)
            return UIImage(systemName: systemName, withConfiguration: config)
        case .badge, .remoteImage, .customView, .unknown:
            return nil
        }
    }
}
