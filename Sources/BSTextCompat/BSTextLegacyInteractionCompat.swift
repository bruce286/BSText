//
//  BSTextLegacyInteractionCompat.swift
//  BSTextCompat
//
//  Deprecated 2.x migration stubs for removed custom-window interaction types.
//  Zero UIWindow allocations, zero private API references, zero layer capture.
//

@_exported import BSTextCore
@_exported import BSTextRender
@_exported import BSTextEditor
import Foundation
import os
import UIKit

@available(*, deprecated, message: "TextMagnifier is deprecated in BSText 3.0; BSTextView now uses native UITextInteraction and UITextSelectionDisplayInteraction.")
@objc public enum TextMagnifierType: Int, Sendable {
    case caret = 0
    case ranged = 1
}

@available(*, deprecated, message: "TextMagnifier is deprecated in BSText 3.0; BSTextView now uses native UITextInteraction and UITextSelectionDisplayInteraction.")
@objc open class TextMagnifier: UIView {
    @objc public let type: TextMagnifierType
    @objc public let fitSize: CGSize
    @objc public let snapshotSize: CGSize
    @objc public var snapshot: UIImage?
    @objc public weak var hostView: UIView?
    @objc public var hostCaptureCenter: CGPoint = .zero
    @objc public var hostPopoverCenter: CGPoint = .zero
    @objc public var hostVerticalForm: Bool = false
    @objc public var captureDisabled: Bool = false
    @objc public var captureFadeAnimation: Bool = false

    public init(type: TextMagnifierType) {
        self.type = type
        switch type {
        case .caret:
            self.fitSize = CGSize(width: 127, height: 127)
            self.snapshotSize = CGSize(width: 94, height: 94)
        case .ranged:
            self.fitSize = CGSize(width: 141, height: 60)
            self.snapshotSize = CGSize(width: 106, height: 32)
        }
        super.init(frame: CGRect(origin: .zero, size: self.fitSize))
        self.isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc public class func magnifier(with type: TextMagnifierType) -> TextMagnifier? {
        return TextMagnifier(type: type)
    }
}

@available(*, deprecated, message: "SelectionGrabberDot is deprecated in BSText 3.0; selection handles are managed natively by UIKit.")
@objc public class SelectionGrabberDot: UIView {
    @objc public var mirror: UIView = UIView()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.mirror.isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    open override var backgroundColor: UIColor? {
        didSet {
            mirror.backgroundColor = backgroundColor
        }
    }
}

@available(*, deprecated, message: "SelectionGrabber is deprecated in BSText 3.0; selection handles are managed natively by UIKit.")
@objc public class SelectionGrabber: UIView {
    @objc public var dotDirection: TextDirection = .none
    @objc public var color: UIColor?
    @objc public let dot: SelectionGrabberDot = SelectionGrabberDot(frame: .zero)

    public override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

@available(*, deprecated, message: "TextSelectionView is deprecated in BSText 3.0; BSTextView now uses native UITextSelectionDisplayInteraction with a lightweight fallback caret.")
@objc public class TextSelectionView: UIView {
    @objc public var color: UIColor?
    @objc public var caretBlinks: Bool = false
    @objc public var caretVisible: Bool = false
    @objc public var verticalForm: Bool = false
    @objc public var caretRect: CGRect = .zero
    @objc public var selectionRects: [TextSelectionRect]?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc public func isGrabberContains(_ point: CGPoint) -> Bool { false }
    @objc public func isStartGrabberContains(_ point: CGPoint) -> Bool { false }
    @objc public func isEndGrabberContains(_ point: CGPoint) -> Bool { false }
    @objc public func isCaretContains(_ point: CGPoint) -> Bool { caretRect.contains(point) }
    @objc public func isSelectionRectsContains(_ point: CGPoint) -> Bool {
        selectionRects?.contains(where: { $0.rect.contains(point) }) ?? false
    }
}

@available(*, deprecated, message: "TextEffectWindow is deprecated in BSText 3.0 and performs no window allocations.")
@objc public class TextEffectWindow: UIWindow {
    @objc public class var shared: TextEffectWindow? { nil }

    @objc public class func window(for scene: UIWindowScene?) -> TextEffectWindow? { nil }

    public func show(_ magnifier: TextMagnifier?) {}
    public func move(_ magnifier: TextMagnifier?) {}
    public func hide(_ magnifier: TextMagnifier?) {}
    public func show(selectionDot: TextSelectionView?) {}
    public func hide(selectionDot: TextSelectionView?) {}
}

@available(*, deprecated, message: "TextKeyboardTransition is deprecated in BSText 3.0; use UIView.keyboardLayoutGuide instead.")
@objc public class TextKeyboardTransition: NSObject {
    @objc public var fromVisible: Bool = false
    @objc public var toVisible: Bool = false
    @objc public var fromFrame: CGRect = .zero
    @objc public var toFrame: CGRect = .zero
    @objc public var animationDuration: TimeInterval = 0
    @objc public var animationCurve: UIView.AnimationCurve = .easeInOut
    @objc public var animationOption: UIView.AnimationOptions = .layoutSubviews

    public override init() {
        super.init()
    }
}

@available(*, deprecated, message: "TextKeyboardObserver is deprecated in BSText 3.0; use UIView.keyboardLayoutGuide instead.")
@objc public protocol TextKeyboardObserver: NSObjectProtocol {
    @objc optional func keyboardChanged(with transition: TextKeyboardTransition)
}

@available(*, deprecated, message: "TextKeyboardManager is deprecated in BSText 3.0; use UIView.keyboardLayoutGuide instead.")
@MainActor
@objc public class TextKeyboardManager: NSObject {
    @objc public static let `default` = TextKeyboardManager()

    private let observers = NSHashTable<AnyObject>.weakObjects()
    private let tokenStorage = OSAllocatedUnfairLock<NSObjectProtocol?>(uncheckedState: nil)
    private var lastFrame: CGRect = .zero
    private var lastVisible: Bool = false

    @objc public var keyboardWindow: UIWindow? { nil }
    @objc public var keyboardView: UIView? { nil }
    @objc public var keyboardVisible: Bool { lastVisible }
    @objc public var keyboardFrame: CGRect { lastFrame }

    @objc public class func startManager() {
        _ = TextKeyboardManager.default
    }

    private override init() {
        super.init()
        let token = NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillChangeFrameNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let userInfo = notification.userInfo
            let beginFrame = (userInfo?[UIResponder.keyboardFrameBeginUserInfoKey] as? NSValue)?.cgRectValue ?? .zero
            let endFrame = (userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue ?? .zero
            let duration = (userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0
            let curveRaw = (userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? NSNumber)?.intValue ?? UIView.AnimationCurve.easeInOut.rawValue
            MainActor.assumeIsolated {
                self?.handleKeyboardFrameChange(
                    beginFrame: beginFrame,
                    endFrame: endFrame,
                    duration: duration,
                    curveRaw: curveRaw
                )
            }
        }
        tokenStorage.withLockUnchecked { $0 = token }
    }

    deinit {
        if let token = tokenStorage.withLockUnchecked({ let old = $0; $0 = nil; return old }) {
            NotificationCenter.default.removeObserver(token)
        }
    }

    @objc public func add(observer: TextKeyboardObserver?) {
        guard let observer = observer else { return }
        observers.add(observer)
    }

    @objc public func remove(observer: TextKeyboardObserver?) {
        guard let observer = observer else { return }
        observers.remove(observer)
    }

    @objc public func convert(_ rect: CGRect, to view: UIView?) -> CGRect {
        guard let view = view else { return rect }
        if let window = view.window {
            let windowRect = window.convert(rect, from: nil)
            return view.convert(windowRect, from: window)
        }
        return view.convert(rect, from: nil)
    }

    private func handleKeyboardFrameChange(
        beginFrame: CGRect,
        endFrame: CGRect,
        duration: TimeInterval,
        curveRaw: Int
    ) {
        let curve = UIView.AnimationCurve(rawValue: curveRaw) ?? .easeInOut
        let visible = !endFrame.isEmpty && endFrame.height > 0
        let transition = TextKeyboardTransition()
        transition.fromVisible = lastVisible
        transition.toVisible = visible
        transition.fromFrame = beginFrame
        transition.toFrame = endFrame
        transition.animationDuration = duration
        transition.animationCurve = curve
        transition.animationOption = UIView.AnimationOptions(rawValue: UInt(max(0, curveRaw)) << 16)

        lastFrame = endFrame
        lastVisible = visible

        for case let observer as TextKeyboardObserver in observers.allObjects {
            observer.keyboardChanged?(with: transition)
        }
    }
}
