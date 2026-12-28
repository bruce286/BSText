//
//  BSTextInteractionController.swift
//  BSTextEditor
//
//  Modern native UIKit interaction stack replacing legacy custom overlay windows:
//  - `UITextInteraction` (iOS 13+)
//  - `UIEditMenuInteraction` (iOS 16+)
//  - `UITextSelectionDisplayInteraction` (iOS 17+) with `CAKeyframeAnimation` caret fallback (iOS 16)
//  - `UIScribbleInteraction` (iOS 14+)
//  - `UIView.keyboardLayoutGuide` (iOS 15+)
//

import UIKit
import os
import BSTextCore
import BSTextRender

/// Lightweight timer-free selection and caret overlay used on iOS 16 and offscreen tests.
@MainActor
public final class BSCaretFallbackView: UIView {
    private static let kBlinkAnimationKey = "bs.caret.blink"
    private static let kCaretThickness: CGFloat = 2.0
    private static let kSelectionAlpha: CGFloat = 0.2

    public let caretView = UIView()
    private var selectionHighlightViews: [UIView] = []
    private let reduceMotionObserverLock = OSAllocatedUnfairLock<(any NSObjectProtocol)?>(uncheckedState: nil)

    public var color: UIColor = UIColor(red: 69 / 255.0, green: 111 / 255.0, blue: 238 / 255.0, alpha: 1) {
        didSet {
            caretView.backgroundColor = color
            for view in selectionHighlightViews {
                view.backgroundColor = color
            }
        }
    }

    public var verticalForm = false

    public var caretRect: CGRect = .zero {
        didSet {
            let standardized = standardizedCaretRect(caretRect)
            caretView.frame = standardized
            caretView.layer.cornerRadius = min(standardized.width, standardized.height) * 0.5
        }
    }

    public var caretVisible = false {
        didSet {
            caretView.isHidden = !caretVisible
            updateCaretAnimation()
        }
    }

    public var caretBlinks = false {
        didSet {
            updateCaretAnimation()
        }
    }

    public var selectionRects: [TextSelectionRect]? {
        didSet {
            for view in selectionHighlightViews {
                view.removeFromSuperview()
            }
            selectionHighlightViews.removeAll()
            guard let rects = selectionRects else { return }
            for entry in rects {
                let rect = entry.rect.standardized
                guard rect.width > 0, rect.height > 0 else { continue }
                let mark = UIView(frame: rect)
                mark.backgroundColor = color
                mark.alpha = Self.kSelectionAlpha
                mark.isUserInteractionEnabled = false
                insertSubview(mark, at: 0)
                selectionHighlightViews.append(mark)
            }
        }
    }

    public var isCaretBlinkAnimating: Bool {
        caretView.layer.animation(forKey: Self.kBlinkAnimationKey) != nil
    }

    override public init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = false
        backgroundColor = .clear

        caretView.isHidden = true
        caretView.backgroundColor = color
        caretView.isUserInteractionEnabled = false
        addSubview(caretView)

        let token = NotificationCenter.default.addObserver(
            forName: UIAccessibility.reduceMotionStatusDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.updateCaretAnimation()
            }
        }
        reduceMotionObserverLock.withLockUnchecked { $0 = token }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let token = reduceMotionObserverLock.withLockUnchecked({ current -> (any NSObjectProtocol)? in
            defer { current = nil }
            return current
        }) {
            NotificationCenter.default.removeObserver(token)
        }
    }

    private func updateCaretAnimation() {
        caretView.layer.removeAnimation(forKey: Self.kBlinkAnimationKey)
        caretView.layer.opacity = 1.0
        guard caretVisible, caretBlinks, !UIAccessibility.isReduceMotionEnabled else {
            return
        }
        let animation = CAKeyframeAnimation(keyPath: "opacity")
        animation.values = [1.0, 1.0, 0.0, 0.0, 1.0]
        animation.keyTimes = [0.0, 0.48, 0.5, 0.98, 1.0]
        animation.duration = 1.0
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        caretView.layer.add(animation, forKey: Self.kBlinkAnimationKey)
    }

    private func standardizedCaretRect(_ rect: CGRect) -> CGRect {
        var r = rect.standardized
        if verticalForm {
            if r.height == 0 {
                r.size.height = Self.kCaretThickness
                r.origin.y -= Self.kCaretThickness * 0.5
            }
        } else {
            if r.width == 0 {
                r.size.width = Self.kCaretThickness
                r.origin.x -= Self.kCaretThickness * 0.5
            }
        }
        if !r.origin.x.isFinite { r.origin.x = 0 }
        if !r.origin.y.isFinite { r.origin.y = 0 }
        if !r.size.width.isFinite { r.size.width = 0 }
        if !r.size.height.isFinite { r.size.height = 0 }
        return r
    }
}

/// Coordinates native UIKit text interaction, edit menu, selection display, Scribble, and keyboard avoidance.
@MainActor
internal final class BSTextInteractionController: NSObject,
    UITextInteractionDelegate,
    @preconcurrency UIEditMenuInteractionDelegate,
    UIScribbleInteractionDelegate
{
    private weak var textView: BSTextView?

    private var textInteraction: UITextInteraction?
    private var editMenuInteraction: UIEditMenuInteraction?
    private var scribbleInteraction: UIScribbleInteraction?
    private var selectionDisplayStorage: AnyObject?

    private var keyboardTrackerView: UIView?
    private var keyboardTrackerBottomConstraint: NSLayoutConstraint?

    let fallbackSelectionView = BSCaretFallbackView()

    var isUsingNativeSelectionDisplay: Bool {
        if #available(iOS 17.0, *),
           let display = selectionDisplayStorage as? UITextSelectionDisplayInteraction,
           display.isActivated,
           textView?.window != nil {
            return true
        }
        return false
    }

    override init() {
        super.init()
    }

    func install(on textView: BSTextView) {
        self.textView = textView

        fallbackSelectionView.color = textView.tintColor ?? BSTextView._defaultTintColor
        textView.addSubview(fallbackSelectionView)

        let menu = UIEditMenuInteraction(delegate: self)
        textView.addInteraction(menu)
        self.editMenuInteraction = menu

        if #available(iOS 17.0, *) {
            let selectionDisplay = UITextSelectionDisplayInteraction(textInput: textView, delegate: self)
            textView.addInteraction(selectionDisplay)
            self.selectionDisplayStorage = selectionDisplay
        }

        if textView.keyboardAvoidanceMode == .layoutGuide {
            let guide = textView.keyboardLayoutGuide
            guide.followsUndockedKeyboard = true
            if #available(iOS 17.0, *) {
                guide.usesBottomSafeArea = false
            }
        }

        syncConfiguration(
            isEditable: textView.isEditable,
            isSelectable: textView.isSelectable,
            keyboardAvoidanceMode: textView.keyboardAvoidanceMode
        )
    }

    func uninstall() {
        guard let textView = textView else { return }
        if let interaction = textInteraction {
            textView.removeInteraction(interaction)
            textInteraction = nil
        }
        if let menu = editMenuInteraction {
            textView.removeInteraction(menu)
            editMenuInteraction = nil
        }
        if let scribble = scribbleInteraction {
            textView.removeInteraction(scribble)
            scribbleInteraction = nil
        }
        if #available(iOS 17.0, *), let display = selectionDisplayStorage as? UITextSelectionDisplayInteraction {
            textView.removeInteraction(display)
            selectionDisplayStorage = nil
        }
        detachKeyboardTracker()
        fallbackSelectionView.removeFromSuperview()
    }

    func syncConfiguration(
        isEditable: Bool,
        isSelectable: Bool,
        keyboardAvoidanceMode: BSKeyboardAvoidanceMode
    ) {
        guard let textView = textView else { return }

        // UITextInteraction
        let desiredMode: UITextInteractionMode? = isSelectable ? (isEditable ? .editable : .nonEditable) : nil
        if textInteraction?.textInteractionMode != desiredMode {
            if let existing = textInteraction {
                textView.removeInteraction(existing)
                textInteraction = nil
            }
            if let mode = desiredMode {
                let interaction = UITextInteraction(for: mode)
                interaction.delegate = self
                interaction.textInput = textView
                textView.addInteraction(interaction)
                textInteraction = interaction
            }
        }

        // UIScribbleInteraction
        if isEditable && isSelectable {
            if scribbleInteraction == nil {
                let scribble = UIScribbleInteraction(delegate: self)
                textView.addInteraction(scribble)
                scribbleInteraction = scribble
            }
        } else if let existing = scribbleInteraction {
            textView.removeInteraction(existing)
            scribbleInteraction = nil
        }

        // Keyboard layout guide
        if keyboardAvoidanceMode == .layoutGuide && textView.window != nil {
            attachKeyboardTrackerIfNeeded(to: textView)
        } else {
            detachKeyboardTracker()
        }

        updateSelectionDisplayVisibility()
    }

    func didMoveToWindow() {
        guard let textView = textView else { return }
        if textView.window != nil && textView.keyboardAvoidanceMode == .layoutGuide {
            attachKeyboardTrackerIfNeeded(to: textView)
        } else {
            detachKeyboardTracker()
        }
        updateSelectionDisplayVisibility()
    }

    func presentEditMenu(sourceRect: CGRect) {
        guard let menu = editMenuInteraction else { return }
        let targetRect = sourceRect.standardized
        let sourcePoint = CGPoint(x: targetRect.midX, y: targetRect.minY)
        let config = UIEditMenuConfiguration(identifier: nil, sourcePoint: sourcePoint)
        menu.presentEditMenu(with: config)
    }

    func dismissEditMenu() {
        editMenuInteraction?.dismissMenu()
    }

    func refreshSelectionDisplay(isFirstResponder: Bool) {
        if #available(iOS 17.0, *), let display = selectionDisplayStorage as? UITextSelectionDisplayInteraction {
            let shouldActivate = isFirstResponder && (textView?.isSelectable ?? false) && (textView?.window != nil)
            if display.isActivated != shouldActivate {
                display.isActivated = shouldActivate
            }
            if shouldActivate {
                display.setNeedsSelectionUpdate()
            }
        }
        updateSelectionDisplayVisibility()
    }

    func updateSelectionDisplayVisibility() {
        let usingNative = isUsingNativeSelectionDisplay
        fallbackSelectionView.isHidden = usingNative
        if usingNative {
            fallbackSelectionView.caretBlinks = false
        }
    }

    func keyboardOverlapHeight(in textView: BSTextView) -> CGFloat {
        guard textView.keyboardAvoidanceMode == .layoutGuide,
              let window = textView.window else {
            return 0
        }
        let guideFrameInWindow = textView.keyboardLayoutGuide.layoutFrame
        guard !guideFrameInWindow.isNull, !guideFrameInWindow.isEmpty else {
            return 0
        }
        let guideInView = textView.convert(guideFrameInWindow, from: window)
        let visibleBottom = textView.bounds.height
        let overlap = visibleBottom - (guideInView.minY - textView.contentOffset.y)
        return max(0, overlap)
    }

    private func attachKeyboardTrackerIfNeeded(to textView: BSTextView) {
        guard keyboardTrackerView == nil else { return }
        let tracker = UIView()
        tracker.translatesAutoresizingMaskIntoConstraints = false
        tracker.isUserInteractionEnabled = false
        tracker.isHidden = true
        textView.addSubview(tracker)

        let guide = textView.keyboardLayoutGuide
        guide.followsUndockedKeyboard = true
        if #available(iOS 17.0, *) {
            guide.usesBottomSafeArea = false
        }

        let bottom = tracker.bottomAnchor.constraint(equalTo: guide.topAnchor)
        NSLayoutConstraint.activate([
            tracker.leadingAnchor.constraint(equalTo: textView.frameLayoutGuide.leadingAnchor),
            tracker.widthAnchor.constraint(equalToConstant: 0),
            tracker.heightAnchor.constraint(equalToConstant: 0),
            bottom
        ])
        keyboardTrackerView = tracker
        keyboardTrackerBottomConstraint = bottom
    }

    private func detachKeyboardTracker() {
        if let constraint = keyboardTrackerBottomConstraint {
            constraint.isActive = false
            keyboardTrackerBottomConstraint = nil
        }
        if let tracker = keyboardTrackerView {
            tracker.removeFromSuperview()
            keyboardTrackerView = nil
        }
    }

    // MARK: - UITextInteractionDelegate

    func interactionShouldBegin(_ interaction: UITextInteraction, at point: CGPoint) -> Bool {
        guard let textView = textView else { return true }
        let pointInContainer = textView.convert(point, to: textView._containerView)
        var highlightRange = NSRange(location: 0, length: 0)
        if textView._getHighlight(at: pointInContainer, range: &highlightRange) != nil,
           !textView.isFirstResponder {
            return false
        }
        return textView.isSelectable
    }

    func interactionWillBegin(_ interaction: UITextInteraction) {
        textView?.state.showingMenu = false
    }

    func interactionDidEnd(_ interaction: UITextInteraction) {
        textView?._updateSelectionView()
    }

    // MARK: - UIEditMenuInteractionDelegate

    func editMenuInteraction(
        _ interaction: UIEditMenuInteraction,
        willDismissMenuFor configuration: UIEditMenuConfiguration,
        animator: UIEditMenuInteractionAnimating
    ) {
        textView?.state.showingMenu = false
    }

    // MARK: - UIScribbleInteractionDelegate

    func scribbleInteractionShouldBegin(_ interaction: UIScribbleInteraction) -> Bool {
        guard let textView = textView else { return false }
        return textView.isEditable && textView.isSelectable
    }

    func scribbleInteractionWillBeginWriting(_ interaction: UIScribbleInteraction) {
        textView?._hideMenu()
    }
}

@available(iOS 17.0, *)
extension BSTextInteractionController: UITextSelectionDisplayInteractionDelegate {
    var selectionContainerViewBelowText: UIView? {
        return textView?._containerView
    }
}
