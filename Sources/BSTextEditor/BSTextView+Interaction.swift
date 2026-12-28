//
//  BSTextView+Interaction.swift
//  BSText
//
//  Layout scheduling, selection/highlight/magnifier/menu UI, timers, scroll & keyboard observers.
//

import UIKit
import BSTextCore
import BSTextRender

extension BSTextView {

    // MARK: - Private
    
    /// Update layout and selection before the next display commit.
    func _commitUpdate() {
        #if !TARGET_INTERFACE_BUILDER
        state.needUpdate = true
        BSDisplayCommitCoordinator.shared.schedule(id: ObjectIdentifier(self), host: self) { [weak self] in
            self?._updateIfNeeded()
        }
        #else
        _update()
        #endif
    }
    
    /// Update layout and selection view if needed.
    @objc func _updateIfNeeded() {
        if state.needUpdate {
            _update()
        }
    }
    
    /// Update layout and selection view immediately.
    func _update() {
        state.needUpdate = false
        _updateLayout()
        _updateSelectionView()
    }
    
    /// Update layout immediately.
    func _updateLayout() {
        let text = _innerText.mutableCopy() as! NSMutableAttributedString
        _placeHolderView.isHidden = (text.length > 0)
        let detected = _detectText(text)
        if detected {
            _delectedText = text
        } else {
            _delectedText = nil
        }
        let trailingOffset = _innerText.length
        text.replaceCharacters(in: NSRange(location: text.length, length: 0), with: "\r") // add for nextline caret
        text._bs_removeDiscontinuousAttributes(in: NSRange(location: trailingOffset, length: 1))
        text.removeAttribute(NSAttributedString.Key(rawValue: TextAttribute.textBorderAttributeName), range: NSRange(location: trailingOffset, length: 1))
        text.removeAttribute(NSAttributedString.Key(rawValue: TextAttribute.textBackgroundBorderAttributeName), range: NSRange(location: trailingOffset, length: 1))
        if _innerText.length == 0 {
            text._bs_setAttributes(_typingAttributesHolder._bs_attributes) // add for empty text caret
        }
        if _selectedTextRange.end.offset == _innerText.length {
            for (key, value) in _typingAttributesHolder._bs_attributes ?? [:] {
                text._bs_set(attribute: key, value: value, range: NSRange(location: trailingOffset, length: 1))
            }
        }
        let baseContext = traitCollection.bs_renderContext
        let renderContext = BSTextRenderContext(
            displayScale: baseContext.displayScale,
            colorScheme: baseContext.colorScheme,
            contrast: baseContext.contrast,
            layoutDirection: baseContext.layoutDirection,
            contentSizeCategory: baseContext.contentSizeCategory,
            pixelSnapPolicy: baseContext.pixelSnapPolicy,
            prefersExtendedRange: prefersExtendedRange
        )
        let containerSpec = _innerContainer.toContainerSpec()
        let canUseIncremental = BSLayoutConfiguration.enableParagraphIncrementalLayout
            && _innerContainer.linePositionModifier == nil
            && containerSpec.isRectangularHorizontal
            && !detected

        willChangeValue(forKey: "textLayout")
        if canUseIncremental {
            var prev = _lastIncrementalSnapshot
            var delta = _pendingEditDelta
            if prev != nil,
               (_lastLayoutContainerSpec != containerSpec || prev!.metrics.layoutMetricsKey != renderContext.layoutMetricsKey) {
                prev = nil
                delta = nil
            }
            if let currentPrev = prev, let currentDelta = delta {
                let beforeMax = currentPrev.textLength
                let afterLen = text.length
                if currentDelta.editedRangeBefore.location < 0
                    || currentDelta.editedRangeBefore.length < 0
                    || currentDelta.editedRangeBefore.location + currentDelta.editedRangeBefore.length > beforeMax
                    || currentDelta.editedRangeBefore.location + currentDelta.replacementLength > afterLen {
                    prev = nil
                    delta = nil
                }
            } else if prev != nil && delta == nil && _lastLayoutTextLength != text.length {
                prev = nil
            }
            let result = BSParagraphLayoutEngine.layout(
                text: text,
                range: NSRange(location: 0, length: text.length),
                container: containerSpec,
                metrics: renderContext,
                truncationToken: _innerContainer.truncationToken,
                previousSnapshot: prev,
                editDelta: delta
            )
            _lastIncrementalSnapshot = result.snapshot
            _lastLayoutContainerSpec = containerSpec
            _lastLayoutTextLength = text.length
            _pendingEditDelta = nil
            lastIncrementalDirtyParagraphCount = result.dirtyParagraphCount
            lastIncrementalReusedParagraphCount = result.reusedParagraphCount
            _innerLayout = TextLayout(
                snapshot: result.snapshot,
                container: _innerContainer,
                text: text,
                range: NSRange(location: 0, length: text.length)
            )
        } else {
            _invalidateIncrementalLayout()
            _innerLayout = TextLayout(container: _innerContainer, text: text)
            lastIncrementalDirtyParagraphCount = 0
            lastIncrementalReusedParagraphCount = 0
        }
        didChangeValue(forKey: "textLayout")
        var size: CGSize = _innerLayout?.textBoundingSize ?? .zero
        let visibleSize: CGSize = _getVisibleSize()
        if _innerContainer.isVerticalForm {
            size.height = visibleSize.height
            if size.width < visibleSize.width {
                size.width = visibleSize.width
            }
        } else {
            size.width = visibleSize.width
        }
        
        _containerView.set(layout: _innerLayout, with: 0)
        _containerView.frame = CGRect()
        _containerView.frame.size = size
        state.showingHighlight = false
        self.contentSize = size
        _updateVisibleViewportForTiling()
        _syncAttachmentProviderViews()
    }
    
    /// Update selection view immediately.
    /// This method should be called after "layout update" finished.
    func _updateSelectionView() {
        _selectionView.frame = _containerView.frame
        _selectionView.caretBlinks = false
        _selectionView.caretVisible = false
        _selectionView.selectionRects = nil
        _effectWindow?.hide(selectionDot: _selectionView)
        if _innerLayout == nil {
            return
        }
        
        var allRects = [TextSelectionRect]()
        var containsDot = false
        
        var selectedRange = _selectedTextRange
        if state.trackingTouch && _trackingRange != nil {
            selectedRange = _trackingRange!
        }
        
        if let markedRange = _markedTextRange {
            var rects = _innerLayout?.selectionRectsWithoutStartAndEnd(for: markedRange)
            if let aRects = rects {
                allRects.append(contentsOf: aRects)
            }
            if selectedRange.asRange.length > 0 {
                rects = _innerLayout?.selectionRectsWithOnlyStartAndEnd(for: selectedRange)
                if let aRects = rects {
                    allRects.append(contentsOf: aRects)
                    containsDot = aRects.count > 0
                }
            } else {
                let rect = _innerLayout!.caretRect(for: selectedRange.end)
                _selectionView.caretRect = _convertRect(fromLayout: rect)
                _selectionView.caretVisible = true
                _selectionView.caretBlinks = true
            }
        } else {
            if selectedRange.asRange.length == 0 {
                // only caret
                if isFirstResponder || state.trackingPreSelect {
                    let rect: CGRect = _innerLayout!.caretRect(for: selectedRange.end)
                    _selectionView.caretRect = _convertRect(fromLayout: rect)
                    _selectionView.caretVisible = true
                    if !state.trackingCaret && !state.trackingPreSelect {
                        _selectionView.caretBlinks = true
                    }
                }
            } else {
                // range selected
                if (isFirstResponder && !state.deleteConfirm) || (!isFirstResponder && state.selectedWithoutEdit) {
                    let rects = _innerLayout!.selectionRects(for: selectedRange)
                    allRects.append(contentsOf: rects)
                    containsDot = rects.count > 0
                } else if (!isFirstResponder && state.trackingPreSelect) || (isFirstResponder && state.deleteConfirm) {
                    let rects = _innerLayout!.selectionRectsWithoutStartAndEnd(for: selectedRange)
                    allRects.append(contentsOf: rects)
                }
            }
        }
        (allRects as NSArray).enumerateObjects({ rect, idx, stop in
            (rect as! TextSelectionRect).rect = self._convertRect(fromLayout: (rect as! TextSelectionRect).rect)
        })
        _selectionView.selectionRects = allRects
        if !state.firstShowDot && containsDot {
            state.firstShowDot = true
            /*
             The dot position may be wrong at the first time displayed.
             I can't find the reason. Here's a workaround.
             */
            DispatchQueue.main.asyncAfter(deadline: DispatchTime.now() + Double(Int64(0.02 * Double(NSEC_PER_SEC))) / Double(NSEC_PER_SEC), execute: {
                self._effectWindow?.show(selectionDot: self._selectionView)
            })
        }
        _effectWindow?.show(selectionDot: _selectionView)
        
        if containsDot {
            _startSelectionDotFixTimer()
        } else {
            _endSelectionDotFixTimer()
        }
    }
    
    /// Update inner contains's size.
    func _updateInnerContainerSize() {
        var size: CGSize = _getVisibleSize()
        if _innerContainer.isVerticalForm {
            size.width = CGFloat.greatestFiniteMagnitude
        } else {
            size.height = CGFloat.greatestFiniteMagnitude
        }
        _innerContainer.size = size
    }
    
    /// Update placeholder before runloop sleep/end.
    func _commitPlaceholderUpdate() {
        #if !TARGET_INTERFACE_BUILDER
        state.placeholderNeedUpdate = true
        TextTransaction(target: self, selector: #selector(self._updatePlaceholderIfNeeded)).commit()
        #else
        _updatePlaceholder()
        #endif
    }
    
    /// Update placeholder if needed.
    @objc func _updatePlaceholderIfNeeded() {
        if state.placeholderNeedUpdate {
            state.placeholderNeedUpdate = false
            _updatePlaceholder()
        }
    }
    
    /// Update placeholder immediately.
    func _updatePlaceholder() {
        var frame = CGRect.zero
        _placeHolderView.image = nil
        _placeHolderView.frame = frame
        if (placeholderAttributedText?.length ?? 0) > 0 {
            guard let container = _innerContainer.copy() as? TextContainer else {
                return
            }
            container.size = bounds.size
            container.truncationType = TextTruncationType.end
            container.truncationToken = nil
            guard let layout = TextLayout(container: container, text: placeholderAttributedText) else {
                return
            }
            let size: CGSize = layout.textBoundingSize
            let needDraw: Bool = size.width > 1 && size.height > 1
            if needDraw {
                let format = UIGraphicsImageRendererFormat()
                format.scale = 0
                format.opaque = false
                let renderer = UIGraphicsImageRenderer(size: size, format: format)
                let image = renderer.image { rendererContext in
                    layout.draw(in: rendererContext.cgContext, size: size, debug: debugOption)
                }
                _placeHolderView.image = image
                frame.size = image.size
                if container.isVerticalForm {
                    frame.origin.x = bounds.size.width - image.size.width
                } else {
                    frame.origin = CGPoint.zero
                }
                _placeHolderView.frame = frame
            }
        }
    }
    
    /// Update the `_selectedTextRange` to a single position by `_trackingPoint`.
    func _updateTextRangeByTrackingCaret() {
        if !state.trackingTouch {
            return
        }
        
        let trackingPoint = _convertPoint(toLayout: _trackingPoint)
        
        if var newPos = _innerLayout?.closestPosition(to: trackingPoint) {
            newPos = _correctedTextPosition(newPos)!
            if let markedRange = _markedTextRange {
                if newPos.compare(markedRange.start) == .orderedAscending {
                    newPos = markedRange.start
                } else if newPos.compare(markedRange.end) == .orderedDescending {
                    newPos = markedRange.end
                }
            }
            _trackingRange = TextRange.range(with: NSRange(location: newPos.offset, length: 0), affinity: newPos.affinity)
        }
    }
    
    /// Update the `_selectedTextRange` to a new range by `_trackingPoint` and `_state.trackingGrabber`.
    func _updateTextRangeByTrackingGrabber() {
        if !state.trackingTouch || state.trackingGrabber == .none {
            return
        }
        
        let isStart = (state.trackingGrabber == .start)
        var magPoint = _trackingPoint
        magPoint.y += kMagnifierRangedTrackFix
        magPoint = _convertPoint(toLayout: magPoint)
        var position: TextPosition? = _innerLayout?.position(for: magPoint, oldPosition: (isStart ? _selectedTextRange.start : _selectedTextRange.end), otherPosition: (isStart ? _selectedTextRange.end : _selectedTextRange.start))
        if position != nil {
            position = _correctedTextPosition(position)
            if (position?.offset ?? 0) > _innerText.length {
                position = TextPosition.position(with: _innerText.length)
            }
            _trackingRange = TextRange.range(with: (isStart ? position! : _selectedTextRange.start), end: (isStart ? _selectedTextRange.end : position!))
        }
    }
    
    /// Update the `_selectedTextRange` to a new range/position by `_trackingPoint`.
    func _updateTextRangeByTrackingPreSelect() {
        if !state.trackingTouch {
            return
        }
        _trackingRange = _getClosestTokenRange(at: _trackingPoint)
    }
    
    /// Show or update `_magnifierCaret` based on `_trackingPoint`, and hide `_magnifierRange`.
    func _showMagnifierCaret() {
        if TextUtilities.isAppExtension {
            return
        }
        
        if state.showingMagnifierRanged {
            state.showingMagnifierRanged = false
            _effectWindow?.hide(_magnifierRanged)
        }
        
        _magnifierCaret.hostPopoverCenter = _trackingPoint
        _magnifierCaret.hostCaptureCenter = _trackingPoint
        if !state.showingMagnifierCaret {
            state.showingMagnifierCaret = true
            _effectWindow?.show(_magnifierCaret)
        } else {
            _effectWindow?.move(_magnifierCaret)
        }
    }
    
    /// Show or update `_magnifierRanged` based on `_trackingPoint`, and hide `_magnifierCaret`.
    internal func _showMagnifierRanged() {
        if TextUtilities.isAppExtension {
            return
        }
        
        if isVerticalForm {
            // hack for vertical form...
            _showMagnifierCaret()
            return
        }
        
        if state.showingMagnifierCaret {
            state.showingMagnifierCaret = false
            _effectWindow?.hide(_magnifierCaret)
        }
        
        var magPoint = _trackingPoint
        if isVerticalForm {
            magPoint.x += kMagnifierRangedTrackFix
        } else {
            magPoint.y += kMagnifierRangedTrackFix
        }
        
        var selectedRange = _selectedTextRange
        if state.trackingTouch && _trackingRange != nil {
            selectedRange = _trackingRange!
        }
        
        var position: TextPosition?
        if _markedTextRange != nil {
            position = selectedRange.end
        } else {
            position = _innerLayout?.position(for: _convertPoint(toLayout: magPoint), oldPosition: (state.trackingGrabber == .start ? selectedRange.start : selectedRange.end), otherPosition: (state.trackingGrabber == .start ? selectedRange.end : selectedRange.start))
        }
        
        let lineIndex = _innerLayout?.lineIndex(for: position) ?? 0
        if lineIndex < _innerLayout?.lines.count ?? 0 {
            let line = _innerLayout!.lines[lineIndex]
            let lineRect: CGRect = _convertRect(fromLayout: line.bounds)
            if isVerticalForm {
                magPoint.x = TextUtilities.textClamp(x: magPoint.x, low: lineRect.minX, high: lineRect.maxX)
            } else {
                
                magPoint.y = TextUtilities.textClamp(x: magPoint.y, low: lineRect.minY, high: lineRect.maxY)
            }
            var linePoint: CGPoint = _innerLayout!.linePosition(for: position)
            linePoint = _convertPoint(fromLayout: linePoint)
            
            var popoverPoint: CGPoint = linePoint
            if isVerticalForm {
                popoverPoint.x = linePoint.x + _magnifierRangedOffset
            } else {
                popoverPoint.y = linePoint.y + _magnifierRangedOffset
            }
            
            var capturePoint: CGPoint = .zero
            if isVerticalForm {
                capturePoint.x = linePoint.x + kMagnifierRangedCaptureOffset
                capturePoint.y = linePoint.y
            } else {
                capturePoint.x = linePoint.x
                capturePoint.y = linePoint.y + kMagnifierRangedCaptureOffset
            }
            
            _magnifierRanged.hostPopoverCenter = popoverPoint
            _magnifierRanged.hostCaptureCenter = capturePoint
            if !state.showingMagnifierRanged {
                state.showingMagnifierRanged = true
                _effectWindow?.show(_magnifierRanged)
            } else {
                _effectWindow?.move(_magnifierRanged)
            }
        }
    }
    
    /// Update the showing magnifier.
    internal func _updateMagnifier() {
        if TextUtilities.isAppExtension {
            return
        }
        
        if state.showingMagnifierCaret {
            _effectWindow?.move(_magnifierCaret)
        }
        if state.showingMagnifierRanged {
            _effectWindow?.move(_magnifierRanged)
        }
    }
    
    /// Hide the `_magnifierCaret` and `_magnifierRanged`.
    internal func _hideMagnifier() {
        if TextUtilities.isAppExtension {
            return
        }
        
        if state.showingMagnifierCaret || state.showingMagnifierRanged {
            // disable touch began temporary to ignore caret animation overlap
            state.ignoreTouchBegan = true
            
            DispatchQueue.main.asyncAfter(deadline: DispatchTime.now() + Double(Int64(0.15 * Double(NSEC_PER_SEC))) / Double(NSEC_PER_SEC), execute: { [weak self] in
                if let strongSelf = self {
                    strongSelf.state.ignoreTouchBegan = false
                }
            })
        }
        
        if state.showingMagnifierCaret {
            state.showingMagnifierCaret = false
            _effectWindow?.hide(_magnifierCaret)
        }
        if state.showingMagnifierRanged {
            state.showingMagnifierRanged = false
            _effectWindow?.hide(_magnifierRanged)
        }
    }
    
    /// Show and update the edit menu (UIEditMenuInteraction on iOS 16+, UIMenuController fallback on iOS 13–15).
    internal func _showMenu() {
        var rect: CGRect
        if _selectionView.caretVisible {
            rect = _selectionView.caretView.frame
        } else if let rects = _selectionView.selectionRects, rects.count > 0 {
            var sRect = rects.first!
            rect = sRect.rect
            for i in 1..<rects.count {
                sRect = rects[i]
                rect = rect.union(sRect.rect)
            }
            
            let inter: CGRect = rect.intersection(bounds)
            if !inter.isNull && inter.size.height > 1 {
                rect = inter //clip to bounds
            } else {
                if rect.minY < bounds.minY {
                    rect.size.height = 1
                    rect.origin.y = bounds.minY
                } else {
                    rect.size.height = 1
                    rect.origin.y = bounds.maxY
                }
            }
            
            let mgr = TextKeyboardManager.default
            if mgr.keyboardVisible {
                let kbRect = mgr.convert(mgr.keyboardFrame, to: self)
                let kbInter: CGRect = rect.intersection(kbRect)
                if !kbInter.isNull && kbInter.size.height > 1 && kbInter.size.width > 1 {
                    // self is covered by keyboard
                    if kbInter.minY > rect.minY {
                        // keyboard at bottom
                        rect.size.height -= kbInter.size.height
                    } else if kbInter.maxY < rect.maxY {
                        // keyboard at top
                        rect.origin.y += kbInter.size.height
                        rect.size.height -= kbInter.size.height
                    }
                }
            }
        } else {
            rect = _selectionView.bounds
        }
        
        if !isFirstResponder {
            if !_containerView.isFirstResponder {
                _containerView.becomeFirstResponder()
            }
        }
        
        if isFirstResponder || _containerView.isFirstResponder {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) { [weak self] in
                guard let strongSelf = self else { return }
                let targetRect = rect.standardized
                if #available(iOS 16.0, *) {
                    let interaction: UIEditMenuInteraction
                    if let existing = strongSelf._editMenuInteractionStorage as? UIEditMenuInteraction {
                        interaction = existing
                    } else {
                        let menuDelegate = BSTextEditMenuInteractionDelegate(textView: strongSelf)
                        interaction = UIEditMenuInteraction(delegate: menuDelegate)
                        objc_setAssociatedObject(interaction, &kBSTextEditMenuDelegateKey, menuDelegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                        strongSelf._selectionView.addInteraction(interaction)
                        strongSelf._editMenuInteractionStorage = interaction
                    }
                    let sourcePoint = CGPoint(x: targetRect.midX, y: targetRect.minY)
                    let config = UIEditMenuConfiguration(identifier: nil, sourcePoint: sourcePoint)
                    strongSelf.state.showingMenu = true
                    interaction.presentEditMenu(with: config)
                } else {
                    let menu = UIMenuController.shared
                    strongSelf.state.showingMenu = true
                    menu.showMenu(from: strongSelf._selectionView, rect: targetRect)
                }
            }
        }
    }
    
    /// Hide the edit menu.
    internal func _hideMenu() {
        if state.showingMenu {
            state.showingMenu = false
            if #available(iOS 16.0, *) {
                (_editMenuInteractionStorage as? UIEditMenuInteraction)?.dismissMenu()
            } else {
                UIMenuController.shared.hideMenu(from: _selectionView)
            }
        }
        if _containerView.isFirstResponder {
            state.ignoreFirstResponder = true
            _containerView.resignFirstResponder() // it will call [self becomeFirstResponder], ignore it temporary.
            state.ignoreFirstResponder = false
        }
    }
    
    /// Show highlight layout based on `_highlight` and `_highlightRange`
    /// If the `_highlightLayout` is nil, try to create.
    internal func _showHighlight(animated: Bool) {
        let fadeDuration: TimeInterval = animated ? kTextViewHighlightFadeDuration : 0
        if _highlight == nil {
            return
        }
        if _highlightLayout == nil {
            let hiText = (_delectedText ?? _innerText)
            let newAttrs = _highlight!.attributes
            for (key, value) in newAttrs {
                hiText._bs_set(attribute: key, value: value, range: _highlightRange)
            }
            
            _highlightLayout = TextLayout(container: _innerContainer, text: hiText)
            if _highlightLayout == nil {
                _highlight = nil
            }
        }
        
        if (_highlightLayout != nil) && !state.showingHighlight {
            state.showingHighlight = true
            _containerView.set(layout: _highlightLayout, with: fadeDuration)
        }
    }
    
    /// Show `_innerLayout` instead of `_highlightLayout`.
    /// It does not destory the `_highlightLayout`.
    internal func _hideHighlight(animated: Bool) {
        let fadeDuration: TimeInterval = animated ? kTextViewHighlightFadeDuration : 0
        if state.showingHighlight {
            state.showingHighlight = false
            _containerView.set(layout: _innerLayout, with: fadeDuration)
        }
    }
    
    /// Show `_innerLayout` and destory the `_highlight` and `_highlightLayout`.
    internal func _removeHighlight(animated: Bool) {
        _hideHighlight(animated: animated)
        _highlight = nil
        _highlightLayout = nil
    }
    
    /// Scroll current selected range to visible.
    @objc internal func _scrollSelectedRangeToVisible() {
        _scrollRangeToVisible(_selectedTextRange)
    }
    
    /// Scroll range to visible, take account into keyboard and insets.
    internal func _scrollRangeToVisible(_ range: TextRange?) {
        if range == nil {
            return
        }
        var rect: CGRect = _innerLayout!.rect(for: range)
        if rect.isNull {
            return
        }
        rect = _convertRect(fromLayout: rect)
        rect = _containerView.convert(rect, to: self)
        
        if rect.size.width < 1 {
            rect.size.width = 1
        }
        if rect.size.height < 1 {
            rect.size.height = 1
        }
        let extend: CGFloat = 3
        
        var insetModified = false
        let mgr = TextKeyboardManager.default
        
        if mgr.keyboardVisible && (window != nil) && (superview != nil) && isFirstResponder && !isVerticalForm {
            var bounds: CGRect = self.bounds
            bounds.origin = CGPoint.zero
            var kbRect = mgr.convert(mgr.keyboardFrame, to: self)
            kbRect.origin.y -= extraAccessoryViewHeight
            kbRect.size.height += extraAccessoryViewHeight
            
            kbRect.origin.x -= contentOffset.x
            kbRect.origin.y -= contentOffset.y
            let inter: CGRect = bounds.intersection(kbRect)
            if !inter.isNull && inter.size.height > 1 && inter.size.width > extend {
                // self is covered by keyboard
                if inter.minY > bounds.minY {
                    // keyboard below self.top
                    
                    var originalContentInset = self.contentInset
                    var originalScrollIndicatorInsets = self.verticalScrollIndicatorInsets
                    if _insetModifiedByKeyboard {
                        originalContentInset = self._originalContentInset
                        originalScrollIndicatorInsets = self._originalScrollIndicatorInsets
                    }
                    
                    if originalContentInset.bottom < inter.size.height + extend {
                        insetModified = true
                        if !_insetModifiedByKeyboard {
                            _insetModifiedByKeyboard = true
                            originalContentInset = contentInset
                            originalScrollIndicatorInsets = verticalScrollIndicatorInsets
                        }
                        var newInset: UIEdgeInsets = originalContentInset
                        var newIndicatorInsets: UIEdgeInsets = originalScrollIndicatorInsets
                        newInset.bottom = inter.size.height + extend
                        newIndicatorInsets.bottom = newInset.bottom
                        
                        let curve = UIView.AnimationOptions(rawValue: 7 << 16)
                        
                        UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, curve], animations: {
                            super.contentInset = newInset
                            super.verticalScrollIndicatorInsets = newIndicatorInsets
                            super.horizontalScrollIndicatorInsets = newIndicatorInsets
                            self.scrollRectToVisible(rect.insetBy(dx: -extend, dy: -extend), animated: false)
                        })
                    }
                    
                }
            }
        }
        
        if !insetModified {
            UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut], animations: {
                self._restoreInsets(animated: false)
                self.scrollRectToVisible(rect.insetBy(dx: -extend, dy: -extend), animated: false)
            })
        }
    }
    
    /// Restore contents insets if modified by keyboard.
    internal func _restoreInsets(animated: Bool) {
        if _insetModifiedByKeyboard {
            _insetModifiedByKeyboard = false
            if animated {
                UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut], animations: {
                    super.contentInset = self._originalContentInset
                    super.verticalScrollIndicatorInsets = self._originalScrollIndicatorInsets
                    super.horizontalScrollIndicatorInsets = self._originalScrollIndicatorInsets
                })
            } else {
                super.contentInset = _originalContentInset
                super.verticalScrollIndicatorInsets = _originalScrollIndicatorInsets
                super.horizontalScrollIndicatorInsets = _originalScrollIndicatorInsets
            }
        }
    }
    
    /// Keyboard frame changed, scroll the caret to visible range, or modify the content insets.
    internal func _keyboardChanged() {
        if !isFirstResponder {
            return
        }
        DispatchQueue.main.asyncAfter(deadline: DispatchTime.now() + Double(Int64(0 * Double(NSEC_PER_SEC))) / Double(NSEC_PER_SEC), execute: {
            if TextKeyboardManager.default.keyboardVisible {
                self._scrollRangeToVisible(self._selectedTextRange)
            } else {
                self._restoreInsets(animated: true)
            }
            self._updateMagnifier()
            if self.state.showingMenu {
                self._showMenu()
            }
        })
    }
    
    /// Start long press timer, used for 'highlight' range text action.
    internal func _startLongPressTimer() {
        _longPressTimer?.invalidate()
        let timer = Timer(timeInterval: kTextViewLongPressMinimumDuration, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?._trackDidLongPress()
            }
        }
        _longPressTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    
    /// Invalidate the long press timer.
    internal func _endLongPressTimer() {
        _longPressTimer?.invalidate()
        _longPressTimer = nil
    }
    
    /// Long press detected.
    @objc
    internal func _trackDidLongPress() {
        _endLongPressTimer()
        
        var dealLongPressAction = false
        if state.showingHighlight {
            _hideMenu()
            
            var rect: CGRect = _innerLayout!.rect(for: TextRange(range: _highlightRange))
            rect = _convertRect(fromLayout: rect)
            let handledBySpec = _dispatchHighlightAction(trigger: .longPress, at: _highlightRange, rect: rect)
            if handledBySpec {
                dealLongPressAction = true
            }
            if let action = _highlight?.longPressAction {
                dealLongPressAction = true
                action(self, _innerText, _highlightRange, rect)
                _endTouchTracking()
            } else if handledBySpec {
                _endTouchTracking()
            } else {
                var shouldHighlight = true
                if let d = _outerDelegate {
                    if let s = d.textView?(self, shouldLongPress: _highlight!, in: _highlightRange) {
                        shouldHighlight = s
                    }
                    if shouldHighlight {
                        dealLongPressAction = true
                        d.textView?(self, didLongPress: _highlight!, in: _highlightRange, rect: rect)
                        _endTouchTracking()
                    }
                }
            }
        }
        
        if !dealLongPressAction {
            _removeHighlight(animated: false)
            if state.trackingTouch {
                if (state.trackingGrabber != .none) {
                    panGestureRecognizer.isEnabled = false
                    _hideMenu()
                    _showMagnifierRanged()
                } else if isFirstResponder {
                    panGestureRecognizer.isEnabled = false
                    _selectionView.caretBlinks = false
                    state.trackingCaret = true
                    let trackingPoint: CGPoint = _convertPoint(toLayout: _trackingPoint)
                    var newPos = _innerLayout?.closestPosition(to: trackingPoint)
                    newPos = _correctedTextPosition(newPos)
                    if newPos != nil {
                        if let m = _markedTextRange {
                            if newPos?.compare(m.start) != .orderedDescending {
                                newPos = m.start
                            } else if newPos?.compare(m.end) != .orderedAscending {
                                newPos = m.end
                            }
                        }
                        _trackingRange = TextRange(range: NSRange(location: newPos?.offset ?? 0, length: 0), affinity: newPos!.affinity)
                        _updateSelectionView()
                    }
                    _hideMenu()
                    
                    if _markedTextRange != nil {
                        _showMagnifierRanged()
                    } else {
                        _showMagnifierCaret()
                    }
                } else if isSelectable {
                    panGestureRecognizer.isEnabled = false
                    state.trackingPreSelect = true
                    state.selectedWithoutEdit = false
                    _updateTextRangeByTrackingPreSelect()
                    _updateSelectionView()
                    _showMagnifierCaret()
                }
            }
        }
    }
    
    /// Start auto scroll timer, used for auto scroll tick.
    internal func _startAutoScrollTimer() {
        if _autoScrollTimer == nil {
            let timer = Timer(timeInterval: kAutoScrollMinimumDuration, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?._trackDidTickAutoScroll()
                }
            }
            _autoScrollTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }
    
    /// Invalidate the auto scroll, and restore the text view state.
    internal func _endAutoScrollTimer() {
        if state.autoScrollTicked {
            flashScrollIndicators()
        }
        _autoScrollTimer?.invalidate()
        _autoScrollTimer = nil
        _autoScrollOffset = 0
        _autoScrollAcceleration = 0
        state.autoScrollTicked = false
        
        if _magnifierCaret.captureDisabled {
            _magnifierCaret.captureDisabled = false
            if state.showingMagnifierCaret {
                _showMagnifierCaret()
            }
        }
        if _magnifierRanged.captureDisabled {
            _magnifierRanged.captureDisabled = false
            if state.showingMagnifierRanged {
                _showMagnifierRanged()
            }
        }
    }
    
    /// Auto scroll ticked by timer.
    @objc
    internal func _trackDidTickAutoScroll() {
        if _autoScrollOffset != 0 {
            _magnifierCaret.captureDisabled = true
            _magnifierRanged.captureDisabled = true
            
            var offset: CGPoint = contentOffset
            if isVerticalForm {
                offset.x += _autoScrollOffset
                
                if _autoScrollAcceleration > 0 {
                    offset.x += (_autoScrollOffset > 0 ? 1 : -1) * CGFloat(_autoScrollAcceleration) * CGFloat(_autoScrollAcceleration) * CGFloat(0.5)
                }
                _autoScrollAcceleration += 1
                offset.x = CGFloat(round(Double(offset.x)))
                if _autoScrollOffset < 0 {
                    if offset.x < -contentInset.left {
                        offset.x = -contentInset.left
                    }
                } else {
                    let maxOffsetX: CGFloat = contentSize.width - bounds.size.width + contentInset.right
                    if offset.x > maxOffsetX {
                        offset.x = maxOffsetX
                    }
                }
                if offset.x < -contentInset.left {
                    offset.x = -contentInset.left
                }
            } else {
                offset.y += _autoScrollOffset
                if _autoScrollAcceleration > 0 {
                    offset.y += (_autoScrollOffset > 0 ? 1 : -1) * CGFloat(_autoScrollAcceleration) * CGFloat(_autoScrollAcceleration) * CGFloat(0.5)
                }
                _autoScrollAcceleration += 1
                offset.y = CGFloat(round(Double(offset.y)))
                if _autoScrollOffset < 0 {
                    if offset.y < -contentInset.top {
                        offset.y = -contentInset.top
                    }
                } else {
                    let maxOffsetY: CGFloat = contentSize.height - bounds.size.height + contentInset.bottom
                    if offset.y > maxOffsetY {
                        offset.y = maxOffsetY
                    }
                }
                if offset.y < -contentInset.top {
                    offset.y = -contentInset.top
                }
            }
            
            var shouldScroll: Bool
            if isVerticalForm {
                shouldScroll = abs(Float(offset.x - contentOffset.x)) > 0.5
            } else {
                shouldScroll = abs(Float(offset.y - contentOffset.y)) > 0.5
            }
            
            if shouldScroll {
                state.autoScrollTicked = true
                _trackingPoint.x += offset.x - contentOffset.x
                _trackingPoint.y += offset.y - contentOffset.y
                UIView.animate(withDuration: kAutoScrollMinimumDuration, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveLinear], animations: {
                    self.contentOffset = offset
                }) { finished in
                    if self.state.trackingTouch {
                        if (self.state.trackingGrabber != .none) {
                            self._showMagnifierRanged()
                            self._updateTextRangeByTrackingGrabber()
                        } else if self.state.trackingPreSelect {
                            self._showMagnifierCaret()
                            self._updateTextRangeByTrackingPreSelect()
                        } else if self.state.trackingCaret {
                            if self._markedTextRange != nil {
                                self._showMagnifierRanged()
                            } else {
                                self._showMagnifierCaret()
                            }
                            self._updateTextRangeByTrackingCaret()
                        }
                        self._updateSelectionView()
                    }
                }
            } else {
                _endAutoScrollTimer()
            }
        } else {
            _endAutoScrollTimer()
        }
    }
    
    /// End current touch tracking (if is tracking now), and update the state.
    internal func _endTouchTracking() {
        if !state.trackingTouch {
            return
        }
        
        state.trackingTouch = false
        state.trackingGrabber = .none
        state.trackingCaret = false
        state.trackingPreSelect = false
        state.touchMoved = .none
        state.deleteConfirm = false
        state.clearsOnInsertionOnce = false
        _trackingRange = nil
        _selectionView.caretBlinks = true
        
        _removeHighlight(animated: true)
        _hideMagnifier()
        _endLongPressTimer()
        _endAutoScrollTimer()
        _updateSelectionView()
        
        panGestureRecognizer.isEnabled = isScrollEnabled
    }
    
    /// Start a timer to fix the selection dot.
    internal func _startSelectionDotFixTimer() {
        _selectionDotFixTimer?.invalidate()
        let timer = Timer(timeInterval: 1 / 15.0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?._fixSelectionDot()
            }
        }
        _selectionDotFixTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    
    /// End the timer.
    internal func _endSelectionDotFixTimer() {
        _selectionDotFixTimer?.invalidate()
        _selectionDotFixTimer = nil
    }
    
    /// If it shows selection grabber and this view was moved by super view,
    /// update the selection dot in window.
    @objc
    internal func _fixSelectionDot() {
        if TextUtilities.isAppExtension {
            return
        }
        let origin = bs_convertPoint(CGPoint.zero, toViewOrWindow: _effectWindow)
        if !origin.equalTo(_previousOriginInWindow) {
            _previousOriginInWindow = origin
            _effectWindow?.hide(selectionDot: _selectionView)
            _effectWindow?.show(selectionDot: _selectionView)
        }
    }
    
    /// Try to get the character range/position with word granularity from the tokenizer.
    internal func _getClosestTokenRange(at position: TextPosition?) -> TextRange? {
        
        guard let position = _correctedTextPosition(position) else {
            return nil
        }
//        var range: TextRange? = nil
//        if true  {       // tokenizer
            var range = tokenizer.rangeEnclosingPosition(position, with: .word, inDirection: UITextDirection(rawValue: UITextStorageDirection.forward.rawValue)) as? TextRange
            if range?.asRange.length == 0 {
                range = tokenizer.rangeEnclosingPosition(position, with: .word, inDirection: UITextDirection(rawValue: UITextStorageDirection.backward.rawValue)) as? TextRange
            }
//        }
        
        if range == nil || range?.asRange.length == 0 {
            range = _innerLayout?.textRange(byExtending: position, in: UITextLayoutDirection.right, offset: 1)
            range = _correctedTextRange(range)
            if range?.asRange.length == 0 {
                range = _innerLayout?.textRange(byExtending: position, in: UITextLayoutDirection.left, offset: 1)
                range = _correctedTextRange(range)
            }
        } else {
            let extStart: TextRange? = _innerLayout?.textRange(byExtending: range?.start)
            let extEnd: TextRange? = _innerLayout?.textRange(byExtending: range?.end)
            if let es = extStart, let ee = extEnd {
                let arr = ([es.start, es.end, ee.start, ee.end] as NSArray).sortedArray(using: #selector(es.start.compare(_:)))
                range = TextRange(start: arr.first as! TextPosition, end: arr.last as! TextPosition)
            }
        }
        
        range = _correctedTextRange(range)
        if range?.asRange.length == 0 {
            range = TextRange(range: NSRange(location: 0, length: _innerText.length))
        }
        
        return _correctedTextRange(range)
    }
    
    /// Try to get the character range/position with word granularity from the tokenizer.
    internal func _getClosestTokenRange(at point: CGPoint) -> TextRange? {
        var point = point
        point = _convertPoint(toLayout: point)
        var touchRange: TextRange? = _innerLayout?.closestTextRange(at: point)
        touchRange = _correctedTextRange(touchRange)
        
        if true {  // tokenizer
            let encEnd = tokenizer.rangeEnclosingPosition(touchRange!.end, with: .word, inDirection: UITextDirection(rawValue: UITextStorageDirection.backward.rawValue)) as? TextRange
            let encStart = tokenizer.rangeEnclosingPosition(touchRange!.start, with: .word, inDirection: UITextDirection(rawValue: UITextStorageDirection.forward.rawValue)) as? TextRange
            if let es = encStart, let ee = encEnd {
                let arr = ([es.start, es.end, ee.start, ee.end] as NSArray).sortedArray(using: #selector(es.start.compare(_:)))
                touchRange = TextRange(start: arr.first as! TextPosition, end: arr.last as! TextPosition)
            }
        }
        
        if touchRange != nil {
            let extStart: TextRange? = _innerLayout?.textRange(byExtending: touchRange!.start)
            let extEnd: TextRange? = _innerLayout?.textRange(byExtending: touchRange!.end)
            if let es = extStart, let ee = extEnd {
                let arr = ([es.start, es.end, ee.start, ee.end] as NSArray).sortedArray(using: #selector(es.start.compare(_:)))
                touchRange = TextRange(start: arr.first as! TextPosition, end: arr.last as! TextPosition)
            }
        }
        
        if touchRange == nil {
            touchRange = TextRange()
        }
        
        if _innerText.length > 0, let r = touchRange?.asRange, r.length == 0 {
            touchRange = TextRange(range: NSRange(location: 0, length: _innerText.length))
        }
        
        return touchRange
    }
    
    /// Try to get the highlight property. If exist, the range will be returnd by the range pointer.
    /// If the delegate ignore the highlight, returns nil.
    internal func _getHighlight(at point: CGPoint, range: NSRangePointer?) -> TextHighlight? {
        var point = point
        if !isHighlightable || _innerLayout?.containsHighlight == nil {
            return nil
        }
        point = _convertPoint(toLayout: point)
        var textRange: TextRange? = _innerLayout?.textRange(at: point)
        textRange = _correctedTextRange(textRange)
        if textRange == nil {
            return nil
        }
        var startIndex = textRange?.start.offset ?? 0
        if startIndex == _innerText.length {
            if startIndex == 0 {
                return nil
            } else {
                startIndex = startIndex - 1
            }
        }
        let highlightRange = NSRangePointer.allocate(capacity: 1)
        defer {
            highlightRange.deallocate()
        }
        let text = _delectedText ?? _innerText
        guard let highlight = text.attribute(NSAttributedString.Key(rawValue: TextAttribute.textHighlightAttributeName), at: startIndex, longestEffectiveRange: highlightRange, in: NSRange(location: 0, length: _innerText.length)) as? TextHighlight else {
            return nil
        }
        
        var shouldTap = true
        var shouldLongPress = true
        if highlight.tapAction == nil && highlight.longPressAction == nil {
            if let d = _outerDelegate {
                if let t = d.textView?(self, shouldTap: highlight, in: highlightRange.pointee) {
                    shouldTap = t
                }
                if let l = d.textView?(self, shouldLongPress: highlight, in: highlightRange.pointee) {
                    shouldLongPress = l
                }
            }
        }
        if !shouldTap && !shouldLongPress {
            return nil
        }
        
        range?.pointee = highlightRange.pointee
        
        return highlight
    }
    
    /// Return the ranged magnifier popover offset from the baseline, base on `_trackingPoint`.
    func _getMagnifierRangedOffset() -> CGFloat {
        var magPoint: CGPoint = _trackingPoint
        magPoint = _convertPoint(toLayout: magPoint)
        if isVerticalForm {
            magPoint.x += kMagnifierRangedTrackFix
        } else {
            magPoint.y += kMagnifierRangedTrackFix
        }
        let position = _innerLayout?.closestPosition(to: magPoint)
        let lineIndex = _innerLayout?.lineIndex(for: position) ?? 0
        if lineIndex < (_innerLayout?.lines.count ?? 0) {
            let line = _innerLayout!.lines[lineIndex]
            if isVerticalForm {
                magPoint.x = TextUtilities.textClamp(x: magPoint.x, low: line.left, high: line.right)
                return magPoint.x - line.position.x + kMagnifierRangedPopoverOffset
            } else {
                
                magPoint.y = TextUtilities.textClamp(x: magPoint.y, low: line.top, high: line.bottom)
                return magPoint.y - line.position.y + kMagnifierRangedPopoverOffset
            }
        } else {
            return 0
        }
    }
    
    /// Return a TextMoveDirection from `_touchBeganPoint` to `_trackingPoint`.
    internal func _getMoveDirection() -> TextMoveDirection {
        let moveH = _trackingPoint.x - _touchBeganPoint.x
        let moveV = _trackingPoint.y - _touchBeganPoint.y
        if abs(Float(moveH)) > abs(Float(moveV)) {
            if abs(Float(moveH)) > kTextViewLongPressAllowableMovement {
                return moveH > 0 ? TextMoveDirection.right : TextMoveDirection.left
            }
        } else {
            if abs(Float(moveV)) > kTextViewLongPressAllowableMovement {
                return moveV > 0 ? TextMoveDirection.bottom : TextMoveDirection.top
            }
        }
        return .none
    }
    
    /// Get the auto scroll offset in one tick time.
    internal func _getAutoscrollOffset() -> CGFloat {
        if !state.trackingTouch {
            return 0
        }
        
        var bounds: CGRect = self.bounds
        bounds.origin = CGPoint.zero
        let mgr = TextKeyboardManager.default
        if mgr.keyboardVisible && (window != nil) && (superview != nil) && isFirstResponder && !isVerticalForm {
            var kbRect = mgr.convert(mgr.keyboardFrame, to: self)
            kbRect.origin.y -= extraAccessoryViewHeight
            kbRect.size.height += extraAccessoryViewHeight
            
            kbRect.origin.x -= contentOffset.x
            kbRect.origin.y -= contentOffset.y
            let inter: CGRect = bounds.intersection(kbRect)
            if !inter.isNull && inter.size.height > 1 && inter.size.width > 1 {
                if inter.minY > bounds.minY {
                    bounds.size.height -= inter.size.height
                }
            }
        }
        
        var point = _trackingPoint
        point.x -= contentOffset.x
        point.y -= contentOffset.y
        
        let maxOfs: CGFloat = 32 // a good value ~
        var ofs: CGFloat = 0
        if isVerticalForm {
            if point.x < contentInset.left {
                ofs = (point.x - contentInset.left - 5) * 0.5
                if ofs < -maxOfs {
                    ofs = -maxOfs
                }
            } else if point.x > bounds.size.width {
                ofs = ((point.x - bounds.size.width) + 5) * 0.5
                if ofs > maxOfs {
                    ofs = maxOfs
                }
            }
        } else {
            if point.y < contentInset.top {
                ofs = (point.y - contentInset.top - 5) * 0.5
                if ofs < -maxOfs {
                    ofs = -maxOfs
                }
            } else if point.y > bounds.size.height {
                ofs = ((point.y - bounds.size.height) + 5) * 0.5
                if ofs > maxOfs {
                    ofs = maxOfs
                }
            }
        }
        return ofs
    }
    
    /// Visible size based on bounds and insets
    internal func _getVisibleSize() -> CGSize {
        var visibleSize: CGSize = bounds.size
        visibleSize.width -= contentInset.left + contentInset.right
        visibleSize.height -= contentInset.top + contentInset.bottom
        if visibleSize.width < 0 {
            visibleSize.width = 0
        }
        if visibleSize.height < 0 {
            visibleSize.height = 0
        }
        return visibleSize
    }
    
    /// Returns whether the text view can paste data from pastboard.
    internal func _isTextPositionValid(_ position: TextPosition?) -> Bool {
        guard let position = position else {
            return false
        }
        if position.offset < 0 {
            return false
        }
        if position.offset > _innerText.length {
            return false
        }
        if position.offset == 0 && position.affinity == TextAffinity.backward {
            return false
        }
        if position.offset == _innerText.length && position.affinity == TextAffinity.backward {
            return false
        }
        return true
    }
    
    /// Whether the range is valid (not out of bounds).
    internal func _isTextRangeValid(_ range: TextRange?) -> Bool {
        if !_isTextPositionValid(range?.start) {
            return false
        }
        if !_isTextPositionValid(range?.end) {
            return false
        }
        return true
    }
    
    /// Correct the position if it out of bounds.
    internal func _correctedTextPosition(_ position: TextPosition?) -> TextPosition? {
        guard let position = position else {
            return nil
        }
        if _isTextPositionValid(position) {
            return position
        }
        if position.offset < 0 {
            return TextPosition.position(with: 0)
        }
        if position.offset > _innerText.length {
            return TextPosition.position(with: _innerText.length)
        }
        if position.offset == 0 && position.affinity == TextAffinity.backward {
            return TextPosition.position(with: position.offset)
        }
        if position.offset == _innerText.length && position.affinity == TextAffinity.backward {
            return TextPosition.position(with: position.offset)
        }
        return position
    }
    
    /// Correct the range if it out of bounds.
    internal func _correctedTextRange(_ range: TextRange?) -> TextRange? {
        guard let range = range else {
            return nil
        }
        if _isTextRangeValid(range) {
            return range
        }
        guard let start = _correctedTextPosition(range.start) else {
            return nil
        }
        guard let end = _correctedTextPosition(range.end) else {
            return nil
        }
        return TextRange(start: start, end: end)
    }
    
    /// Convert the point from this view to text layout.
    internal func _convertPoint(toLayout point: CGPoint) -> CGPoint {
        var point = point
        let boundingSize: CGSize = _innerLayout!.textBoundingSize
        if _innerLayout?.container.isVerticalForm ?? false {
            var w = _innerLayout!.textBoundingSize.width
            if w < bounds.size.width {
                w = bounds.size.width
            }
            point.x += _innerLayout!.container.size.width - w
            if boundingSize.width < bounds.size.width {
                if textVerticalAlignment == TextVerticalAlignment.center {
                    point.x += (bounds.size.width - boundingSize.width) * 0.5
                } else if textVerticalAlignment == TextVerticalAlignment.bottom {
                    point.x += bounds.size.width - boundingSize.width
                }
            }
            return point
        } else {
            if boundingSize.height < bounds.size.height {
                if textVerticalAlignment == TextVerticalAlignment.center {
                    point.y -= (bounds.size.height - boundingSize.height) * 0.5
                } else if textVerticalAlignment == TextVerticalAlignment.bottom {
                    point.y -= bounds.size.height - boundingSize.height
                }
            }
            return point
        }
    }
    
    /// Convert the point from text layout to this view.
    internal func _convertPoint(fromLayout point: CGPoint) -> CGPoint {
        var point = point
        let boundingSize: CGSize = _innerLayout?.textBoundingSize ?? .zero
        if _innerLayout?.container.isVerticalForm ?? false {
            var w = _innerLayout!.textBoundingSize.width
            if w < bounds.size.width {
                w = bounds.size.width
            }
            point.x -= _innerLayout!.container.size.width - w
            if boundingSize.width < bounds.size.width {
                if textVerticalAlignment == TextVerticalAlignment.center {
                    point.x -= (bounds.size.width - boundingSize.width) * 0.5
                } else if textVerticalAlignment == TextVerticalAlignment.bottom {
                    point.x -= bounds.size.width - boundingSize.width
                }
            }
            return point
        } else {
            if boundingSize.height < bounds.size.height {
                if textVerticalAlignment == TextVerticalAlignment.center {
                    point.y += (bounds.size.height - boundingSize.height) * 0.5
                } else if textVerticalAlignment == TextVerticalAlignment.bottom {
                    point.y += bounds.size.height - boundingSize.height
                }
            }
            return point
        }
    }
    
    /// Convert the rect from this view to text layout.
    internal func _convertRect(toLayout rect: CGRect) -> CGRect {
        var rect = rect
        rect.origin = _convertPoint(toLayout: rect.origin)
        return rect
    }
    
    /// Convert the rect from text layout to this view.
    internal func _convertRect(fromLayout rect: CGRect) -> CGRect {
        var rect = rect
        rect.origin = _convertPoint(fromLayout: rect.origin)
        return rect
    }
    
    /// Replace the range with the text, and change the `_selectTextRange`.
    /// The caller should make sure the `range` and `text` are valid before call this method.
    internal func _getRootViewController() -> UIViewController? {
        var ctrl: UIViewController? = nil
        if ctrl == nil {
            ctrl = TextUtilities.keyWindowForScene?.rootViewController
        }
        if ctrl == nil {
            ctrl = TextUtilities.windowsForScenes.first?.rootViewController
        }
        if ctrl == nil {
            ctrl = bs_viewController
        }
        if ctrl == nil {
            return nil
        }
        
        while ctrl?.view.window == nil && ctrl?.presentedViewController != nil {
            ctrl = ctrl?.presentedViewController
        }
        if ctrl?.view.window == nil {
            return nil
        }
        return ctrl
    }
    
    // MARK: - @protocol UIScrollViewDelegate
    
    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        _effectWindow?.hide(selectionDot: _selectionView)
        _updateVisibleViewportForTiling()
        
        (_outerDelegate ?? _scrollDelegate)?.scrollViewDidScroll?(scrollView)
    }
    
    public func scrollViewDidZoom(_ scrollView: UIScrollView) {
        
        (_outerDelegate ?? _scrollDelegate)?.scrollViewDidZoom?(scrollView)
    }
    
    public func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        
        (_outerDelegate ?? _scrollDelegate)?.scrollViewWillBeginDragging?(scrollView)
    }
    
    public func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        
        (_outerDelegate ?? _scrollDelegate)?.scrollViewWillEndDragging?(scrollView, withVelocity: velocity, targetContentOffset: targetContentOffset)
    }
    
    public func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate {
            _effectWindow?.show(selectionDot: _selectionView)
        }
        
        (_outerDelegate ?? _scrollDelegate)?.scrollViewDidEndDragging?(scrollView, willDecelerate: decelerate)
    }
    
    public func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView) {
        
        (_outerDelegate ?? _scrollDelegate)?.scrollViewWillBeginDecelerating?(scrollView)
    }
    
    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        _effectWindow?.show(selectionDot: _selectionView)
        
        (_outerDelegate ?? _scrollDelegate)?.scrollViewDidEndDecelerating?(scrollView)
    }
    
    public func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        
        (_outerDelegate ?? _scrollDelegate)?.scrollViewDidEndScrollingAnimation?(scrollView)
    }
    
    public func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        
        return (_outerDelegate ?? _scrollDelegate)?.viewForZooming?(in: scrollView)
    }
    
    public func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        
        (_outerDelegate ?? _scrollDelegate)?.scrollViewWillBeginZooming?(scrollView, with: view)
    }
    
    public func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        
        (_outerDelegate ?? _scrollDelegate)?.scrollViewDidEndZooming?(scrollView, with: view, atScale: scale)
    }
    
    public func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool {
        
        return (_outerDelegate ?? _scrollDelegate)?.scrollViewShouldScrollToTop?(scrollView) ?? true
    }
    
    public func scrollViewDidScrollToTop(_ scrollView: UIScrollView) {
        
        (_outerDelegate ?? _scrollDelegate)?.scrollViewDidScrollToTop?(scrollView)
    }
    
    // MARK: - @protocol TextKeyboardObserver
    
    public func keyboardChanged(with transition: TextKeyboardTransition) {
        _keyboardChanged()
    }
    
}

@MainActor
private var kBSTextEditMenuDelegateKey: UInt8 = 0

@available(iOS 16.0, *)
@MainActor
fileprivate final class BSTextEditMenuInteractionDelegate: NSObject, @preconcurrency UIEditMenuInteractionDelegate {
    weak var textView: BSTextView?

    init(textView: BSTextView) {
        self.textView = textView
        super.init()
    }

    func editMenuInteraction(
        _ interaction: UIEditMenuInteraction,
        willDismissMenuFor configuration: UIEditMenuConfiguration,
        animator: UIEditMenuInteractionAnimating
    ) {
        textView?.state.showingMenu = false
    }
}
