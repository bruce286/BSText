//
//  BSRichTextEditor.swift
//  BSTextSwiftUI
//
//  Second-generation SwiftUI rich-text editor (`BSRichTextEditor`) backed by
//  `BSTextView` with bidirectional `String` / `BSTextDocument` bindings, FocusState sync,
//  IME marked-text protection, `.scrollDisabled` auto-sizing, and RFC-04 modifiers.
//

import SwiftUI
import UIKit
import os
import BSTextCore
import BSTextRender
import BSTextEditor

/// Second-generation SwiftUI editor backed by `BSTextView`.
@available(iOS 16.0, *)
public struct BSRichTextEditor: View {

    fileprivate enum ContentMode {
        case plain(Binding<String>)
        case document(Binding<BSTextDocument>)
    }

    fileprivate enum FocusTarget {
        case none
        case focusState(FocusState<Bool>.Binding)
        case binding(Binding<Bool>)

        var wrappedValue: Bool {
            switch self {
            case .none:
                return false
            case .focusState(let focus):
                return focus.wrappedValue
            case .binding(let binding):
                return binding.wrappedValue
            }
        }

        var isActive: Bool {
            if case .none = self { return false }
            return true
        }

        func set(_ value: Bool) {
            switch self {
            case .none:
                break
            case .focusState(let focus):
                if focus.wrappedValue != value {
                    focus.wrappedValue = value
                }
            case .binding(let binding):
                if binding.wrappedValue != value {
                    binding.wrappedValue = value
                }
            }
        }
    }

    @Environment(\.font) private var envFont
    @Environment(\.multilineTextAlignment) private var envAlignment
    @Environment(\.dynamicTypeSize) private var envDynamicTypeSize
    @Environment(\.layoutDirection) private var envLayoutDirection
    @Environment(\.colorScheme) private var envColorScheme
    @Environment(\.displayScale) private var envDisplayScale
    @Environment(\.isEnabled) private var envIsEnabled
    @Environment(\.isScrollEnabled) private var envIsScrollEnabled

    private let contentMode: ContentMode
    private var explicitFont: UIFont?
    private var explicitColor: UIColor?
    private var placeholderText: String?
    private var placeholderColor: UIColor?
    private var focusTarget: FocusTarget = .none
    private var onSelectionChange: ((NSRange) -> Void)?
    private var incrementalParser: (any BSTextIncrementalParser)?
    private var onTextChange: ((String) -> Void)?
    private var onAction: ((BSHighlightAction, BSHighlightContext) -> Void)?
    private var keyboardAvoidanceMode: BSKeyboardAvoidanceMode = .layoutGuide
    private var undoCoalesceInterval: TimeInterval = 0.45
    private var prefersExtendedRange: Bool = false

    public init(text: Binding<String>, placeholder: String? = nil) {
        self.contentMode = .plain(text)
        self.placeholderText = placeholder
    }

    public init(document: Binding<BSTextDocument>, placeholder: String? = nil) {
        self.contentMode = .document(document)
        self.placeholderText = placeholder
    }

    public var body: some View {
        let traits = _BSTextSwiftUIEnvironment.traitCollection(
            colorScheme: envColorScheme,
            displayScale: envDisplayScale,
            dynamicTypeSize: envDynamicTypeSize
        )
        let baseFont = explicitFont ?? _BSTextSwiftUIEnvironment.uiFont(for: envFont, traitCollection: traits)
        let resolvedFont = BSDynamicTypeScaler.scaledFont(baseFont, traitCollection: traits)
        let resolvedColor = explicitColor ?? UIColor.label
        let alignment = _BSTextSwiftUIEnvironment.nsTextAlignment(
            for: envAlignment,
            layoutDirection: envLayoutDirection
        )
        let metrics = _BSTextSwiftUIEnvironment.renderContext(
            displayScale: envDisplayScale,
            colorScheme: envColorScheme,
            layoutDirection: envLayoutDirection,
            dynamicTypeSize: envDynamicTypeSize,
            prefersExtendedRange: prefersExtendedRange
        )

        return _BSTextEditorRepresentable(
            contentMode: contentMode,
            font: resolvedFont,
            textColor: resolvedColor,
            textAlignment: alignment,
            isEditable: envIsEnabled,
            isScrollEnabled: envIsScrollEnabled,
            layoutDirection: envLayoutDirection,
            traitCollection: traits,
            metrics: metrics,
            placeholderText: placeholderText,
            placeholderColor: placeholderColor,
            focusTarget: focusTarget,
            onSelectionChange: onSelectionChange,
            incrementalParser: incrementalParser,
            onTextChange: onTextChange,
            onAction: onAction,
            keyboardAvoidanceMode: keyboardAvoidanceMode,
            undoCoalesceInterval: undoCoalesceInterval,
            prefersExtendedRange: prefersExtendedRange
        )
    }
}

// MARK: - Chainable Modifiers

@available(iOS 16.0, *)
public extension BSRichTextEditor {
    func bsFont(_ font: UIFont) -> BSRichTextEditor {
        var copy = self
        copy.explicitFont = font
        return copy
    }

    func textColor(_ color: UIColor) -> BSRichTextEditor {
        var copy = self
        copy.explicitColor = color
        return copy
    }

    func placeholder(_ text: String?, color: UIColor? = nil) -> BSRichTextEditor {
        var copy = self
        copy.placeholderText = text
        copy.placeholderColor = color
        return copy
    }

    func focused(_ condition: FocusState<Bool>.Binding) -> BSRichTextEditor {
        var copy = self
        copy.focusTarget = .focusState(condition)
        return copy
    }

    func bsFocused(_ isFocused: Binding<Bool>) -> BSRichTextEditor {
        var copy = self
        copy.focusTarget = .binding(isFocused)
        return copy
    }

    func onSelectionChange(_ action: @escaping (NSRange) -> Void) -> BSRichTextEditor {
        var copy = self
        copy.onSelectionChange = action
        return copy
    }

    func incrementalParser(_ parser: (any BSTextIncrementalParser)?) -> BSRichTextEditor {
        var copy = self
        copy.incrementalParser = parser
        return copy
    }

    func onTextChange(_ action: @escaping (String) -> Void) -> BSRichTextEditor {
        var copy = self
        copy.onTextChange = action
        return copy
    }

    func onAction(_ action: @escaping (BSHighlightAction, BSHighlightContext) -> Void) -> BSRichTextEditor {
        var copy = self
        copy.onAction = action
        return copy
    }

    func keyboardAvoidanceMode(_ mode: BSKeyboardAvoidanceMode) -> BSRichTextEditor {
        var copy = self
        copy.keyboardAvoidanceMode = mode
        return copy
    }

    func undoCoalesceInterval(_ interval: TimeInterval) -> BSRichTextEditor {
        var copy = self
        copy.undoCoalesceInterval = interval
        return copy
    }

    func prefersExtendedRange(_ enabled: Bool) -> BSRichTextEditor {
        var copy = self
        copy.prefersExtendedRange = enabled
        return copy
    }
}

// MARK: - Internal UIViewRepresentable

@available(iOS 16.0, *)
private struct _BSTextEditorRepresentable: UIViewRepresentable {
    let contentMode: BSRichTextEditor.ContentMode
    let font: UIFont
    let textColor: UIColor
    let textAlignment: NSTextAlignment
    let isEditable: Bool
    let isScrollEnabled: Bool
    let layoutDirection: LayoutDirection
    let traitCollection: UITraitCollection
    let metrics: BSTextRenderContext
    let placeholderText: String?
    let placeholderColor: UIColor?
    let focusTarget: BSRichTextEditor.FocusTarget
    let onSelectionChange: ((NSRange) -> Void)?
    let incrementalParser: (any BSTextIncrementalParser)?
    let onTextChange: ((String) -> Void)?
    let onAction: ((BSHighlightAction, BSHighlightContext) -> Void)?
    let keyboardAvoidanceMode: BSKeyboardAvoidanceMode
    let undoCoalesceInterval: TimeInterval
    let prefersExtendedRange: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> BSTextView {
        let textView = BSTextView()
        textView.delegate = context.coordinator
        configure(textView, coordinator: context.coordinator, force: true)
        return textView
    }

    func updateUIView(_ uiView: BSTextView, context: Context) {
        context.coordinator.parent = self
        configure(uiView, coordinator: context.coordinator, force: false)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: BSTextView, context: Context) -> CGSize? {
        if isScrollEnabled && proposal.height != nil {
            return nil
        }

        let (targetWidth, isUnbounded) = _BSTextSwiftUIEnvironment.resolveContainerWidth(
            from: proposal,
            scale: metrics.displayScale
        )
        let insets = uiView.textContainerInset
        let sourceText: NSAttributedString
        switch contentMode {
        case .plain(let binding):
            sourceText = NSAttributedString(
                string: binding.wrappedValue,
                attributes: [
                    .font: font,
                    .foregroundColor: textColor
                ]
            )
        case .document(let binding):
            let converted = binding.wrappedValue.toNSAttributedString(traitCollection: traitCollection)
            sourceText = _BSTextSwiftUIEnvironment.applyingDefaultAttributes(
                to: converted,
                defaultFont: font,
                defaultColor: textColor,
                lineSpacing: nil,
                alignment: textAlignment
            )
        }

        let container = BSContainerSpec(
            size: CGSize(width: targetWidth, height: BSContainerSpec.maxSize.height),
            insets: BSTextEdgeInsets(
                top: insets.top,
                left: insets.left,
                bottom: insets.bottom,
                right: insets.right
            ),
            maximumNumberOfRows: 0
        )
        let snapshot = BSLayoutCache.shared.snapshot(
            for: sourceText,
            container: container,
            metrics: metrics
        )
        let bounding = snapshot.textBoundingSize
        let measuredWidth = isUnbounded ? ceil(bounding.width) : targetWidth
        let minHeight = ceil(font.lineHeight + insets.top + insets.bottom)
        let measuredHeight = max(ceil(bounding.height), minHeight)
        return CGSize(width: measuredWidth, height: measuredHeight)
    }

    private func configure(_ textView: BSTextView, coordinator: Coordinator, force: Bool) {
        if force || textView.isEditable != isEditable {
            textView.isEditable = isEditable
        }
        if force || textView.isScrollEnabled != isScrollEnabled {
            textView.isScrollEnabled = isScrollEnabled
        }
        if force || textView.prefersExtendedRange != prefersExtendedRange {
            textView.prefersExtendedRange = prefersExtendedRange
        }
        if force || textView.keyboardAvoidanceMode != keyboardAvoidanceMode {
            textView.keyboardAvoidanceMode = keyboardAvoidanceMode
        }
        if force || textView.undoCoalesceInterval != undoCoalesceInterval {
            textView.undoCoalesceInterval = undoCoalesceInterval
        }
        if force || textView.font != font {
            textView.font = font
        }
        if force || textView.textColor != textColor {
            textView.textColor = textColor
        }
        if force || textView.textAlignment != textAlignment {
            textView.textAlignment = textAlignment
        }
        let semantic: UISemanticContentAttribute = layoutDirection == .rightToLeft ? .forceRightToLeft : .unspecified
        if force || textView.semanticContentAttribute != semantic {
            textView.semanticContentAttribute = semantic
        }
        if force || textView.placeholderText != placeholderText {
            textView.placeholderText = placeholderText
        }
        if let placeholderColor = placeholderColor, force || textView.placeholderTextColor != placeholderColor {
            textView.placeholderTextColor = placeholderColor
        }
        textView.incrementalParser = incrementalParser
        textView.onAction = onAction

        // Async focus sync to avoid mutating responder chain or FocusState during updateUIView.
        if focusTarget.isActive {
            let desiredFocus = focusTarget.wrappedValue
            if desiredFocus != textView.isFirstResponder && !coordinator.isSyncingFocusFromUIKit {
                coordinator.scheduleFocusTransition(on: textView, shouldFocus: desiredFocus)
            }
        }

        // Preserve IME composition state and avoid overwriting UIKit-initiated edits.
        guard !coordinator.isUpdatingFromUIKit else { return }
        if !force && textView.markedTextRange != nil { return }

        coordinator.isApplyingSwiftUIUpdate = true
        defer { coordinator.isApplyingSwiftUIUpdate = false }

        switch contentMode {
        case .plain(let binding):
            let desired = binding.wrappedValue
            if force || textView.text != desired {
                if force {
                    textView.text = desired
                } else {
                    let selected = textView.selectedRange
                    textView.performIncrementalEdit(selectedRange: selected) { mutable in
                        mutable.replaceCharacters(in: NSRange(location: 0, length: mutable.length), with: desired)
                    }
                }
            }
        case .document(let binding):
            let desired = binding.wrappedValue
            if force || coordinator.lastSyncedDocument != desired {
                textView.document = desired
                coordinator.lastSyncedDocument = desired
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, TextViewDelegate {
        var parent: _BSTextEditorRepresentable
        var isUpdatingFromUIKit = false
        var isApplyingSwiftUIUpdate = false
        var isSyncingFocusFromUIKit = false
        var lastSyncedDocument: BSTextDocument?
        private let pendingFocusTaskBox = OSAllocatedUnfairLock<Task<Void, Never>?>(initialState: nil)

        init(parent: _BSTextEditorRepresentable) {
            self.parent = parent
        }

        deinit {
            pendingFocusTaskBox.withLock { $0?.cancel() }
        }

        func scheduleFocusTransition(on textView: BSTextView, shouldFocus: Bool) {
            let task = Task { @MainActor [weak textView] in
                await Task.yield()
                guard let textView = textView, !Task.isCancelled else { return }
                if shouldFocus && !textView.isFirstResponder && textView.window != nil {
                    _ = textView.becomeFirstResponder()
                } else if !shouldFocus && textView.isFirstResponder {
                    _ = textView.resignFirstResponder()
                }
            }
            pendingFocusTaskBox.withLock {
                $0?.cancel()
                $0 = task
            }
        }

        private func publishFocusChange(_ isFocused: Bool) {
            guard parent.focusTarget.isActive else { return }
            isSyncingFocusFromUIKit = true
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.parent.focusTarget.set(isFocused)
                await Task.yield()
                self.isSyncingFocusFromUIKit = false
            }
        }

        // MARK: - TextViewDelegate

        func textViewDidBeginEditing(_ textView: BSTextView) {
            publishFocusChange(true)
        }

        func textViewDidEndEditing(_ textView: BSTextView) {
            publishFocusChange(false)
        }

        func textViewDidChange(_ textView: BSTextView) {
            guard !isApplyingSwiftUIUpdate else { return }
            isUpdatingFromUIKit = true
            defer { isUpdatingFromUIKit = false }

            switch parent.contentMode {
            case .plain(let binding):
                let newValue = textView.text
                if binding.wrappedValue != newValue {
                    binding.wrappedValue = newValue
                }
            case .document(let binding):
                if let newDoc = textView.document {
                    lastSyncedDocument = newDoc
                    if binding.wrappedValue != newDoc {
                        binding.wrappedValue = newDoc
                    }
                }
            }
            parent.onTextChange?(textView.text)
        }

        func textViewDidChangeSelection(_ textView: BSTextView) {
            parent.onSelectionChange?(textView.selectedRange)
        }
    }
}
