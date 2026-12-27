import SwiftUI
import UIKit
import BSText

/// First-class SwiftUI wrapper around `BSText.BSLabel` with:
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

        static func == (lhs: Content, rhs: Content) -> Bool {
            switch (lhs, rhs) {
            case (.attributed(let a), .attributed(let b)):
                return a === b || a.isEqual(to: b)
            case (.plain(let a), .plain(let b)):
                return a == b
            case (.layout(let a), .layout(let b)):
                return a === b
            default:
                return false
            }
        }
    }

    @Environment(\.multilineTextAlignment) private var envAlignment
    @Environment(\.lineLimit) private var envLineLimit
    @Environment(\.layoutDirection) private var envLayoutDirection
    @Environment(\.sizeCategory) private var envSizeCategory

    private let content: Content
    private var font: UIFont?
    private var textColor: UIColor?
    private var textAlignment: NSTextAlignment?
    private var numberOfLines: Int?
    private var lineBreakMode: NSLineBreakMode
    private var truncationToken: NSAttributedString?
    private var expandableConfig: BSTruncationConfig?
    private var displaysAsynchronously: Bool
    private var adjustsFontForContentSizeCategory: Bool
    private var parser: BSTextParsing?
    private var onHighlightTap: TextAction?
    private var onTextTap: TextAction?
    private var onExpandToggle: ((Bool) -> Void)?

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

    public init(@BSTextBuilder _ builder: () -> [BSTextComponent]) {
        self.init(attributedText: BSAttributedText(builder: builder).build())
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    public func makeUIView(context: Context) -> BSText.BSLabel {
        let label = BSText.BSLabel()
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        apply(to: label, coordinator: context.coordinator, force: true)
        return label
    }

    public func updateUIView(_ uiView: BSText.BSLabel, context: Context) {
        apply(to: uiView, coordinator: context.coordinator, force: false)
    }

    @available(iOS 16.0, *)
    public func sizeThatFits(_ proposal: ProposedViewSize, uiView: BSText.BSLabel, context: Context) -> CGSize? {
        if case .layout(let layout) = content {
            return layout.textBoundingSize
        }

        let targetWidth: CGFloat
        if let proposedWidth = proposal.width, proposedWidth.isFinite, proposedWidth > 0 {
            targetWidth = TextUtilities.textCGFloat(pixelRound: proposedWidth)
        } else if let proposedWidth = proposal.width, proposedWidth == 0 {
            targetWidth = 0
        } else {
            targetWidth = TextContainer.textContainerMaxSize.width
        }

        let quantizedWidth = Int((targetWidth * 2).rounded())
        let cacheKey = SizingKey(
            content: content,
            width: quantizedWidth,
            lines: resolvedLineLimit,
            font: font,
            color: textColor,
            alignment: resolvedAlignment,
            lineBreakMode: lineBreakMode,
            parserID: parser.map { ObjectIdentifier($0) },
            hasExpandableConfig: expandableConfig != nil,
            sizeCategory: envSizeCategory
        )
        if let cached = context.coordinator.cachedSize, context.coordinator.cachedSizingKey == cacheKey {
            return cached
        }

        let measured = uiView.sizeThatFits(CGSize(width: targetWidth, height: TextContainer.textContainerMaxSize.height))
        let result = CGSize(
            width: ceil(min(measured.width, targetWidth)),
            height: ceil(measured.height)
        )
        context.coordinator.cachedSizingKey = cacheKey
        context.coordinator.cachedSize = result
        return result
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

    private func apply(to label: BSText.BSLabel, coordinator: Coordinator, force: Bool) {
        let contentChanged = force || coordinator.lastContent != content
        let lines = resolvedLineLimit
        let alignment = resolvedAlignment

        if force || label.displaysAsynchronously != displaysAsynchronously {
            label.displaysAsynchronously = displaysAsynchronously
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

        let currentParserID = parser.map { ObjectIdentifier($0) }
        let parserChanged = force || coordinator.lastParserID != currentParserID

        switch content {
        case .layout(let layout):
            if contentChanged {
                label.ignoreCommonProperties = true
                label.textLayout = layout
            }
        case .attributed(let attr):
            if contentChanged {
                label.ignoreCommonProperties = false
                if let expandableConfig = expandableConfig {
                    label.bs.setExpandable(expandableConfig, text: attr, onToggle: onExpandToggle)
                } else {
                    label.truncationToken = truncationToken
                    label.attributedText = attr
                }
                // Only override font/color if explicitly supplied AND text has none at index 0.
                if let font = font, attr.bs_font == nil {
                    label.font = font
                }
                if let textColor = textColor, attr.bs_color == nil {
                    label.textColor = textColor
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
        let parserID: ObjectIdentifier?
        let hasExpandableConfig: Bool
        let sizeCategory: ContentSizeCategory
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
}
