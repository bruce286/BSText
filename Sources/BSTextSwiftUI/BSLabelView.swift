import SwiftUI
import UIKit
import BSTextCore
import BSTextRender

/// First-class SwiftUI wrapper around `BSTextRender.BSLabel` with:
/// - iOS 16+ `sizeThatFits(_:uiView:context:)` and pixel-rounded width caching
/// - Environment awareness (`lineLimit`, `multilineTextAlignment`, `layoutDirection`, `sizeCategory`)
/// - Value-diffed `updateUIView` (prevents clobbering per-range attributes or redundant relayouts)
/// - `@BSTextBuilder` initializer and expand/collapse support
@available(iOS 13.0, *)
public struct BSLabelView: UIViewRepresentable {

    fileprivate enum Content: Equatable {
        case attributed(NSAttributedString)
        case plain(String)
        case layout(TextLayout)
        case document(BSTextDocument)

        static func == (lhs: Content, rhs: Content) -> Bool {
            switch (lhs, rhs) {
            case (.attributed(let a), .attributed(let b)):
                return a === b || a.isEqual(to: b)
            case (.plain(let a), .plain(let b)):
                return a == b
            case (.layout(let a), .layout(let b)):
                return a === b
            case (.document(let a), .document(let b)):
                return a == b
            default:
                return false
            }
        }
    }

    @Environment(\.multilineTextAlignment) private var envAlignment
    @Environment(\.lineLimit) private var envLineLimit
    @Environment(\.layoutDirection) private var envLayoutDirection
    @Environment(\.sizeCategory) private var envSizeCategory
    @Environment(\.displayScale) private var envDisplayScale

    private let content: Content
    private var font: UIFont?
    private var textColor: UIColor?
    private var textAlignment: NSTextAlignment?
    private var numberOfLines: Int?
    private var lineBreakMode: NSLineBreakMode
    private var truncationToken: NSAttributedString?
    private var expandableConfig: BSTruncationConfig?
    private var displaysAsynchronously: Bool
    private var prefersExtendedRange: Bool = false
    private var adjustsFontForContentSizeCategory: Bool
    private var parser: BSTextParsing?
    private var onHighlightTap: TextAction?
    private var onTextTap: TextAction?
    private var onExpandToggle: ((Bool) -> Void)?
    private var attachmentViewProvider: (any BSAttachmentViewProvider)?
    private var onAction: ((BSHighlightAction, BSHighlightContext) -> Void)?

    public init(
        attributedText: NSAttributedString? = nil,
        text: String? = nil,
        font: UIFont? = nil,
        textColor: UIColor? = nil,
        textAlignment: NSTextAlignment? = nil,
        numberOfLines: Int? = nil,
        lineBreakMode: NSLineBreakMode = .byTruncatingTail
    ) {
        if let attributedText = attributedText {
            self.content = .attributed(attributedText)
        } else {
            self.content = .plain(text ?? "")
        }
        self.font = font
        self.textColor = textColor
        self.textAlignment = textAlignment
        self.numberOfLines = numberOfLines
        self.lineBreakMode = lineBreakMode
        self.displaysAsynchronously = false
        self.adjustsFontForContentSizeCategory = false
    }

    public init(layout: TextLayout) {
        self.content = .layout(layout)
        self.lineBreakMode = .byTruncatingTail
        self.displaysAsynchronously = false
        self.adjustsFontForContentSizeCategory = false
    }

    public init(document: BSTextDocument) {
        self.content = .document(document)
        self.lineBreakMode = .byTruncatingTail
        self.displaysAsynchronously = false
        self.adjustsFontForContentSizeCategory = false
    }

    public init(@BSTextBuilder _ builder: () -> [BSTextComponent]) {
        self.init(attributedText: BSAttributedText(builder: builder).build())
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    public func makeUIView(context: Context) -> BSTextRender.BSLabel {
        let label = BSTextRender.BSLabel()
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        apply(to: label, coordinator: context.coordinator, force: true)
        return label
    }

    public func updateUIView(_ uiView: BSTextRender.BSLabel, context: Context) {
        apply(to: uiView, coordinator: context.coordinator, force: false)
    }

    @available(iOS 16.0, *)
    public func sizeThatFits(_ proposal: ProposedViewSize, uiView: BSTextRender.BSLabel, context: Context) -> CGSize? {
        if case .layout(let layout) = content {
            return layout.textBoundingSize
        }

        let isUnboundedWidth: Bool
        let targetWidth: CGFloat
        if let proposedWidth = proposal.width, proposedWidth.isFinite, proposedWidth > 0 {
            targetWidth = TextUtilities.textCGFloat(pixelRound: proposedWidth)
            isUnboundedWidth = false
        } else if let proposedWidth = proposal.width, proposedWidth == 0 {
            targetWidth = 0
            isUnboundedWidth = false
        } else {
            targetWidth = TextContainer.textContainerMaxSize.width
            isUnboundedWidth = true
        }

        let quantizedWidth = isUnboundedWidth ? -1 : Int((targetWidth * 2).rounded())
        let cacheKey = SizingKey(
            content: content,
            width: quantizedWidth,
            lines: resolvedLineLimit,
            font: font,
            color: textColor,
            alignment: resolvedAlignment,
            lineBreakMode: lineBreakMode,
            truncationToken: truncationToken,
            parserID: parser.map { ObjectIdentifier($0) },
            hasExpandableConfig: expandableConfig != nil,
            sizeCategory: envSizeCategory,
            displayScale: envDisplayScale
        )
        if let cached = context.coordinator.cachedSize, context.coordinator.cachedSizingKey == cacheKey {
            return cached
        }

        let measureText = buildMeasurementText(
            fallbackFont: font ?? uiView.font,
            fallbackColor: textColor ?? uiView.textColor,
            traitCollection: uiView.traitCollection
        )
        let container = TextContainer()
        container.size = CGSize(width: targetWidth, height: TextContainer.textContainerMaxSize.height)
        container.maximumNumberOfRows = resolvedLineLimit
        container.truncationToken = truncationToken
        switch lineBreakMode {
        case .byTruncatingHead:
            container.truncationType = .start
        case .byTruncatingTail:
            container.truncationType = .end
        case .byTruncatingMiddle:
            container.truncationType = .middle
        default:
            container.truncationType = .none
        }

        let layoutDir: UIUserInterfaceLayoutDirection = envLayoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        let layout = BSTextLayoutCache.shared.layout(
            container: container,
            text: measureText,
            displayScale: envDisplayScale,
            layoutDirection: layoutDir,
            contentSizeCategory: uiView.traitCollection.preferredContentSizeCategory
        )
        let measured = layout?.textBoundingSize ?? .zero
        let resultWidth = isUnboundedWidth ? ceil(measured.width) : ceil(min(measured.width, targetWidth))
        let result = CGSize(width: resultWidth, height: ceil(measured.height))
        context.coordinator.cachedSizingKey = cacheKey
        context.coordinator.cachedSize = result
        return result
    }

    private func buildMeasurementText(fallbackFont: UIFont?, fallbackColor: UIColor?, traitCollection: UITraitCollection) -> NSAttributedString {
        let base: NSMutableAttributedString
        switch content {
        case .layout(let layout):
            return layout.text ?? NSAttributedString()
        case .document(let doc):
            let converted = doc.toNSAttributedString(traitCollection: traitCollection)
            let filled = Self.applyingDefaultAttributes(to: converted, defaultFont: font, defaultColor: textColor)
            base = NSMutableAttributedString(attributedString: filled)
        case .attributed(let attr):
            let filled = Self.applyingDefaultAttributes(to: attr, defaultFont: font, defaultColor: textColor)
            base = NSMutableAttributedString(attributedString: filled)
        case .plain(let str):
            var attrs: [NSAttributedString.Key: Any] = [
                .font: fallbackFont ?? UIFont.systemFont(ofSize: 17),
                .foregroundColor: fallbackColor ?? UIColor.black
            ]
            if let explicitFont = font { attrs[.font] = explicitFont }
            if let explicitColor = textColor { attrs[.foregroundColor] = explicitColor }
            base = NSMutableAttributedString(string: str, attributes: attrs)
        }
        if base.length > 0 {
            base._bs_setAllAlignment(resolvedAlignment)
            switch lineBreakMode {
            case .byWordWrapping, .byCharWrapping, .byClipping:
                base._bs_setAllLineBreakMode(lineBreakMode)
            case .byTruncatingHead, .byTruncatingTail, .byTruncatingMiddle:
                base._bs_setAllLineBreakMode(.byWordWrapping)
            default:
                break
            }
        }
        if let parser = parser {
            var selectedRange: NSRange? = nil
            _ = parser.parse(base, selectedRange: &selectedRange)
        }
        return base
    }

    private static func applyingDefaultAttributes(
        to attr: NSAttributedString,
        defaultFont: UIFont?,
        defaultColor: UIColor?
    ) -> NSAttributedString {
        guard defaultFont != nil || defaultColor != nil, attr.length > 0 else {
            return attr
        }
        var mutable: NSMutableAttributedString?
        let fullRange = NSRange(location: 0, length: attr.length)
        if let defaultFont = defaultFont {
            attr.enumerateAttribute(.font, in: fullRange, options: []) { value, range, _ in
                if value == nil {
                    if mutable == nil {
                        mutable = NSMutableAttributedString(attributedString: attr)
                    }
                    mutable?.addAttribute(.font, value: defaultFont, range: range)
                }
            }
        }
        if let defaultColor = defaultColor {
            attr.enumerateAttribute(.foregroundColor, in: fullRange, options: []) { value, range, _ in
                if value == nil {
                    if mutable == nil {
                        mutable = NSMutableAttributedString(attributedString: attr)
                    }
                    mutable?.addAttribute(.foregroundColor, value: defaultColor, range: range)
                }
            }
        }
        return mutable ?? attr
    }

    private var resolvedLineLimit: Int {
        if let explicit = numberOfLines { return explicit }
        return envLineLimit ?? 0
    }

    private var resolvedAlignment: NSTextAlignment {
        if let explicit = textAlignment { return explicit }
        switch envAlignment {
        case .leading:
            return envLayoutDirection == .rightToLeft ? .right : .left
        case .center:
            return .center
        case .trailing:
            return envLayoutDirection == .rightToLeft ? .left : .right
        }
    }

    private func apply(to label: BSTextRender.BSLabel, coordinator: Coordinator, force: Bool) {
        let contentChanged = force || coordinator.lastContent != content
        let lines = resolvedLineLimit
        let alignment = resolvedAlignment

        if force || label.displaysAsynchronously != displaysAsynchronously {
            label.displaysAsynchronously = displaysAsynchronously
        }
        if let asyncLayer = label.layer as? TextAsyncLayer, force || asyncLayer.prefersExtendedRange != prefersExtendedRange {
            asyncLayer.prefersExtendedRange = prefersExtendedRange
        }
        if force || label.adjustsFontForContentSizeCategory != adjustsFontForContentSizeCategory {
            label.adjustsFontForContentSizeCategory = adjustsFontForContentSizeCategory
        }
        let targetSemantic: UISemanticContentAttribute = envLayoutDirection == .rightToLeft ? .forceRightToLeft : .unspecified
        if force || label.semanticContentAttribute != targetSemantic {
            label.semanticContentAttribute = targetSemantic
        }
        if force || label.lineBreakMode != lineBreakMode {
            label.lineBreakMode = lineBreakMode
        }
        if force || coordinator.lastLines != lines {
            label.numberOfLines = lines
            coordinator.lastLines = lines
        }
        if force || coordinator.lastAlignment != alignment {
            label.textAlignment = alignment
            coordinator.lastAlignment = alignment
        }
        label.highlightTapAction = onHighlightTap
        label.textTapAction = onTextTap
        label.attachmentViewProvider = attachmentViewProvider
        label.onAction = onAction

        let currentParserID = parser.map { ObjectIdentifier($0) }
        let parserChanged = force || coordinator.lastParserID != currentParserID

        switch content {
        case .layout(let layout):
            if contentChanged {
                label.ignoreCommonProperties = true
                label.textLayout = layout
            }
        case .document(let doc):
            if contentChanged {
                label.ignoreCommonProperties = false
                label.truncationToken = truncationToken
                label.document = doc
            }
        case .attributed(let attr):
            if contentChanged {
                label.ignoreCommonProperties = false
                let resolvedAttr = Self.applyingDefaultAttributes(to: attr, defaultFont: font, defaultColor: textColor)
                if let expandableConfig = expandableConfig {
                    label.bs.setExpandable(expandableConfig, text: resolvedAttr, onToggle: onExpandToggle)
                } else {
                    label.truncationToken = truncationToken
                    label.attributedText = resolvedAttr
                }
            }
        case .plain(let str):
            let styleChanged = force || coordinator.lastFont != font || coordinator.lastColor != textColor
            if contentChanged || styleChanged {
                label.ignoreCommonProperties = false
                if let font = font { label.font = font }
                if let textColor = textColor { label.textColor = textColor }
                label.truncationToken = truncationToken
                if let expandableConfig = expandableConfig {
                    let attr = NSAttributedString(string: str, attributes: [
                        .font: font ?? label.font ?? UIFont.systemFont(ofSize: 15),
                        .foregroundColor: textColor ?? label.textColor
                    ])
                    label.bs.setExpandable(expandableConfig, text: attr, onToggle: onExpandToggle)
                } else {
                    label.text = str
                }
            }
        }

        if let parser = parser, (contentChanged || parserChanged) {
            if case .layout = content {
                // Pre-computed layouts are already finalized; do not mutate them via parser.
            } else {
                label.bs.applyParser(parser)
            }
        }

        if contentChanged {
            coordinator.lastContent = content
            coordinator.cachedSizingKey = nil
            coordinator.cachedSize = nil
        }
        coordinator.lastParserID = currentParserID
        coordinator.lastFont = font
        coordinator.lastColor = textColor
    }

    fileprivate struct SizingKey: Equatable {
        let content: Content
        let width: Int
        let lines: Int
        let font: UIFont?
        let color: UIColor?
        let alignment: NSTextAlignment
        let lineBreakMode: NSLineBreakMode
        let truncationToken: NSAttributedString?
        let parserID: ObjectIdentifier?
        let hasExpandableConfig: Bool
        let sizeCategory: ContentSizeCategory
        let displayScale: CGFloat

        static func == (lhs: SizingKey, rhs: SizingKey) -> Bool {
            let tokensEqual: Bool
            switch (lhs.truncationToken, rhs.truncationToken) {
            case (nil, nil):
                tokensEqual = true
            case let (a?, b?):
                tokensEqual = a === b || a.isEqual(to: b)
            default:
                tokensEqual = false
            }
            return lhs.content == rhs.content &&
                lhs.width == rhs.width &&
                lhs.lines == rhs.lines &&
                lhs.font == rhs.font &&
                lhs.color == rhs.color &&
                lhs.alignment == rhs.alignment &&
                lhs.lineBreakMode == rhs.lineBreakMode &&
                tokensEqual &&
                lhs.parserID == rhs.parserID &&
                lhs.hasExpandableConfig == rhs.hasExpandableConfig &&
                lhs.sizeCategory == rhs.sizeCategory &&
                lhs.displayScale == rhs.displayScale
        }
    }

    public final class Coordinator {
        fileprivate var lastContent: Content?
        fileprivate var lastFont: UIFont?
        fileprivate var lastColor: UIColor?
        fileprivate var lastLines: Int?
        fileprivate var lastAlignment: NSTextAlignment?
        fileprivate var lastParserID: ObjectIdentifier?
        fileprivate var cachedSizingKey: SizingKey?
        fileprivate var cachedSize: CGSize?
    }
}

@available(iOS 13.0, *)
private extension BSAttributedText {
    init(builder: () -> [BSTextComponent]) {
        self.init(components: builder())
    }
}

// MARK: - SwiftUI Chainable Modifiers

@available(iOS 13.0, *)
public extension BSLabelView {
    func font(_ font: UIFont) -> BSLabelView {
        var copy = self
        copy.font = font
        return copy
    }

    func textColor(_ color: UIColor) -> BSLabelView {
        var copy = self
        copy.textColor = color
        return copy
    }

    func textAlignment(_ alignment: NSTextAlignment) -> BSLabelView {
        var copy = self
        copy.textAlignment = alignment
        return copy
    }

    func numberOfLines(_ lines: Int) -> BSLabelView {
        var copy = self
        copy.numberOfLines = lines
        return copy
    }

    func lineBreakMode(_ mode: NSLineBreakMode) -> BSLabelView {
        var copy = self
        copy.lineBreakMode = mode
        return copy
    }

    func truncationToken(_ token: NSAttributedString?) -> BSLabelView {
        var copy = self
        copy.truncationToken = token
        return copy
    }

    func expandable(_ config: BSTruncationConfig, onToggle: ((Bool) -> Void)? = nil) -> BSLabelView {
        var copy = self
        copy.expandableConfig = config
        copy.onExpandToggle = onToggle
        return copy
    }

    func displaysAsynchronously(_ enabled: Bool) -> BSLabelView {
        var copy = self
        copy.displaysAsynchronously = enabled
        return copy
    }

    func prefersExtendedRange(_ enabled: Bool) -> BSLabelView {
        var copy = self
        copy.prefersExtendedRange = enabled
        return copy
    }

    func adjustsFontForContentSizeCategory(_ enabled: Bool) -> BSLabelView {
        var copy = self
        copy.adjustsFontForContentSizeCategory = enabled
        return copy
    }

    func parser(_ parser: BSTextParsing?) -> BSLabelView {
        var copy = self
        copy.parser = parser
        return copy
    }

    func onHighlightTap(_ action: @escaping TextAction) -> BSLabelView {
        var copy = self
        copy.onHighlightTap = action
        return copy
    }

    func onTextTap(_ action: @escaping TextAction) -> BSLabelView {
        var copy = self
        copy.onTextTap = action
        return copy
    }

    func attachmentViewProvider(_ provider: (any BSAttachmentViewProvider)?) -> BSLabelView {
        var copy = self
        copy.attachmentViewProvider = provider
        return copy
    }

    func onAction(_ action: @escaping (BSHighlightAction, BSHighlightContext) -> Void) -> BSLabelView {
        var copy = self
        copy.onAction = action
        return copy
    }
}
