//
//  TextContainerView.swift
//  BSTextRender
//
//  Dual-mode text container view:
//  - Single backing store via `CALayer.display()` when within safe bitmap thresholds.
//  - Native-scale viewport band/grid tiling via `BSTiledLayerHost` when oversized (eliminating CA OOM).
//  NOTE: Intentionally does NOT override `draw(_ rect: CGRect)` so CoreAnimation never allocates
//  a full-height backing store for long documents.
//

import BSTextCore
import UIKit

/**
 A simple view to display `TextLayout`.
 
 @discussion This view can become first responder. If this view is first responder,
 all the action (such as UIMenu's action) would forward to the `hostView` property.
 Typically, you should not use this class directly.
 
 @warning All the methods in this class should be called on main thread.
 */
public class TextContainerView: UIView, TextAsyncLayerDelegate {

    /// First responder's action will forward to this view.
    @objc public weak var hostView: UIView?

    private var _debugOption: TextDebugOption?
    /// Debug option for layout debug. Set this property will let the view redraw its contents.
    @objc public var debugOption: TextDebugOption? {
        set {
            let oldNeedDraw = _debugOption?.needDrawDebug ?? false
            _debugOption = newValue?.copy() as? TextDebugOption
            let newNeedDraw = _debugOption?.needDrawDebug ?? false
            if oldNeedDraw || newNeedDraw {
                _scheduleDisplayOrTiles()
            }
        }
        get {
            return _debugOption
        }
    }

    /// Text vertical alignment.
    @objc public var textVerticalAlignment: TextVerticalAlignment = .top {
        didSet {
            if textVerticalAlignment == oldValue {
                return
            }
            _scheduleDisplayOrTiles()
        }
    }

    /// Whether extended color range (P3 / 16bpc) is preferred for rendering.
    public var prefersExtendedRange: Bool = false {
        didSet {
            if prefersExtendedRange == oldValue { return }
            (layer as? TextAsyncLayer)?.prefersExtendedRange = prefersExtendedRange
            _scheduleDisplayOrTiles()
        }
    }

    /// Text layout. Set this property will let the view redraw its contents.
    @objc public var layout: TextLayout? {
        willSet {
            if self.layout == newValue {
                return
            }
            for view in attachmentViews {
                if view.superview == self {
                    view.removeFromSuperview()
                }
            }
            for attachmentLayer in attachmentLayers {
                if attachmentLayer.superlayer == self.layer {
                    attachmentLayer.removeFromSuperlayer()
                }
            }
            attachmentViews.removeAll()
            attachmentLayers.removeAll()
            attachmentChanged = true
        }
        didSet {
            if self.layout == oldValue {
                return
            }
            _scheduleDisplayOrTiles()
        }
    }

    /// The contents fade animation duration when the layout's contents changed. Default is 0 (no animation).
    @objc public var contentsFadeDuration: TimeInterval = 0 {
        didSet {
            if contentsFadeDuration == oldValue {
                return
            }
            if contentsFadeDuration <= 0 {
                layer.removeAnimation(forKey: "contents")
            }
        }
    }

    /// Current visible viewport in this view's coordinate space for band tiling.
    public private(set) var visibleViewportRect: CGRect?

    /// Number of currently mounted tile band sublayers (0 when in single backing-store mode).
    package var activeTiledBandCount: Int {
        tiledHost?.activeBandCount ?? 0
    }

    private var attachmentChanged = false
    private lazy var attachmentViews: [UIView] = []
    private lazy var attachmentLayers: [CALayer] = []
    private var tiledHost: BSTiledLayerHost?

    override open class var layerClass: AnyClass {
        return TextAsyncLayer.self
    }

    /// Convenience method to set `layout` and `contentsFadeDuration`.
    @objc(setLayout:withFadeDuration:)
    public func set(layout: TextLayout?, with fadeDuration: TimeInterval) {
        contentsFadeDuration = fadeDuration
        self.layout = layout
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor.clear
        isOpaque = false
        (layer as? TextAsyncLayer)?.displaysAsynchronously = false
        layer.contentsScale = TextUtilities.resolvedDisplayScale(for: self)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Updates the visible viewport rectangle used to mount and cancel native-scale tile bands.
    public func updateVisibleViewport(_ rect: CGRect) {
        visibleViewportRect = rect
        let renderContext = _currentRenderContext()
        if case .viewportTiled = BSViewportTiledRenderer.resolveMode(for: bounds.size, context: renderContext) {
            _renderTiled(context: renderContext)
        }
    }

    private func _currentRenderContext() -> BSTextRenderContext {
        let base = traitCollection.bs_renderContext
        return BSTextRenderContext(
            displayScale: TextUtilities.resolvedDisplayScale(for: self),
            colorScheme: base.colorScheme,
            contrast: base.contrast,
            layoutDirection: base.layoutDirection,
            contentSizeCategory: base.contentSizeCategory,
            pixelSnapPolicy: base.pixelSnapPolicy,
            prefersExtendedRange: prefersExtendedRange || BSRenderConfiguration.prefersExtendedRange
        )
    }

    private func _layoutOrigin(for layout: TextLayout?, size: CGSize) -> CGPoint {
        let boundingSize = layout?.textBoundingSize ?? .zero
        var point = CGPoint.zero
        if textVerticalAlignment == .center {
            if layout?.container.isVerticalForm ?? false {
                point.x = -(size.width - boundingSize.width) * 0.5
            } else {
                point.y = (size.height - boundingSize.height) * 0.5
            }
        } else if textVerticalAlignment == .bottom {
            if layout?.container.isVerticalForm ?? false {
                point.x = -(size.width - boundingSize.width)
            } else {
                point.y = size.height - boundingSize.height
            }
        }
        return point
    }

    private func _syncAttachmentsIfNeeded(size: CGSize, origin: CGPoint) {
        guard attachmentChanged else { return }
        attachmentChanged = false
        guard let currentLayout = layout else { return }
        currentLayout.draw(in: nil, size: size, point: origin, view: self, layer: layer, debug: nil, cancel: nil)
        for a in currentLayout.attachments ?? [] {
            if let aContent = a.content as? UIView {
                attachmentViews.append(aContent)
            }
            if let aContent = a.content as? CALayer {
                attachmentLayers.append(aContent)
            }
        }
    }

    private func _scheduleDisplayOrTiles() {
        let renderContext = _currentRenderContext()
        layer.contentsScale = renderContext.displayScale
        if case .viewportTiled = BSViewportTiledRenderer.resolveMode(for: bounds.size, context: renderContext) {
            // Clear single-bitmap backing store so oversized views never allocate a full-size buffer.
            (layer as? TextAsyncLayer)?.cancelAsyncDisplay()
            layer.contents = nil
            _renderTiled(context: renderContext)
        } else {
            tiledHost?.clear()
            layer.setNeedsDisplay()
            if window == nil && bounds.width >= 1 && bounds.height >= 1 {
                layer.display()
            }
        }
    }

    private func _renderTiled(context renderContext: BSTextRenderContext) {
        guard let currentLayout = layout, bounds.width >= 1, bounds.height >= 1 else {
            tiledHost?.clear()
            return
        }
        guard case let .viewportTiled(tileW, tileH) = BSViewportTiledRenderer.resolveMode(for: bounds.size, context: renderContext) else {
            tiledHost?.clear()
            return
        }
        let host = tiledHost ?? {
            let created = BSTiledLayerHost(hostLayer: layer)
            tiledHost = created
            return created
        }()
        let visible = visibleViewportRect ?? CGRect(origin: .zero, size: CGSize(width: bounds.width, height: min(bounds.height, 1_024)))
        let origin = _layoutOrigin(for: currentLayout, size: bounds.size)
        _syncAttachmentsIfNeeded(size: bounds.size, origin: origin)
        host.update(
            containerSize: bounds.size,
            visibleRect: visible,
            tileSize: CGSize(width: tileW, height: tileH),
            layout: currentLayout,
            renderContext: renderContext,
            backgroundColor: isOpaque ? backgroundColor?.cgColor : nil,
            isOpaque: isOpaque,
            layoutOrigin: origin,
            debugOption: _debugOption
        )
    }

    // MARK: - TextAsyncLayerDelegate

    public func newAsyncDisplayTask() -> TextAsyncLayerDisplayTask? {
        let renderContext = _currentRenderContext()
        if case .viewportTiled = BSViewportTiledRenderer.resolveMode(for: bounds.size, context: renderContext) {
            return nil
        }

        let currentLayout = layout
        let size = bounds.size
        let origin = _layoutOrigin(for: currentLayout, size: size)
        let debug = _debugOption?.copy() as? TextDebugOption
        let traits = traitCollection
        let fadeDuration = contentsFadeDuration

        let task = TextAsyncLayerDisplayTask()
        task.display = { context, drawSize, isCancelled in
            guard !isCancelled(), let currentLayout = currentLayout else { return }
            traits.performAsCurrent {
                currentLayout.draw(in: context, size: drawSize, point: origin, view: nil, layer: nil, debug: debug, cancel: isCancelled)
            }
        }
        task.didDisplay = { [weak self] targetLayer, finished in
            guard finished, let self = self else { return }
            targetLayer.removeAnimation(forKey: "contents")
            if fadeDuration > 0 {
                let transition = CATransition()
                transition.duration = fadeDuration
                transition.timingFunction = CAMediaTimingFunction(name: .easeOut)
                transition.type = .fade
                targetLayer.add(transition, forKey: "contents")
            }
            self._syncAttachmentsIfNeeded(size: targetLayer.bounds.size, origin: origin)
        }
        return task
    }

    // MARK: - Layout

    override public var frame: CGRect {
        set {
            let oldSize = bounds.size
            super.frame = newValue
            if !oldSize.equalTo(bounds.size) {
                setNeedsLayout()
                _scheduleDisplayOrTiles()
            }
        }
        get {
            return super.frame
        }
    }

    override public var bounds: CGRect {
        set {
            let oldSize = self.bounds.size
            super.bounds = newValue
            if !oldSize.equalTo(self.bounds.size) {
                setNeedsLayout()
                _scheduleDisplayOrTiles()
            }
        }
        get {
            return super.bounds
        }
    }

    override public func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            layer.contentsScale = TextUtilities.resolvedDisplayScale(for: self)
            _scheduleDisplayOrTiles()
        }
    }

    // MARK: - UIResponder forward

    override public var canBecomeFirstResponder: Bool {
        return true
    }

    override public func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        return hostView?.canPerformAction(action, withSender: sender) ?? false
    }

    nonisolated override public func forwardingTarget(for aSelector: Selector!) -> Any? {
        guard Thread.isMainThread else { return nil }
        return MainActor.assumeIsolated {
            hostView
        }
    }
}
