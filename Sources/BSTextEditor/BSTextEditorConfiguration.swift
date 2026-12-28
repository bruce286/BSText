//
//  BSTextEditorConfiguration.swift
//  BSTextEditor
//
//  Configuration value types and Swift-native delegate protocol for `BSTextView`.
//

import UIKit
import BSTextCore
import BSTextRender

/// Strategy used by `BSTextView` to keep the active caret above the software keyboard.
public enum BSKeyboardAvoidanceMode: Int, Sendable, Hashable {
    /// Tracks `UIView.keyboardLayoutGuide` and adjusts bottom `contentInset` automatically.
    case layoutGuide = 0
    /// Host manages keyboard avoidance externally; `BSTextView` does not alter `contentInset`.
    case manual = 1
}

/// Consolidated value-type configuration for `BSTextView`.
public struct BSTextEditorConfiguration: Sendable, Hashable {
    public var accessibility: BSTextAccessibilityConfiguration
    public var adjustsFontForContentSizeCategory: Bool
    public var maximumDynamicTypePointSize: CGFloat?
    public var undoCoalesceInterval: TimeInterval
    public var keyboardAvoidanceMode: BSKeyboardAvoidanceMode

    public init(
        accessibility: BSTextAccessibilityConfiguration = .init(),
        adjustsFontForContentSizeCategory: Bool = false,
        maximumDynamicTypePointSize: CGFloat? = nil,
        undoCoalesceInterval: TimeInterval = 0.45,
        keyboardAvoidanceMode: BSKeyboardAvoidanceMode = .layoutGuide
    ) {
        self.accessibility = accessibility
        self.adjustsFontForContentSizeCategory = adjustsFontForContentSizeCategory
        self.maximumDynamicTypePointSize = maximumDynamicTypePointSize
        self.undoCoalesceInterval = undoCoalesceInterval
        self.keyboardAvoidanceMode = keyboardAvoidanceMode
    }
}

/// Pure Swift delegate protocol for `BSTextView` editing lifecycle and value-type highlight actions.
@MainActor
public protocol BSTextEditorDelegate: AnyObject {
    func textEditorShouldBeginEditing(_ textView: BSTextView) -> Bool
    func textEditorDidBeginEditing(_ textView: BSTextView)
    func textEditorShouldEndEditing(_ textView: BSTextView) -> Bool
    func textEditorDidEndEditing(_ textView: BSTextView)
    func textEditor(_ textView: BSTextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool
    func textEditorDidChange(_ textView: BSTextView)
    func textEditorDidChangeSelection(_ textView: BSTextView)
    func textEditor(_ textView: BSTextView, didTriggerAction action: BSHighlightAction, context: BSHighlightContext)
}

public extension BSTextEditorDelegate {
    func textEditorShouldBeginEditing(_ textView: BSTextView) -> Bool { true }
    func textEditorDidBeginEditing(_ textView: BSTextView) {}
    func textEditorShouldEndEditing(_ textView: BSTextView) -> Bool { true }
    func textEditorDidEndEditing(_ textView: BSTextView) {}
    func textEditor(_ textView: BSTextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool { true }
    func textEditorDidChange(_ textView: BSTextView) {}
    func textEditorDidChangeSelection(_ textView: BSTextView) {}
    func textEditor(_ textView: BSTextView, didTriggerAction action: BSHighlightAction, context: BSHighlightContext) {}
}
