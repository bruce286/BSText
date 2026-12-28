//
//  BSLabel+BSTextNamespace.swift
//  BSTextRender
//
//  Kingfisher-style `.bs` shortcuts for `BSLabel`, backed directly by `package` stored
//  properties on `BSLabel` (no Objective-C associated objects).
//

import BSTextCore
import UIKit

private final class UncheckedBSLabelBox: @unchecked Sendable {
    weak var label: BSLabel?
    init(_ label: BSLabel) { self.label = label }
}

package final class BSLabelExpandState {
    var isExpanded: Bool
    var fullText: NSAttributedString
    var config: BSTruncationConfig
    var onToggle: ((Bool) -> Void)?

    init(isExpanded: Bool, fullText: NSAttributedString, config: BSTruncationConfig, onToggle: ((Bool) -> Void)?) {
        self.isExpanded = isExpanded
        self.fullText = fullText
        self.config = config
        self.onToggle = onToggle
    }
}

@MainActor
public extension BSTextWrapper where Base: BSLabel {
    @discardableResult
    func setText(@BSTextBuilder _ content: () -> [BSTextComponent]) -> BSTextWrapper<Base> {
        base.attributedText = BSAttributedText(content).build()
        return self
    }

    @discardableResult
    func setText(_ text: NSAttributedString, truncation: BSTruncationConfig? = nil) -> BSTextWrapper<Base> {
        if let truncation = truncation {
            return setExpandable(truncation, text: text)
        }
        base.attributedText = text
        return self
    }

    @discardableResult
    func setExpandable(
        _ config: BSTruncationConfig,
        text: NSAttributedString,
        onToggle: ((Bool) -> Void)? = nil
    ) -> BSTextWrapper<Base> {
        let state = BSLabelExpandState(
            isExpanded: config.isExpanded,
            fullText: text,
            config: config,
            onToggle: onToggle
        )
        base._expandState = state
        applyExpandState(state, to: base)
        return self
    }

    @discardableResult
    func applyParser(_ parser: BSTextParsing) -> BSTextWrapper<Base> {
        let mutable = (base.attributedText?.mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString(string: base.text ?? "")
        var selected: NSRange? = nil
        if parser.parse(mutable, selectedRange: &selected) {
            base.attributedText = mutable
        }
        return self
    }

    /// Computes layout cooperatively off the main thread and commits it only if no newer request superseded it.
    @discardableResult
    func setLayoutAsync(
        text: NSAttributedString,
        container: TextContainer,
        onComplete: (@MainActor @Sendable (TextLayout?) -> Void)? = nil
    ) -> Task<Void, Never> {
        let token = base._asyncLayoutToken &+ 1
        base._asyncLayoutToken = token

        let labelBox = UncheckedBSLabelBox(base)
        let textBox = UncheckedAttributedStringBox((text.copy() as? NSAttributedString) ?? text)
        return Task {
            let computed = await TextLayout.layoutAsync(container: container, textBox: textBox)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let label = labelBox.label else { return }
                guard label._asyncLayoutToken == token else { return }
                label.ignoreCommonProperties = true
                label.textLayout = computed
                onComplete?(computed)
            }
        }
    }

    /// Current expansion state when configured via `setExpandable`.
    var isExpanded: Bool {
        (base._expandState as? BSLabelExpandState)?.isExpanded ?? false
    }

    func toggleExpanded() {
        guard let state = base._expandState as? BSLabelExpandState else { return }
        state.isExpanded.toggle()
        applyExpandState(state, to: base)
        state.onToggle?(state.isExpanded)
    }

    private func applyExpandState(_ state: BSLabelExpandState, to label: BSLabel) {
        let baseFont = state.fullText._bs_font ?? label.font ?? UIFont.systemFont(ofSize: 15)
        let baseColor = state.fullText._bs_color ?? label.textColor

        if state.isExpanded {
            label.numberOfLines = 0
            label.truncationToken = nil
            if let lessText = state.config.lessText, !lessText.isEmpty {
                let copy = NSMutableAttributedString(attributedString: state.fullText)
                let lessToken = state.config.makeTokenAttributedString(
                    title: lessText,
                    prefix: " ",
                    baseFont: baseFont,
                    baseColor: baseColor
                ) { [weak label] _ in
                    guard let label = label else { return }
                    label.bs.toggleExpanded()
                }
                copy.append(lessToken)
                label.attributedText = copy
            } else {
                label.attributedText = state.fullText
            }
        } else {
            label.numberOfLines = state.config.collapsedLines
            let moreToken = state.config.makeTokenAttributedString(
                title: state.config.moreText,
                prefix: state.config.ellipsis,
                baseFont: baseFont,
                baseColor: baseColor
            ) { [weak label] _ in
                guard let label = label else { return }
                label.bs.toggleExpanded()
            }
            label.truncationToken = moreToken
            label.attributedText = state.fullText
        }
        label.invalidateIntrinsicContentSize()
    }
}
