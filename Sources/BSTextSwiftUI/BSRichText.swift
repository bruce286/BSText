//
//  BSRichText.swift
//  BSTextSwiftUI
//
//  Second-generation SwiftUI rich-text view (`BSRichText`) with:
//  - First-frame synchronous `.firstTextBaseline` / `.lastTextBaseline` via `SwiftUI.Layout`
//  - Single-pass Dynamic Type scaling mapped through `BSDynamicTypeScaler`
//  - All four `ProposedViewSize` width boundary cases (`0`, `nil`, `.infinity`, finite)
//  - Overlay rendering for `@BSTextSwiftUIBuilder` `BSTextInlineAttachment` views
//

import SwiftUI
import UIKit
import CoreText
import os
import BSTextCore
import BSTextRender

/// Shared environment conversion helpers for `BSRichText` and `BSRichTextEditor`.
@available(iOS 16.0, *)
enum _BSTextSwiftUIEnvironment {
    static func uiContentSizeCategory(for dynamicTypeSize: DynamicTypeSize) -> UIContentSizeCategory {
        switch dynamicTypeSize {
        case .xSmall: return .extraSmall
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        case .xLarge: return .extraLarge
        case .xxLarge: return .extraExtraLarge
        case .xxxLarge: return .extraExtraExtraLarge
        case .accessibility1: return .accessibilityMedium
        case .accessibility2: return .accessibilityLarge
        case .accessibility3: return .accessibilityExtraLarge
        case .accessibility4: return .accessibilityExtraExtraLarge
        case .accessibility5: return .accessibilityExtraExtraExtraLarge
        @unknown default: return .large
        }
    }

    static func traitCollection(
        colorScheme: ColorScheme,
        displayScale: CGFloat,
        dynamicTypeSize: DynamicTypeSize
    ) -> UITraitCollection {
        let style: UIUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        let scale = displayScale > 0 && displayScale.isFinite ? displayScale : 1
        let base = UITraitCollection(traitsFrom: [
            UITraitCollection(userInterfaceStyle: style),
            UITraitCollection(displayScale: scale)
        ])
        let category = uiContentSizeCategory(for: dynamicTypeSize)
        return BSDynamicTypeScaler.traitCollection(base: base, contentSizeCategory: category)
    }

    static func renderContext(
        displayScale: CGFloat,
        colorScheme: ColorScheme,
        layoutDirection: LayoutDirection,
        dynamicTypeSize: DynamicTypeSize,
        prefersExtendedRange: Bool
    ) -> BSTextRenderContext {
        let scale = displayScale > 0 && displayScale.isFinite ? displayScale : 1
        let scheme: BSTextRenderContext.ColorScheme = colorScheme == .dark ? .dark : .light
        let dir: BSTextRenderContext.LayoutDirection = layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        let category = uiContentSizeCategory(for: dynamicTypeSize).rawValue
        return BSTextRenderContext(
            displayScale: scale,
            colorScheme: scheme,
            layoutDirection: dir,
            contentSizeCategory: category,
            prefersExtendedRange: prefersExtendedRange
        )
    }

    static func uiFont(for font: Font?, traitCollection: UITraitCollection) -> UIFont {
        guard let font = font else {
            return UIFont.preferredFont(forTextStyle: .body, compatibleWith: traitCollection)
        }
        let textStyle: UIFont.TextStyle
        switch font {
        case .largeTitle: textStyle = .largeTitle
        case .title: textStyle = .title1
        case .title2: textStyle = .title2
        case .title3: textStyle = .title3
        case .headline: textStyle = .headline
        case .subheadline: textStyle = .subheadline
        case .body: textStyle = .body
        case .callout: textStyle = .callout
        case .footnote: textStyle = .footnote
        case .caption: textStyle = .caption1
        case .caption2: textStyle = .caption2
        default: textStyle = .body
        }
        return UIFont.preferredFont(forTextStyle: textStyle, compatibleWith: traitCollection)
    }

    static func nsTextAlignment(
        for alignment: TextAlignment,
        layoutDirection: LayoutDirection
    ) -> NSTextAlignment {
        switch alignment {
        case .leading:
            return layoutDirection == .rightToLeft ? .right : .left
        case .center:
            return .center
        case .trailing:
            return layoutDirection == .rightToLeft ? .left : .right
        }
    }

    static func resolveContainerWidth(
        from proposal: ProposedViewSize,
        scale: CGFloat
    ) -> (targetWidth: CGFloat, isUnbounded: Bool) {
        let resolvedScale = scale > 0 && scale.isFinite ? scale : 1
        guard let proposedWidth = proposal.width else {
            return (BSContainerSpec.maxSize.width, true)
        }
        if proposedWidth == 0 {
            return (0, false)
        }
        if !proposedWidth.isFinite || proposedWidth < 0 {
            return (BSContainerSpec.maxSize.width, true)
        }
        return (BSTextCoreUtilities.cgFloatPixelRound(proposedWidth, scale: resolvedScale), false)
    }

    static func applyingDefaultAttributes(
        to attr: NSAttributedString,
        defaultFont: UIFont?,
        defaultColor: UIColor?,
        lineSpacing: CGFloat?,
        alignment: NSTextAlignment
    ) -> NSAttributedString {
        guard attr.length > 0 else { return attr }
        let mutable = (attr.mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString(attributedString: attr)
        let fullRange = NSRange(location: 0, length: mutable.length)
        if let defaultFont = defaultFont {
            mutable.enumerateAttribute(.font, in: fullRange, options: []) { value, range, _ in
                if value == nil {
                    mutable.addAttribute(.font, value: defaultFont, range: range)
                }
            }
        }
        if let defaultColor = defaultColor {
            mutable.enumerateAttribute(.foregroundColor, in: fullRange, options: []) { value, range, _ in
                if value == nil {
                    mutable.addAttribute(.foregroundColor, value: defaultColor, range: range)
                }
            }
        }
        if let lineSpacing = lineSpacing {
            mutable.enumerateAttribute(.paragraphStyle, in: fullRange, options: []) { value, range, _ in
                let style = (value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle ?? NSMutableParagraphStyle()
                style.lineSpacing = lineSpacing
                style.alignment = alignment
                mutable.addAttribute(.paragraphStyle, value: style, range: range)
            }
        } else {
            mutable.enumerateAttribute(.paragraphStyle, in: fullRange, options: []) { value, range, _ in
                if value == nil {
                    let style = NSMutableParagraphStyle()
                    style.alignment = alignment
                    mutable.addAttribute(.paragraphStyle, value: style, range: range)
                } else if let existing = value as? NSParagraphStyle, existing.alignment == .natural {
                    let style = (existing.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
                    style.alignment = alignment
                    mutable.addAttribute(.paragraphStyle, value: style, range: range)
                }
            }
        }
        return (mutable.copy() as? NSAttributedString) ?? mutable
    }
}

/// Second-generation SwiftUI rich-text view backed by `BSLabel` and `BSLayoutSnapshot`.
@available(iOS 16.0, *)
public struct BSRichText: View {

    fileprivate enum Source {
        case plain(String)
        case document(BSTextDocument)
        case attributed(NSAttributedString)
        case snapshot(BSLayoutSnapshot)
    }

    @Environment(\.font) private var envFont
    @Environment(\.lineLimit) private var envLineLimit
    @Environment(\.multilineTextAlignment) private var envAlignment
    @Environment(\.dynamicTypeSize) private var envDynamicTypeSize
    @Environment(\.layoutDirection) private var envLayoutDirection
    @Environment(\.colorScheme) private var envColorScheme
    @Environment(\.displayScale) private var envDisplayScale

    @State private var measuredAttachmentSizes: [BSAttachmentID: CGSize] = [:]
    @State private var measurementPass: Int = 0

    private let source: Source
    private let attachments: [BSTextInlineAttachmentEntry]

    private var explicitFont: UIFont?
    private var explicitColor: UIColor?
    private var explicitLineSpacing: CGFloat?
    private var truncationToken: NSAttributedString?
    private var expandableConfig: BSTruncationConfig?
    private var onExpandToggle: ((Bool) -> Void)?
    private var onAction: ((BSHighlightAction, BSHighlightContext) -> Void)?
    private var accessibilityMode: BSAccessibilityMode = .automatic
    private var enableLinkCustomRotor: Bool = true
    private var adjustsFontForContentSizeCategory: Bool = true
    private var maximumDynamicTypePointSize: CGFloat?
    private var prefersExtendedRange: Bool = false

    public init(_ plainText: String) {
        self.source = .plain(plainText)
        self.attachments = []
    }

    public init(_ document: BSTextDocument, attachments: [BSTextInlineAttachmentEntry] = []) {
        self.source = .document(document)
        self.attachments = attachments
    }

    public init(_ attributed: AttributedString) {
        self.source = .attributed(attributed.bs.toNSAttributedString())
        self.attachments = []
    }

    public init(
        nsAttributedString: NSAttributedString,
        attachments: [BSTextInlineAttachmentEntry] = []
    ) {
        let copy = (nsAttributedString.copy() as? NSAttributedString) ?? nsAttributedString
        self.source = .attributed(copy)
        self.attachments = attachments
    }

    public init(snapshot: BSLayoutSnapshot) {
        self.source = .snapshot(snapshot)
        self.attachments = []
    }

    public init(@BSTextSwiftUIBuilder _ content: () -> BSTextSwiftUIBuiltContent) {
        let built = content()
        self.source = .attributed(built.attributedText)
        self.attachments = built.attachments
    }

    public var body: some View {
        let traits = resolvedTraitCollection
        let resolvedText = buildResolvedAttributedText(traitCollection: traits)
        let alignment = _BSTextSwiftUIEnvironment.nsTextAlignment(
            for: envAlignment,
            layoutDirection: envLayoutDirection
        )
        let lineLimit = max(0, envLineLimit ?? 0)
        let metrics = _BSTextSwiftUIEnvironment.renderContext(
            displayScale: envDisplayScale,
            colorScheme: envColorScheme,
            layoutDirection: envLayoutDirection,
            dynamicTypeSize: envDynamicTypeSize,
            prefersExtendedRange: prefersExtendedRange
        )
        let token = effectiveTruncationToken(
            defaultFont: resolvedDefaultFont(traitCollection: traits),
            defaultColor: explicitColor ?? UIColor.label
        )
        let fixedSnapshot = extractSnapshot()
        let measurement = _BSTextMeasurementSpec(
            fixedSnapshot: fixedSnapshot,
            attributedText: resolvedText,
            lineLimit: lineLimit,
            metrics: metrics,
            truncationToken: token,
            tokenFingerprint: Self.tokenFingerprint(token),
            displayScale: envDisplayScale
        )

        let labelView = _BSTextLabelRepresentable(
            sourceSnapshot: fixedSnapshot,
            attributedText: resolvedText,
            textAlignment: alignment,
            numberOfLines: lineLimit,
            layoutDirection: envLayoutDirection,
            truncationToken: token,
            expandableConfig: expandableConfig,
            onExpandToggle: onExpandToggle,
            onAction: onAction,
            accessibilityMode: accessibilityMode,
            enableLinkCustomRotor: enableLinkCustomRotor,
            maximumDynamicTypePointSize: maximumDynamicTypePointSize,
            prefersExtendedRange: prefersExtendedRange
        )

        return _BSTextBaselineLayout(measurement: measurement) {
            if attachments.isEmpty {
                labelView
            } else {
                ZStack(alignment: .topLeading) {
                    labelView
                    _BSTextAttachmentOverlay(
                        attachments: attachments,
                        measurement: measurement,
                        measuredSizes: measuredAttachmentSizes
                    )
                }
            }
        }
        .onPreferenceChange(_BSAttachmentSizePreferenceKey.self) { newSizes in
            guard measurementPass < 2, !newSizes.isEmpty else { return }
            var updated = measuredAttachmentSizes
            var changed = false
            for entry in attachments where entry.fixedSize == nil {
                guard let measured = newSizes[entry.id],
                      measured.width.isFinite,
                      measured.height.isFinite,
                      measured.width >= 0,
                      measured.height >= 0 else {
                    continue
                }
                if let existing = updated[entry.id] {
                    if abs(existing.width - measured.width) > 0.25 ||
                        abs(existing.height - measured.height) > 0.25 {
                        updated[entry.id] = measured
                        changed = true
                    }
                } else {
                    let placeholder = BSTextInlineAttachment<EmptyView>.defaultPlaceholderSize
                    if abs(placeholder.width - measured.width) > 0.25 ||
                        abs(placeholder.height - measured.height) > 0.25 {
                        updated[entry.id] = measured
                        changed = true
                    }
                }
            }
            if changed {
                measuredAttachmentSizes = updated
                measurementPass += 1
            }
        }
    }

    private func extractSnapshot() -> BSLayoutSnapshot? {
        if case .snapshot(let s) = source {
            return s
        }
        return nil
    }

    private var resolvedTraitCollection: UITraitCollection {
        _BSTextSwiftUIEnvironment.traitCollection(
            colorScheme: envColorScheme,
            displayScale: envDisplayScale,
            dynamicTypeSize: envDynamicTypeSize
        )
    }

    private func unscaledDefaultFont(traitCollection: UITraitCollection) -> UIFont {
        explicitFont ?? _BSTextSwiftUIEnvironment.uiFont(for: envFont, traitCollection: traitCollection)
    }

    private func resolvedDefaultFont(traitCollection: UITraitCollection) -> UIFont {
        let baseDefaultFont = unscaledDefaultFont(traitCollection: traitCollection)
        if adjustsFontForContentSizeCategory {
            return BSDynamicTypeScaler.scaledFont(
                baseDefaultFont,
                traitCollection: traitCollection,
                maximumPointSize: maximumDynamicTypePointSize
            )
        }
        return baseDefaultFont
    }

    private func effectiveTruncationToken(defaultFont: UIFont, defaultColor: UIColor) -> NSAttributedString? {
        if let token = truncationToken {
            return token
        }
        guard let config = expandableConfig else {
            return nil
        }
        let title = config.isExpanded ? (config.lessText ?? "") : config.moreText
        guard !title.isEmpty else { return nil }
        let prefix = config.isExpanded ? " " : config.ellipsis
        return config.makeTokenAttributedString(
            title: title,
            prefix: prefix,
            baseFont: defaultFont,
            baseColor: defaultColor,
            onTap: { _ in }
        )
    }

    private func buildResolvedAttributedText(traitCollection: UITraitCollection) -> NSAttributedString {
        let baseDefaultFont = unscaledDefaultFont(traitCollection: traitCollection)
        let resolvedDefaultFont = resolvedDefaultFont(traitCollection: traitCollection)
        let resolvedColor = explicitColor ?? UIColor.label
        let alignment = _BSTextSwiftUIEnvironment.nsTextAlignment(
            for: envAlignment,
            layoutDirection: envLayoutDirection
        )

        let raw: NSAttributedString
        switch source {
        case .plain(let str):
            raw = NSAttributedString(string: str, attributes: [
                .font: resolvedDefaultFont,
                .foregroundColor: resolvedColor
            ])
        case .document(let doc):
            raw = doc.toNSAttributedString(traitCollection: traitCollection)
        case .attributed(let attr):
            raw = attr
        case .snapshot:
            return NSAttributedString()
        }

        // Fill missing fonts with the *unscaled* base font so the single scaling pass below never double-scales.
        let defaultFontForFill: UIFont
        if case .plain = source {
            defaultFontForFill = resolvedDefaultFont
        } else {
            defaultFontForFill = baseDefaultFont
        }

        let withDefaults = _BSTextSwiftUIEnvironment.applyingDefaultAttributes(
            to: raw,
            defaultFont: defaultFontForFill,
            defaultColor: resolvedColor,
            lineSpacing: explicitLineSpacing,
            alignment: alignment
        )

        let scaled: NSAttributedString
        if case .plain = source {
            // Plain text already uses `resolvedDefaultFont` (single-pass scaled).
            scaled = withDefaults
        } else if adjustsFontForContentSizeCategory {
            scaled = BSDynamicTypeScaler.scaledAttributedString(
                withDefaults,
                traitCollection: traitCollection,
                defaultFont: baseDefaultFont,
                maximumPointSize: maximumDynamicTypePointSize
            )
        } else {
            scaled = withDefaults
        }

        if attachments.isEmpty || measuredAttachmentSizes.isEmpty {
            return scaled
        }
        return Self.applyingMeasuredAttachmentSizes(
            to: scaled,
            attachments: attachments,
            measuredSizes: measuredAttachmentSizes
        )
    }

    private static func applyingMeasuredAttachmentSizes(
        to source: NSAttributedString,
        attachments: [BSTextInlineAttachmentEntry],
        measuredSizes: [BSAttachmentID: CGSize]
    ) -> NSAttributedString {
        let entryByID = Dictionary(uniqueKeysWithValues: attachments.map { ($0.id, $0) })
        let specKey = NSAttributedString.Key("BSTextAttachmentSpec")
        let delegateKey = NSAttributedString.Key(rawValue: kCTRunDelegateAttributeName as String)
        let mutable = (source.mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString(attributedString: source)
        let fullRange = NSRange(location: 0, length: mutable.length)
        mutable.enumerateAttribute(specKey, in: fullRange, options: []) { value, range, _ in
            guard let spec = value as? BSAttachmentSpec,
                  let entry = entryByID[spec.id],
                  entry.fixedSize == nil,
                  let measured = measuredSizes[spec.id] else {
                return
            }
            var updatedSpec = spec
            updatedSpec.size = BSSize(measured)
            let delegate = TextRunDelegate()
            delegate.width = measured.width
            delegate.ascent = max(0, measured.height + entry.baselineOffset)
            delegate.descent = max(0, -entry.baselineOffset)
            mutable.addAttributes([
                specKey: updatedSpec,
                delegateKey: delegate.ctRunDelegate
            ], range: range)
        }
        return (mutable.copy() as? NSAttributedString) ?? mutable
    }

    private static func tokenFingerprint(_ token: NSAttributedString?) -> UInt64 {
        guard let token = token, token.length > 0 else { return 0 }
        var hasher = Hasher()
        hasher.combine(token.string)
        hasher.combine(token.length)
        return UInt64(bitPattern: Int64(hasher.finalize()))
    }
}

// MARK: - Chainable Modifiers

@available(iOS 16.0, *)
public extension BSRichText {
    func bsFont(_ font: UIFont) -> BSRichText {
        var copy = self
        copy.explicitFont = font
        return copy
    }

    func textColor(_ color: UIColor) -> BSRichText {
        var copy = self
        copy.explicitColor = color
        return copy
    }

    func foregroundColor(_ color: Color) -> BSRichText {
        var copy = self
        copy.explicitColor = UIColor(color)
        return copy
    }

    func lineSpacing(_ spacing: CGFloat) -> BSRichText {
        var copy = self
        copy.explicitLineSpacing = spacing
        return copy
    }

    func truncationToken(_ token: NSAttributedString?) -> BSRichText {
        var copy = self
        copy.truncationToken = token
        return copy
    }

    func expandable(_ config: BSTruncationConfig, onToggle: ((Bool) -> Void)? = nil) -> BSRichText {
        var copy = self
        copy.expandableConfig = config
        copy.onExpandToggle = onToggle
        return copy
    }

    func onAction(_ action: @escaping (BSHighlightAction, BSHighlightContext) -> Void) -> BSRichText {
        var copy = self
        copy.onAction = action
        return copy
    }

    func accessibilityMode(_ mode: BSAccessibilityMode) -> BSRichText {
        var copy = self
        copy.accessibilityMode = mode
        return copy
    }

    func enableLinkCustomRotor(_ enabled: Bool) -> BSRichText {
        var copy = self
        copy.enableLinkCustomRotor = enabled
        return copy
    }

    func adjustsFontForContentSizeCategory(_ enabled: Bool) -> BSRichText {
        var copy = self
        copy.adjustsFontForContentSizeCategory = enabled
        return copy
    }

    func maximumDynamicTypePointSize(_ maxSize: CGFloat?) -> BSRichText {
        var copy = self
        copy.maximumDynamicTypePointSize = maxSize
        return copy
    }

    func prefersExtendedRange(_ enabled: Bool) -> BSRichText {
        var copy = self
        copy.prefersExtendedRange = enabled
        return copy
    }
}

// MARK: - Baseline Layout

@available(iOS 16.0, *)
private struct _BSTextMeasurementSpec: Sendable {
    let fixedSnapshot: BSLayoutSnapshot?
    private let attributedTextStorage: OSAllocatedUnfairLock<NSAttributedString>
    let lineLimit: Int
    let metrics: BSTextRenderContext
    private let truncationTokenStorage: OSAllocatedUnfairLock<NSAttributedString?>
    let tokenFingerprint: UInt64
    let displayScale: CGFloat

    init(
        fixedSnapshot: BSLayoutSnapshot?,
        attributedText: NSAttributedString,
        lineLimit: Int,
        metrics: BSTextRenderContext,
        truncationToken: NSAttributedString?,
        tokenFingerprint: UInt64,
        displayScale: CGFloat
    ) {
        self.fixedSnapshot = fixedSnapshot
        let textCopy = (attributedText.copy() as? NSAttributedString) ?? attributedText
        self.attributedTextStorage = OSAllocatedUnfairLock(uncheckedState: textCopy)
        self.lineLimit = lineLimit
        self.metrics = metrics
        let tokenCopy = truncationToken.map { ($0.copy() as? NSAttributedString) ?? $0 }
        self.truncationTokenStorage = OSAllocatedUnfairLock(uncheckedState: tokenCopy)
        self.tokenFingerprint = tokenFingerprint
        self.displayScale = displayScale
    }

    var isSnapshotMode: Bool {
        fixedSnapshot != nil
    }

    func snapshot(for proposal: ProposedViewSize) -> BSLayoutSnapshot {
        if let fixed = fixedSnapshot {
            return fixed
        }
        let (targetWidth, _) = _BSTextSwiftUIEnvironment.resolveContainerWidth(
            from: proposal,
            scale: displayScale
        )
        let container = BSContainerSpec(
            size: CGSize(width: targetWidth, height: BSContainerSpec.maxSize.height),
            insets: .zero,
            maximumNumberOfRows: lineLimit,
            truncationType: truncationTokenStorage.withLockUnchecked { $0 != nil } ? .end : (lineLimit > 0 ? .end : .none),
            truncationTokenFingerprint: tokenFingerprint
        )
        let text = attributedTextStorage.withLockUnchecked { $0 }
        let token = truncationTokenStorage.withLockUnchecked { $0 }
        return BSLayoutCache.shared.snapshot(
            for: text,
            container: container,
            metrics: metrics,
            truncationToken: token
        )
    }
}

@available(iOS 16.0, *)
private struct _BSTextBaselineLayout: Layout {
    let measurement: _BSTextMeasurementSpec

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let snapshot = measurement.snapshot(for: proposal)
        if measurement.isSnapshotMode {
            return CGSize(
                width: ceil(snapshot.textBoundingSize.width),
                height: ceil(snapshot.textBoundingSize.height)
            )
        }
        let (targetWidth, isUnbounded) = _BSTextSwiftUIEnvironment.resolveContainerWidth(
            from: proposal,
            scale: measurement.displayScale
        )
        let bounding = snapshot.textBoundingSize
        let width = isUnbounded ? ceil(bounding.width) : ceil(min(bounding.width, targetWidth))
        return CGSize(width: width, height: ceil(bounding.height))
    }

    func explicitAlignment(
        of guide: VerticalAlignment,
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGFloat? {
        guard guide == .firstTextBaseline || guide == .lastTextBaseline else {
            return nil
        }
        let effectiveProposal: ProposedViewSize
        if measurement.isSnapshotMode {
            effectiveProposal = proposal
        } else {
            effectiveProposal = ProposedViewSize(width: bounds.width, height: nil)
        }
        let snapshot = measurement.snapshot(for: effectiveProposal)
        if guide == .firstTextBaseline {
            return snapshot.firstLineBaselineY.map { bounds.minY + $0 }
        }
        return snapshot.lastLineBaselineY.map { bounds.minY + $0 }
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let subProposal = ProposedViewSize(width: bounds.width, height: bounds.height)
        for subview in subviews {
            subview.place(at: bounds.origin, anchor: .topLeading, proposal: subProposal)
        }
    }
}

// MARK: - Attachment Overlay

@available(iOS 16.0, *)
private struct _BSAttachmentSizePreferenceKey: PreferenceKey {
    static let defaultValue: [BSAttachmentID: CGSize] = [:]

    static func reduce(value: inout [BSAttachmentID: CGSize], nextValue: () -> [BSAttachmentID: CGSize]) {
        for (id, size) in nextValue() {
            value[id] = size
        }
    }
}

@available(iOS 16.0, *)
private struct _BSTextAttachmentOverlay: View {
    let attachments: [BSTextInlineAttachmentEntry]
    let measurement: _BSTextMeasurementSpec
    let measuredSizes: [BSAttachmentID: CGSize]

    var body: some View {
        let entryByID = Dictionary(uniqueKeysWithValues: attachments.map { ($0.id, $0) })
        GeometryReader { proxy in
            let snapshot = measurement.snapshot(for: ProposedViewSize(width: proxy.size.width, height: nil))
            ZStack(alignment: .topLeading) {
                ForEach(snapshot.attachments, id: \.attachmentIndex) { placement in
                    if let id = placement.id, let entry = entryByID[id] {
                        let resolvedSize = entry.fixedSize ?? measuredSizes[id]
                        if let size = resolvedSize {
                            entry.makeView()
                                .frame(width: size.width, height: size.height)
                                .offset(x: placement.rect.minX, y: placement.rect.minY)
                        } else {
                            entry.makeView()
                                .fixedSize()
                                .background(
                                    GeometryReader { itemProxy in
                                        Color.clear.preference(
                                            key: _BSAttachmentSizePreferenceKey.self,
                                            value: [id: itemProxy.size]
                                        )
                                    }
                                )
                                .offset(x: placement.rect.minX, y: placement.rect.minY)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Internal BSLabel Representable

@available(iOS 16.0, *)
private struct _BSTextLabelRepresentable: UIViewRepresentable {
    let sourceSnapshot: BSLayoutSnapshot?
    let attributedText: NSAttributedString
    let textAlignment: NSTextAlignment
    let numberOfLines: Int
    let layoutDirection: LayoutDirection
    let truncationToken: NSAttributedString?
    let expandableConfig: BSTruncationConfig?
    let onExpandToggle: ((Bool) -> Void)?
    let onAction: ((BSHighlightAction, BSHighlightContext) -> Void)?
    let accessibilityMode: BSAccessibilityMode
    let enableLinkCustomRotor: Bool
    let maximumDynamicTypePointSize: CGFloat?
    let prefersExtendedRange: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> BSLabel {
        let label = BSLabel()
        label.textContainerInset = .zero
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        // Scaling is already performed once in `BSRichText.buildResolvedAttributedText` using SwiftUI's DynamicTypeSize.
        label.adjustsFontForContentSizeCategory = false
        apply(to: label, coordinator: context.coordinator, force: true)
        return label
    }

    func updateUIView(_ uiView: BSLabel, context: Context) {
        apply(to: uiView, coordinator: context.coordinator, force: false)
    }

    private func apply(to label: BSLabel, coordinator: Coordinator, force: Bool) {
        if force || label.accessibilityMode != accessibilityMode {
            label.accessibilityMode = accessibilityMode
        }
        if force || label.enableLinkCustomRotor != enableLinkCustomRotor {
            label.enableLinkCustomRotor = enableLinkCustomRotor
        }
        if force || label.maximumDynamicTypePointSize != maximumDynamicTypePointSize {
            label.maximumDynamicTypePointSize = maximumDynamicTypePointSize
        }
        if let asyncLayer = label.layer as? TextAsyncLayer, force || asyncLayer.prefersExtendedRange != prefersExtendedRange {
            asyncLayer.prefersExtendedRange = prefersExtendedRange
        }
        let semantic: UISemanticContentAttribute = layoutDirection == .rightToLeft ? .forceRightToLeft : .unspecified
        if force || label.semanticContentAttribute != semantic {
            label.semanticContentAttribute = semantic
        }
        if force || label.numberOfLines != numberOfLines {
            label.numberOfLines = numberOfLines
        }
        if force || label.textAlignment != textAlignment {
            label.textAlignment = textAlignment
        }
        label.onAction = onAction

        if let snapshot = sourceSnapshot {
            if force || coordinator.lastSnapshotID != snapshot.id {
                let container = Self.makeTextContainer(from: snapshot.container)
                if let layout = TextLayout(
                    snapshot: snapshot,
                    container: container,
                    text: NSAttributedString(),
                    range: NSRange(location: 0, length: 0)
                ) {
                    label.ignoreCommonProperties = true
                    label.textLayout = layout
                }
                coordinator.lastSnapshotID = snapshot.id
                coordinator.lastAttributedText = nil
            }
            return
        }

        coordinator.lastSnapshotID = nil
        let textChanged = force || !(coordinator.lastAttributedText?.isEqual(to: attributedText) ?? false)
        if textChanged {
            label.ignoreCommonProperties = false
            if let expandableConfig = expandableConfig {
                label.bs.setExpandable(expandableConfig, text: attributedText, onToggle: onExpandToggle)
            } else {
                label.truncationToken = truncationToken
                label.attributedText = attributedText
            }
            coordinator.lastAttributedText = attributedText
        }
    }

    private static func makeTextContainer(from spec: BSContainerSpec) -> TextContainer {
        let container = TextContainer()
        container.size = spec.size
        container.insets = UIEdgeInsets(
            top: spec.insets.top,
            left: spec.insets.left,
            bottom: spec.insets.bottom,
            right: spec.insets.right
        )
        container.maximumNumberOfRows = spec.maximumNumberOfRows
        container.truncationType = spec.truncationType
        container.isVerticalForm = spec.isVerticalForm
        container.pathLineWidth = spec.pathLineWidth
        container.pathFillEvenOdd = spec.pathFillEvenOdd
        if let cgPath = spec.path {
            container.path = UIBezierPath(cgPath: cgPath)
        }
        let exclusions = spec.exclusionPaths
        if !exclusions.isEmpty {
            container.exclusionPaths = exclusions.map { UIBezierPath(cgPath: $0) }
        }
        return container
    }

    @MainActor
    final class Coordinator {
        var lastSnapshotID: UInt64?
        var lastAttributedText: NSAttributedString?
    }
}
