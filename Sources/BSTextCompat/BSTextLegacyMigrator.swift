//
//  BSTextLegacyMigrator.swift
//  BSTextCompat
//
//  One-way, read-only migrator from 2.x `TextArchiver` / `NSAttributedString`
//  payloads to the 3.0 pure value-type `BSTextDocument` (Schema v1).
//

import CoreGraphics
import CoreText
import Foundation
import UIKit
@_exported import BSTextCore
@_exported import BSTextRender

/// Describes a runtime-only or unsupported element dropped while migrating a 2.x archive or attributed string.
/// Strictly omits user text content and private URL payloads for privacy safety.
public struct BSTextMigrationDroppedItem: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Hashable, Sendable {
        case highlightTapClosure
        case highlightLongPressClosure
        case attachmentUIView
        case attachmentCALayer
        case nonSerializableUserInfoKey
        case unsupportedAttribute
    }

    public let kind: Kind
    public let range: BSTextUTF16Range
    public let detailKey: String?

    public init(kind: Kind, range: BSTextUTF16Range, detailKey: String? = nil) {
        self.kind = kind
        self.range = range
        self.detailKey = detailKey
    }
}

/// Summary report returned alongside a migrated `BSTextDocument`.
public struct BSTextMigrationReport: Codable, Hashable, Sendable {
    public let migratedRunCount: Int
    public let migratedAttachmentCount: Int
    public let droppedItems: [BSTextMigrationDroppedItem]

    public init(
        migratedRunCount: Int,
        migratedAttachmentCount: Int,
        droppedItems: [BSTextMigrationDroppedItem]
    ) {
        self.migratedRunCount = migratedRunCount
        self.migratedAttachmentCount = migratedAttachmentCount
        self.droppedItems = droppedItems
    }
}

/// Read-only, secure migrator converting legacy 2.x `TextArchiver` binary data or `NSAttributedString`
/// instances into `BSTextDocument` (Schema v1).
public enum BSTextLegacyMigrator {

    /// Decodes a legacy 2.x `TextArchiver` archive with `requiresSecureCoding = true` and a strict allow-list,
    /// returning a structured error on empty/corrupted payloads or unexpected classes.
    public static func importArchivedData(
        _ data: Data
    ) -> Result<(document: BSTextDocument, report: BSTextMigrationReport), BSTextDocumentError> {
        switch TextUnarchiver.unarchiveForMigration(with: data) {
        case .failure(let error):
            return .failure(error)
        case .success(let root):
            guard let restored = root as? NSAttributedString else {
                return .failure(.invalidJSONStructure(reason: "Archived root object is not NSAttributedString"))
            }
            return .success(migrateAttributedString(restored))
        }
    }

    /// Throwing convenience wrapper over `importArchivedData(_:)`.
    public static func migrateArchivedData(
        _ data: Data
    ) throws -> (document: BSTextDocument, report: BSTextMigrationReport) {
        try importArchivedData(data).get()
    }

    /// Migrates an in-memory `NSAttributedString` into a pure value-type `BSTextDocument`,
    /// recording dropped closures, live UIKit views/layers, non-JSON `userInfo` keys, and unsupported attributes.
    public static func migrateAttributedString(
        _ attributedString: NSAttributedString
    ) -> (document: BSTextDocument, report: BSTextMigrationReport) {
        let plainText = attributedString.string
        let fullRange = NSRange(location: 0, length: attributedString.length)
        var runs: [BSTextDocumentRun] = []
        var attachments: [BSAttachmentID: BSAttachmentSpec] = [:]
        var droppedItems: [BSTextMigrationDroppedItem] = []
        var attachmentIndex = 0

        let handledKeys: Set<NSAttributedString.Key> = [
            .font,
            NSAttributedString.Key(kCTFontAttributeName as String),
            .foregroundColor,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String),
            .backgroundColor,
            .strokeColor,
            NSAttributedString.Key(kCTStrokeColorAttributeName as String),
            .strokeWidth,
            NSAttributedString.Key(kCTStrokeWidthAttributeName as String),
            .kern,
            NSAttributedString.Key(kCTKernAttributeName as String),
            .baselineOffset,
            .paragraphStyle,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String),
            .underlineStyle,
            .underlineColor,
            .strikethroughStyle,
            .strikethroughColor,
            .shadow,
            .link,
            .bsBackedString,
            .bsBinding,
            .bsShadow,
            .bsInnerShadow,
            .bsUnderline,
            .bsStrikethrough,
            .bsBorder,
            .bsBackgroundBorder,
            .bsBlockBorder,
            .bsAttachment,
            .bsHighlight,
            .bsGlyphTransform,
            NSAttributedString.Key(kCTRubyAnnotationAttributeName as String),
            NSAttributedString.Key(kCTRunDelegateAttributeName as String),
            NSAttributedString.Key("BSTextAttachmentSpec"),
            NSAttributedString.Key("BSTextHighlightSpec"),
            NSAttributedString.Key("BSTextAttachmentIndex")
        ]

        if fullRange.length > 0 {
            attributedString.enumerateAttributes(in: fullRange, options: []) { rawAttrs, nsRange, _ in
                let utf16Range = BSTextUTF16Range(nsRange)
                var attrs = BSTextAttributes()

                // Font
                if let uiFont = rawAttrs[.font] as? UIFont {
                    attrs.font = BSFontSpec(ctFont: uiFont as CTFont)
                } else if let rawCTFont = rawAttrs[NSAttributedString.Key(kCTFontAttributeName as String)],
                          CFGetTypeID(rawCTFont as CFTypeRef) == CTFontGetTypeID() {
                    attrs.font = BSFontSpec(ctFont: rawCTFont as! CTFont)
                }

                // Foreground color
                if let uiColor = rawAttrs[.foregroundColor] as? UIColor {
                    attrs.foregroundColor = bsColorValue(from: uiColor)
                } else if let rawCG = rawAttrs[NSAttributedString.Key(kCTForegroundColorAttributeName as String)],
                          CFGetTypeID(rawCG as CFTypeRef) == CGColor.typeID {
                    attrs.foregroundColor = BSColorValue(cgColor: rawCG as! CGColor)
                }

                // Background color
                if let bgColor = rawAttrs[.backgroundColor] as? UIColor {
                    attrs.backgroundColor = bsColorValue(from: bgColor)
                }

                // Stroke
                if let strokeColor = rawAttrs[.strokeColor] as? UIColor {
                    attrs.strokeColor = bsColorValue(from: strokeColor)
                } else if let rawCG = rawAttrs[NSAttributedString.Key(kCTStrokeColorAttributeName as String)],
                          CFGetTypeID(rawCG as CFTypeRef) == CGColor.typeID {
                    attrs.strokeColor = BSColorValue(cgColor: rawCG as! CGColor)
                }
                if let strokeWidth = (rawAttrs[.strokeWidth] as? NSNumber)
                    ?? (rawAttrs[NSAttributedString.Key(kCTStrokeWidthAttributeName as String)] as? NSNumber) {
                    attrs.strokeWidth = strokeWidth.doubleValue
                }

                // Kern & baseline
                if let kern = (rawAttrs[.kern] as? NSNumber)
                    ?? (rawAttrs[NSAttributedString.Key(kCTKernAttributeName as String)] as? NSNumber) {
                    attrs.kern = kern.doubleValue
                }
                if let baseline = rawAttrs[.baselineOffset] as? NSNumber {
                    attrs.baselineOffset = baseline.doubleValue
                }

                // Paragraph style
                if let para = rawAttrs[.paragraphStyle] as? NSParagraphStyle {
                    attrs.paragraphStyle = bsParagraphSpec(from: para)
                } else if let rawCTPara = rawAttrs[NSAttributedString.Key(kCTParagraphStyleAttributeName as String)],
                          CFGetTypeID(rawCTPara as CFTypeRef) == CTParagraphStyleGetTypeID() {
                    attrs.paragraphStyle = BSParagraphSpec(ctParagraphStyle: rawCTPara as! CTParagraphStyle)
                }

                // Shadows
                if let textShadow = rawAttrs[.bsShadow] as? TextShadow {
                    attrs.shadow = bsShadowStyle(from: textShadow)
                } else if let nsShadow = rawAttrs[.shadow] as? NSShadow {
                    attrs.shadow = bsShadowStyle(from: nsShadow)
                }
                if let innerShadow = rawAttrs[.bsInnerShadow] as? TextShadow {
                    attrs.innerShadow = bsShadowStyle(from: innerShadow)
                }

                // Decorations
                if let bsUnderline = rawAttrs[.bsUnderline] as? TextDecoration {
                    attrs.underline = bsDecorationStyle(from: bsUnderline)
                } else if let uStyle = rawAttrs[.underlineStyle] as? NSNumber, uStyle.intValue != 0 {
                    let uColor = (rawAttrs[.underlineColor] as? UIColor).map(bsColorValue(from:))
                    attrs.underline = BSDecorationStyle(
                        lineStyle: BSLineStyle(rawValue: uStyle.intValue),
                        width: nil,
                        color: uColor,
                        shadow: nil
                    )
                }
                if let bsStrike = rawAttrs[.bsStrikethrough] as? TextDecoration {
                    attrs.strikethrough = bsDecorationStyle(from: bsStrike)
                } else if let sStyle = rawAttrs[.strikethroughStyle] as? NSNumber, sStyle.intValue != 0 {
                    let sColor = (rawAttrs[.strikethroughColor] as? UIColor).map(bsColorValue(from:))
                    attrs.strikethrough = BSDecorationStyle(
                        lineStyle: BSLineStyle(rawValue: sStyle.intValue),
                        width: nil,
                        color: sColor,
                        shadow: nil
                    )
                }

                // Borders
                if let border = rawAttrs[.bsBorder] as? TextBorder {
                    attrs.border = bsBorderStyle(from: border)
                }
                if let bgBorder = rawAttrs[.bsBackgroundBorder] as? TextBorder {
                    attrs.backgroundBorder = bsBorderStyle(from: bgBorder)
                }
                if let blockBorder = rawAttrs[.bsBlockBorder] as? TextBorder {
                    attrs.blockBorder = bsBorderStyle(from: blockBorder)
                }

                // Glyph transform
                if let transformValue = rawAttrs[.bsGlyphTransform] as? NSValue {
                    attrs.glyphTransform = BSAffineTransform(transformValue.cgAffineTransformValue)
                }

                // Backed string & binding
                if let backed = rawAttrs[.bsBackedString] as? TextBackedString, let text = backed.string {
                    attrs.backedString = text
                }
                if let binding = rawAttrs[.bsBinding] as? TextBinding {
                    attrs.binding = BSBindingSpec(deleteConfirm: binding.deleteConfirm)
                }

                // Ruby annotation
                if let rawRuby = rawAttrs[NSAttributedString.Key(kCTRubyAnnotationAttributeName as String)] {
                    if let rubyObj = rawRuby as? TextRubyAnnotation, let ctRuby = rubyObj.ctRubyAnnotation() {
                        attrs.ruby = BSRubySpec(ctRuby: ctRuby)
                    } else if CFGetTypeID(rawRuby as CFTypeRef) == CTRubyAnnotationGetTypeID() {
                        attrs.ruby = BSRubySpec(ctRuby: rawRuby as! CTRubyAnnotation)
                    }
                }

                // Attachments
                if let existingSpec = rawAttrs[NSAttributedString.Key("BSTextAttachmentSpec")] as? BSAttachmentSpec {
                    attrs.attachmentID = existingSpec.id
                    attachments[existingSpec.id] = existingSpec
                } else if let attachment = rawAttrs[.bsAttachment] as? TextAttachment {
                    let attachID = BSAttachmentID(rawValue: "legacy-\(attachmentIndex)")
                    attachmentIndex += 1

                    let kind: BSAttachmentKind
                    var size = BSSize.zero
                    if let image = attachment.content as? UIImage {
                        kind = .image
                        size = BSSize(image.size)
                    } else if let rawContent = attachment.content,
                              CFGetTypeID(rawContent as CFTypeRef) == CGImage.typeID {
                        let cgImg = rawContent as! CGImage
                        kind = .image
                        size = BSSize(width: Double(cgImg.width), height: Double(cgImg.height))
                    } else if let view = attachment.content as? UIView {
                        kind = .customView
                        size = Thread.isMainThread ? MainActor.assumeIsolated { BSSize(view.bounds.size) } : .zero
                        droppedItems.append(BSTextMigrationDroppedItem(kind: .attachmentUIView, range: utf16Range, detailKey: "content"))
                    } else if let layer = attachment.content as? CALayer {
                        kind = .customView
                        size = BSSize(layer.bounds.size)
                        droppedItems.append(BSTextMigrationDroppedItem(kind: .attachmentCALayer, range: utf16Range, detailKey: "content"))
                    } else {
                        kind = .unknown("legacy")
                    }

                    if size.width <= 0 || size.height <= 0,
                       let rawDelegate = rawAttrs[NSAttributedString.Key(kCTRunDelegateAttributeName as String)],
                       CFGetTypeID(rawDelegate as CFTypeRef) == CTRunDelegateGetTypeID(),
                       let runDelegate = TextRunDelegate.delegate(from: rawDelegate as! CTRunDelegate) {
                        size = BSSize(
                            width: Double(max(0, runDelegate.width)),
                            height: Double(max(0, runDelegate.ascent + runDelegate.descent))
                        )
                    }

                    var payload: [String: BSJSONValue] = [:]
                    if let userInfo = attachment.userInfo {
                        payload = extractJSONDictionary(
                            from: userInfo,
                            range: utf16Range,
                            droppedItems: &droppedItems
                        )
                    }
                    if let image = attachment.content as? UIImage,
                       let pngData = image.pngData() {
                        payload["data"] = .string(pngData.base64EncodedString())
                    } else if let rawContent = attachment.content,
                              CFGetTypeID(rawContent as CFTypeRef) == CGImage.typeID,
                              let pngData = UIImage(cgImage: rawContent as! CGImage).pngData() {
                        payload["data"] = .string(pngData.base64EncodedString())
                    }

                    let spec = BSAttachmentSpec(
                        id: attachID,
                        kind: kind,
                        size: size,
                        alignment: .center,
                        contentMode: attachment.contentMode.bs_contentFitMode,
                        insets: attachment.contentInsets.bs_edgeInsets,
                        backedText: attrs.backedString,
                        deleteConfirm: attrs.binding?.deleteConfirm ?? false,
                        payload: payload
                    )
                    attrs.attachmentID = attachID
                    attachments[attachID] = spec
                }

                // Highlights & links
                if let existingHighlight = rawAttrs[NSAttributedString.Key("BSTextHighlightSpec")] as? BSHighlightSpec {
                    attrs.highlight = existingHighlight
                } else if let highlight = rawAttrs[.bsHighlight] as? TextHighlight {
                    if highlight.tapAction != nil {
                        droppedItems.append(BSTextMigrationDroppedItem(kind: .highlightTapClosure, range: utf16Range, detailKey: "tapAction"))
                    }
                    if highlight.longPressAction != nil {
                        droppedItems.append(BSTextMigrationDroppedItem(kind: .highlightLongPressClosure, range: utf16Range, detailKey: "longPressAction"))
                    }

                    let candidateStyle = BSHighlightVisualStyle(
                        foregroundColor: (highlight.attributes[.foregroundColor] as? UIColor).map(bsColorValue(from:)),
                        backgroundColor: (highlight.attributes[.backgroundColor] as? UIColor).map(bsColorValue(from:)),
                        font: (highlight.attributes[.font] as? UIFont).map { BSFontSpec(ctFont: $0 as CTFont) },
                        underline: (highlight.attributes[.bsUnderline] as? TextDecoration).map(bsDecorationStyle(from:)),
                        strikethrough: (highlight.attributes[.bsStrikethrough] as? TextDecoration).map(bsDecorationStyle(from:)),
                        border: (highlight.attributes[.bsBorder] as? TextBorder).map(bsBorderStyle(from:)),
                        backgroundBorder: (highlight.attributes[.bsBackgroundBorder] as? TextBorder).map(bsBorderStyle(from:)),
                        shadow: (highlight.attributes[.bsShadow] as? TextShadow).map(bsShadowStyle(from:))
                    )
                    let hasPressedStyle = candidateStyle.foregroundColor != nil
                        || candidateStyle.backgroundColor != nil
                        || candidateStyle.font != nil
                        || candidateStyle.underline != nil
                        || candidateStyle.strikethrough != nil
                        || candidateStyle.border != nil
                        || candidateStyle.backgroundBorder != nil
                        || candidateStyle.shadow != nil
                    let pressedStyle: BSHighlightVisualStyle? = hasPressedStyle ? candidateStyle : nil

                    var action: BSHighlightAction?
                    var accessibilityLabel: String?
                    if let userInfo = highlight.userInfo {
                        accessibilityLabel = userInfo["accessibilityLabel"] as? String
                        if let url = userInfo["url"] as? URL {
                            action = .url(url)
                        } else if let urlStr = userInfo["url"] as? String, let url = URL(string: urlStr) {
                            action = .url(url)
                        } else if let entityValue = userInfo["entityValue"] as? String,
                                  let url = URL(string: entityValue),
                                  url.scheme != nil {
                            action = .url(url)
                        } else {
                            let safePayload = extractJSONDictionary(
                                from: userInfo,
                                range: utf16Range,
                                droppedItems: &droppedItems
                            )
                            if !safePayload.isEmpty {
                                action = .route(tag: "legacy", params: safePayload)
                            }
                        }
                    }

                    if action == nil, let linkURL = rawAttrs[.link] as? URL {
                        action = .url(linkURL)
                    } else if action == nil, let linkStr = rawAttrs[.link] as? String, let linkURL = URL(string: linkStr) {
                        action = .url(linkURL)
                    }

                    if let resolvedAction = action {
                        attrs.highlight = BSHighlightSpec(
                            pressedStyle: pressedStyle,
                            action: resolvedAction,
                            accessibilityLabel: accessibilityLabel
                        )
                    } else if let pressedStyle {
                        attrs.highlight = BSHighlightSpec(
                            pressedStyle: pressedStyle,
                            action: .unknown(type: "legacy", payload: .object([:])),
                            accessibilityLabel: accessibilityLabel
                        )
                    }
                } else if let linkURL = rawAttrs[.link] as? URL {
                    attrs.highlight = BSHighlightSpec(action: .url(linkURL))
                } else if let linkStr = rawAttrs[.link] as? String, let linkURL = URL(string: linkStr) {
                    attrs.highlight = BSHighlightSpec(action: .url(linkURL))
                }

                // Unsupported custom attribute keys
                for key in rawAttrs.keys where !handledKeys.contains(key) {
                    droppedItems.append(
                        BSTextMigrationDroppedItem(kind: .unsupportedAttribute, range: utf16Range, detailKey: key.rawValue)
                    )
                }

                if !attrs.isEmpty {
                    runs.append(BSTextDocumentRun(range: utf16Range, attributes: attrs))
                }
            }
        }

        let document = BSTextDocument(
            schemaVersion: BSTextDocument.currentSchemaVersion,
            plainText: plainText,
            runs: runs,
            attachments: attachments
        ).coalescingRuns()

        let report = BSTextMigrationReport(
            migratedRunCount: document.runs.count,
            migratedAttachmentCount: document.attachments.count,
            droppedItems: droppedItems
        )

        if !droppedItems.isEmpty {
            BSTextDiagnostics.emit(BSTextDiagnosticsEvent(legacyMigrationDroppedCount: droppedItems.count))
        }

        return (document, report)
    }

    // MARK: - Private Style Conversion Helpers

    private static func bsColorValue(from uiColor: UIColor) -> BSColorValue {
        let light = uiColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let dark = uiColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        let lightValue = BSColorValue(cgColor: light.cgColor).light
        let darkValue = BSColorValue(cgColor: dark.cgColor).light
        let hasDarkDiff = lightValue != darkValue
        return BSColorValue(light: lightValue, dark: hasDarkDiff ? darkValue : nil, semanticToken: nil)
    }

    private static func bsParagraphSpec(from style: NSParagraphStyle) -> BSParagraphSpec {
        let tabs: [BSTextTabSpec]? = style.tabStops.isEmpty ? nil : style.tabStops.map {
            BSTextTabSpec(alignment: bsAlignment(from: $0.alignment), location: Double($0.location))
        }
        return BSParagraphSpec(
            alignment: bsAlignment(from: style.alignment),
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

    private static func bsAlignment(from alignment: NSTextAlignment) -> BSTextAlignment {
        switch alignment {
        case .left: return .left
        case .center: return .center
        case .right: return .right
        case .justified: return .justified
        case .natural: return .natural
        @unknown default: return .natural
        }
    }

    private static func bsLineBreakMode(from mode: NSLineBreakMode) -> BSLineBreakMode {
        switch mode {
        case .byWordWrapping: return .wordWrapping
        case .byCharWrapping: return .charWrapping
        case .byClipping: return .clipping
        case .byTruncatingHead: return .truncatingHead
        case .byTruncatingTail: return .truncatingTail
        case .byTruncatingMiddle: return .truncatingMiddle
        @unknown default: return .wordWrapping
        }
    }

    private static func bsWritingDirection(from direction: NSWritingDirection) -> BSWritingDirection {
        switch direction {
        case .natural: return .natural
        case .leftToRight: return .leftToRight
        case .rightToLeft: return .rightToLeft
        @unknown default: return .natural
        }
    }

    private static func bsShadowStyle(from shadow: TextShadow) -> BSShadowStyle {
        var subs: [BSShadowStyle] = []
        var cursor = shadow.subShadow
        var visited = Set<ObjectIdentifier>()
        visited.insert(ObjectIdentifier(shadow))
        while let current = cursor, visited.insert(ObjectIdentifier(current)).inserted {
            subs.append(BSShadowStyle(
                color: current.color.map(bsColorValue(from:)),
                offset: BSSize(width: Double(current.offset.width), height: Double(current.offset.height)),
                radius: Double(current.radius),
                blendMode: BSBlendMode(current.blendMode),
                subShadows: []
            ))
            cursor = current.subShadow
        }
        return BSShadowStyle(
            color: shadow.color.map(bsColorValue(from:)),
            offset: BSSize(width: Double(shadow.offset.width), height: Double(shadow.offset.height)),
            radius: Double(shadow.radius),
            blendMode: BSBlendMode(shadow.blendMode),
            subShadows: subs
        )
    }

    private static func bsShadowStyle(from nsShadow: NSShadow) -> BSShadowStyle {
        let color = (nsShadow.shadowColor as? UIColor).map(bsColorValue(from:))
        return BSShadowStyle(
            color: color,
            offset: BSSize(width: Double(nsShadow.shadowOffset.width), height: Double(nsShadow.shadowOffset.height)),
            radius: Double(nsShadow.shadowBlurRadius),
            blendMode: .normal,
            subShadows: []
        )
    }

    private static func bsDecorationStyle(from deco: TextDecoration) -> BSDecorationStyle {
        return BSDecorationStyle(
            lineStyle: BSLineStyle(rawValue: deco.styleRawValue),
            width: deco.width?.doubleValue,
            color: deco.color.map(bsColorValue(from:)),
            shadow: deco.shadow.map(bsShadowStyle(from:))
        )
    }

    private static func bsBorderStyle(from border: TextBorder) -> BSBorderStyle {
        return BSBorderStyle(
            lineStyle: BSLineStyle(rawValue: border.lineStyleRawValue),
            strokeWidth: Double(border.strokeWidth),
            strokeColor: border.strokeColor.map(bsColorValue(from:)),
            fillColor: border.fillColor.map(bsColorValue(from:)),
            cornerRadius: Double(border.cornerRadius),
            insets: border.insets.bs_edgeInsets,
            lineJoin: BSLineJoin(border.lineJoin),
            shadow: border.shadow.map(bsShadowStyle(from:))
        )
    }

    private static func extractJSONDictionary(
        from dictionary: NSDictionary,
        range: BSTextUTF16Range,
        droppedItems: inout [BSTextMigrationDroppedItem]
    ) -> [String: BSJSONValue] {
        var result: [String: BSJSONValue] = [:]
        for (rawKey, rawValue) in dictionary {
            guard let key = rawKey as? String else {
                droppedItems.append(
                    BSTextMigrationDroppedItem(kind: .nonSerializableUserInfoKey, range: range, detailKey: String(describing: type(of: rawKey)))
                )
                continue
            }
            if let json = BSJSONValue(foundationObject: rawValue) {
                result[key] = json
            } else {
                droppedItems.append(
                    BSTextMigrationDroppedItem(kind: .nonSerializableUserInfoKey, range: range, detailKey: key)
                )
            }
        }
        return result
    }
}
