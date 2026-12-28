//
//  TextAsyncLayer.swift
//  BSText
//
//  Created by Bruce on 2018/10/28.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import BSTextCore
import UIKit
import os

private final class RenderQueueSelector: Sendable {
    private let counter = BSTextAtomicInt32(0)
    private let queues: [DispatchQueue]

    init() {
        let count = min(max(ProcessInfo.processInfo.activeProcessorCount, 1), 4)
        var arr = [DispatchQueue]()
        arr.reserveCapacity(count)
        for index in 0..<count {
            arr.append(DispatchQueue(label: "com.BlueSky.text.render.\(index)", qos: .userInitiated))
        }
        self.queues = arr
    }

    func next() -> DispatchQueue {
        let nextValue = counter.increment()
        let index = Int(UInt32(bitPattern: nextValue &- 1) % UInt32(queues.count))
        return queues[index]
    }
}

private let k_renderQueueSelector = RenderQueueSelector()

/// Global display queue, used for content rendering.
fileprivate func TextAsyncLayerGetDisplayQueue() -> DispatchQueue {
    return k_renderQueueSelector.next()
}

/**
 The TextAsyncLayer's delegate protocol. The delegate of the TextAsyncLayer (typically a UIView)
 must implements the method in this protocol.
 */
@MainActor
@objc public protocol TextAsyncLayerDelegate: NSObjectProtocol {
    
    /// This method is called to return a new display task when the layer's contents need update.
    func newAsyncDisplayTask() -> TextAsyncLayerDisplayTask?
}

/**
 The TextAsyncLayer class is a subclass of CALayer used for render contents asynchronously.
 
 @discussion When the layer need update it's contents, it will ask the delegate
 for a async display task to render the contents in a background queue.
 */
public class TextAsyncLayer: CALayer {
    
    /// Whether the render code is executed in background. Default is YES.
    @objc public var displaysAsynchronously = true
    
    /// Whether the backing renderer may use extended color range (P3 / 16bpc). Default is false to save memory.
    @objc public var prefersExtendedRange = false
    
    private let sentinel = TextSentinel()
    
    /// Cancels any in-flight asynchronous display task without disabling asynchronous display.
    @objc public func cancelAsyncDisplay() {
        _cancelAsyncDisplay()
    }

    /// Computes an effective backing scale clamped to avoid oversized bitmap allocations / OOM.
    package static func clampedRenderScale(
        for size: CGSize,
        requestedScale: CGFloat,
        maxPixels: CGFloat = 16_777_216,
        maxDimension: CGFloat = 8_192
    ) -> CGFloat {
        let baseScale = max(requestedScale.isFinite ? requestedScale : 1, 0.01)
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
            return baseScale
        }
        let pixelWidth = size.width * baseScale
        let pixelHeight = size.height * baseScale
        let pixelArea = pixelWidth * pixelHeight
        var factor: CGFloat = 1
        if pixelWidth > maxDimension {
            factor = min(factor, maxDimension / pixelWidth)
        }
        if pixelHeight > maxDimension {
            factor = min(factor, maxDimension / pixelHeight)
        }
        if pixelArea > maxPixels {
            factor = min(factor, sqrt(maxPixels / pixelArea))
        }
        return max(baseScale * factor, 0.01)
    }
    
    // MARK: - Override
    override public class func defaultValue(forKey key: String) -> Any? {
        if (key == "displaysAsynchronously") {
            return true
        } else {
            return super.defaultValue(forKey: key)
        }
    }
    
    override public init() {
        
        displaysAsynchronously = true
        
        super.init()
        
        self.contentsScale = TextUtilities.textScreenScale
    }
    
    override public init(layer: Any) {
        
        displaysAsynchronously = true
        
        super.init(layer: layer)
        
        self.contentsScale = TextUtilities.textScreenScale
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        sentinel.increase()
    }
    
    override public func setNeedsDisplay() {
        _cancelAsyncDisplay()
        super.setNeedsDisplay()
    }
    
    override public func display() {
        super.contents = super.contents
        _displayAsync(displaysAsynchronously)
    }
    
    private func _displayAsync(_ async: Bool) -> Void {
        let task: TextAsyncLayerDisplayTask?
        if Thread.isMainThread {
            let layerBox = OSAllocatedUnfairLock<WeakLayer>(uncheckedState: WeakLayer(self))
            task = MainActor.assumeIsolated {
                (layerBox.withLockUnchecked { $0.layer }?.delegate as? TextAsyncLayerDelegate)?.newAsyncDisplayTask()
            }
        } else {
            task = nil
        }
        if task?.display == nil {
            sentinel.increase()
            task?.willDisplay?(self)
            contents = nil
            task?.didDisplay?(self, true)
            return
        }

        if async {
            task?.willDisplay?(self)
            let tmpsentinel = self.sentinel
            let value = tmpsentinel.value
            let isCancelled: @Sendable () -> Bool = {
                return value != tmpsentinel.value
            }
            let size: CGSize = bounds.size
            let tmpopaque: Bool = self.isOpaque
            let scale: CGFloat = contentsScale
            let tmpPrefersExtendedRange: Bool = self.prefersExtendedRange
            let tmpbackgroundColor = (tmpopaque && self.backgroundColor != nil) ? self.backgroundColor! : nil
            if size.width < 1 || size.height < 1 {
                sentinel.increase()
                _ = self.contents
                self.contents = nil
                task?.didDisplay?(self, true)
                return
            }

            let selfBox = OSAllocatedUnfairLock<WeakLayer>(uncheckedState: WeakLayer(self))
            let colorBox = OSAllocatedUnfairLock<CGColor?>(uncheckedState: tmpbackgroundColor)
            let displayBox = OSAllocatedUnfairLock<DisplayTaskSnapshot>(
                uncheckedState: DisplayTaskSnapshot(display: task?.display, didDisplay: task?.didDisplay)
            )
            let effectiveScale = TextAsyncLayer.clampedRenderScale(for: size, requestedScale: scale)
            TextAsyncLayerGetDisplayQueue().async {
                if isCancelled() {
                    DispatchQueue.main.async {
                        guard let layer = selfBox.withLockUnchecked({ $0.layer }) else { return }
                        let didDisplay = displayBox.withLockUnchecked { $0.didDisplay }
                        didDisplay?(layer, false)
                    }
                    return
                }
                let format = UIGraphicsImageRendererFormat()
                format.scale = effectiveScale
                format.opaque = tmpopaque
                format.preferredRange = tmpPrefersExtendedRange ? .automatic : .standard
                let renderer = UIGraphicsImageRenderer(size: size, format: format)
                let bgColor = colorBox.withLockUnchecked { $0 }
                let displayFn = displayBox.withLockUnchecked { $0.display }
                let image = renderer.image { rendererContext in
                    let context = rendererContext.cgContext
                    if tmpopaque {
                        let fillRect = CGRect(origin: .zero, size: size)
                        context.saveGState()
                        if bgColor == nil || bgColor!.alpha < 1 {
                            context.setFillColor(UIColor.white.cgColor)
                            context.addRect(fillRect)
                            context.fillPath()
                        }
                        if let bgColor = bgColor {
                            context.setFillColor(bgColor)
                            context.addRect(fillRect)
                            context.fillPath()
                        }
                        context.restoreGState()
                    }
                    displayFn?(context, size, isCancelled)
                }
                let renderedCGImage = image.cgImage
                if isCancelled() {
                    DispatchQueue.main.async {
                        guard let layer = selfBox.withLockUnchecked({ $0.layer }) else { return }
                        let didDisplay = displayBox.withLockUnchecked { $0.didDisplay }
                        didDisplay?(layer, false)
                    }
                    return
                }
                let cgImageBox = OSAllocatedUnfairLock<CGImage?>(uncheckedState: renderedCGImage)
                DispatchQueue.main.async {
                    guard let layer = selfBox.withLockUnchecked({ $0.layer }) else { return }
                    let didDisplay = displayBox.withLockUnchecked { $0.didDisplay }
                    if isCancelled() {
                        didDisplay?(layer, false)
                    } else {
                        layer.contents = cgImageBox.withLockUnchecked { $0 }
                        didDisplay?(layer, true)
                    }
                }
            }
        } else {
            sentinel.increase()
            if task?.willDisplay != nil {
                task?.willDisplay!(self)
            }
            let size: CGSize = bounds.size
            if size.width < 1 || size.height < 1 {
                self.contents = nil
                task?.didDisplay?(self, true)
                return
            }
            let format = UIGraphicsImageRendererFormat()
            format.scale = TextAsyncLayer.clampedRenderScale(for: size, requestedScale: contentsScale)
            format.opaque = self.isOpaque
            format.preferredRange = self.prefersExtendedRange ? .automatic : .standard
            let renderer = UIGraphicsImageRenderer(size: size, format: format)
            let image = renderer.image { rendererContext in
                let context = rendererContext.cgContext
                if self.isOpaque {
                    let fillRect = CGRect(origin: .zero, size: size)
                    context.saveGState()
                    if self.backgroundColor == nil || self.backgroundColor!.alpha < 1 {
                        context.setFillColor(UIColor.white.cgColor)
                        context.addRect(fillRect)
                        context.fillPath()
                    }
                    if let backgroundColor = self.backgroundColor {
                        context.setFillColor(backgroundColor)
                        context.addRect(fillRect)
                        context.fillPath()
                    }
                    context.restoreGState()
                }
                task?.display!(context, size, {
                    return false
                })
            }
            contents = image.cgImage
            if task?.didDisplay != nil {
                task?.didDisplay!(self, true)
            }
        }
    }
    
    private func _cancelAsyncDisplay() {
        sentinel.increase()
    }
}

private final class WeakLayer {
    weak var layer: TextAsyncLayer?
    init(_ layer: TextAsyncLayer) { self.layer = layer }
}

private struct DisplayTaskSnapshot {
    let display: ((_ context: CGContext?, _ size: CGSize, _ isCancelled: @escaping () -> Bool) -> Void)?
    let didDisplay: ((_ layer: CALayer, _ finished: Bool) -> Void)?
}

/**
 A display task used by TextAsyncLayer to render the contents in background queue.
 */
public final class TextAsyncLayerDisplayTask: NSObject, Sendable {

    private struct Storage {
        var willDisplay: ((_ layer: CALayer?) -> Void)?
        var display: ((_ context: CGContext?, _ size: CGSize, _ isCancelled: @escaping () -> Bool) -> Void)?
        var didDisplay: ((_ layer: CALayer, _ finished: Bool) -> Void)?
    }

    private let storage = OSAllocatedUnfairLock<Storage>(uncheckedState: Storage())

    /**
     This block will be called before the asynchronous drawing begins.
     It will be called on the main thread.
     
     block param layer: The layer.
     */
    @objc public var willDisplay: ((_ layer: CALayer?) -> Void)? {
        get { storage.withLockUnchecked { $0.willDisplay } }
        set { storage.withLockUnchecked { $0.willDisplay = newValue } }
    }

    /**
     This block is called to draw the layer's contents.
     
     @discussion This block may be called on main thread or background thread,
     so is should be thread-safe.
     
     block param context:      A new bitmap content created by layer.
     block param size:         The content size (typically same as layer's bound size).
     block param isCancelled:  If this block returns `YES`, the method should cancel the
     drawing process and return as quickly as possible.
     */
    @objc public var display: ((_ context: CGContext?, _ size: CGSize, _ isCancelled: @escaping () -> Bool) -> Void)? {
        get { storage.withLockUnchecked { $0.display } }
        set { storage.withLockUnchecked { $0.display = newValue } }
    }

    /**
     This block will be called after the asynchronous drawing finished.
     It will be called on the main thread.
     
     block param layer:  The layer.
     block param finished:  If the draw process is cancelled, it's `NO`, otherwise it's `YES`;
     */
    @objc public var didDisplay: ((_ layer: CALayer, _ finished: Bool) -> Void)? {
        get { storage.withLockUnchecked { $0.didDisplay } }
        set { storage.withLockUnchecked { $0.didDisplay = newValue } }
    }
}

/// A thread-safe incrementing counter backed by `BSTextAtomicInt32`.
package final class TextSentinel: Sendable {
    private let counter = BSTextAtomicInt32(0)

    /// Returns the current value of the counter.
    internal var value: Int32 {
        counter.value
    }

    /// Increase the value atomically and return the new value.
    @discardableResult
    internal func increase() -> Int32 {
        counter.increment()
    }
}
