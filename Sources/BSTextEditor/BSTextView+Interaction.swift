//
//  BSTextView+Interaction.swift
//  BSTextEditor
//
//  Layout scheduling, native selection display & edit menu orchestration,
//  highlight tracking, keyboardLayoutGuide avoidance, and UIScrollViewDelegate forwarding.
//

import UIKit
import BSTextCore
import BSTextRender

extension BSTextView {

    // MARK: - Layout Scheduling & Updates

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

    /// Update layout immediately using paragraph-level incremental typesetting when eligible.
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
        text.replaceCharacters(in: NSRange(location: text.length, length: 0), with: "\r")
        text._bs_removeDiscontinuousAttributes(in: NSRange(location: trailingOffset, length: 1))
        text.removeAttribute(NSAttributedString.Key(rawValue: TextAttribute.textBorderAttributeName), range: NSRange(location: trailingOffset, length: 1))
        text.removeAttribute(NSAttributedString.Key(rawValue: TextAttribute.textBackgroundBorderAttributeName), range: NSRange(location: trailingOffset, length: 1))
        if _innerText.length == 0 {
            text._bs_setAttributes(_typingAttributesHolder._bs_attributes)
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
        _containerView.frame = CGRect(origin: .zero, size: size)
        state.showingHighlight = false
        self.contentSize = size
        _updateVisibleViewportForTiling()
        _syncAttachmentProviderViews()
        _updateAccessibilityModeIfNeeded()
    }

    /// Update native selection display (iOS 17+) and fallback caret/highlight view (iOS 16 / offscreen).
    func _updateSelectionView() {
        let fallback = _interactionController.fallbackSelectionView
        fallback.frame = _containerView.frame
        fallback.caretBlinks = false
        fallback.caretVisible = false
        fallback.selectionRects = nil

        guard let layout = _innerLayout else {
            _interactionController.refreshSelectionDisplay(isFirstResponder: isFirstResponder)
            return
        }

        var allRects = [TextSelectionRect]()
        var selectedRange = _selectedTextRange
        if state.trackingTouch, let tracking = _trackingRange {
            selectedRange = tracking
        }

        if let markedRange = _markedTextRange {
            let markedRects = layout.selectionRectsWithoutStartAndEnd(for: markedRange)
            allRects.append(contentsOf: markedRects)
            if selectedRange.asRange.length > 0 {
                let endRects = layout.selectionRectsWithOnlyStartAndEnd(for: selectedRange)
                allRects.append(contentsOf: endRects)
            } else {
                let rect = layout.caretRect(for: selectedRange.end)
                fallback.caretRect = _convertRect(fromLayout: rect)
                fallback.caretVisible = true
                fallback.caretBlinks = true
            }
        } else if selectedRange.asRange.length == 0 {
            if isFirstResponder || state.trackingPreSelect {
                let rect = layout.caretRect(for: selectedRange.end)
                fallback.caretRect = _convertRect(fromLayout: rect)
                fallback.caretVisible = true
                if !state.trackingCaret && !state.trackingPreSelect {
                    fallback.caretBlinks = true
                }
            }
        } else if (isFirstResponder && !state.deleteConfirm) || (!isFirstResponder && state.selectedWithoutEdit) {
            allRects.append(contentsOf: layout.selectionRects(for: selectedRange))
        } else if (!isFirstResponder && state.trackingPreSelect) || (isFirstResponder && state.deleteConfirm) {
            allRects.append(contentsOf: layout.selectionRectsWithoutStartAndEnd(for: selectedRange))
        }

        for rect in allRects {
            rect.rect = _convertRect(fromLayout: rect.rect)
        }
        fallback.selectionRects = allRects
        _interactionController.refreshSelectionDisplay(isFirstResponder: isFirstResponder)
    }

    /// Update inner container size based on visible bounds.
    func _updateInnerContainerSize() {
        var size = _getVisibleSize()
        if _innerContainer.isVerticalForm {
            size.width = CGFloat.greatestFiniteMagnitude
        } else {
            size.height = CGFloat.greatestFiniteMagnitude
        }
        _innerContainer.size = size
    }

    /// Update placeholder before the next display commit.
    func _commitPlaceholderUpdate() {
        #if !TARGET_INTERFACE_BUILDER
        state.placeholderNeedUpdate = true
        BSDisplayCommitCoordinator.shared.schedule(id: ObjectIdentifier(_placeHolderView), host: self) { [weak self] in
            self?._updatePlaceholderIfNeeded()
        }
        #else
        _updatePlaceholder()
        #endif
    }

    @objc func _updatePlaceholderIfNeeded() {
        if state.placeholderNeedUpdate {
            state.placeholderNeedUpdate = false
            _updatePlaceholder()
        }
    }

    func _updatePlaceholder() {
        var frame = CGRect.zero
        _placeHolderView.image = nil
        _placeHolderView.frame = frame
        if (placeholderAttributedText?.length ?? 0) > 0 {
            guard let container = _innerContainer.copy() as? TextContainer else {
                return
            }
            container.size = bounds.size
            container.truncationType = .end
            container.truncationToken = nil
            guard let layout = TextLayout(container: container, text: placeholderAttributedText) else {
                return
            }
            let size = layout.textBoundingSize
            if size.width > 1 && size.height > 1 {
                let format = UIGraphicsImageRendererFormat()
                format.scale = TextUtilities.resolvedDisplayScale(for: self)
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
                    frame.origin = .zero
                }
                _placeHolderView.frame = frame
            }
        }
    }

    // MARK: - Edit Menu

    internal func _showMenu() {
        let fallback = _interactionController.fallbackSelectionView
        var rect: CGRect
        if fallback.caretVisible {
            rect = fallback.caretView.frame
        } else if let rects = fallback.selectionRects, !rects.isEmpty {
            rect = rects[0].rect
            for i in 1..<rects.count {
                rect = rect.union(rects[i].rect)
            }
            let inter = rect.intersection(bounds)
            if !inter.isNull && inter.height > 1 {
                rect = inter
            } else {
                rect.size.height = 1
                rect.origin.y = rect.minY < bounds.minY ? bounds.minY : bounds.maxY
            }
        } else {
            rect = _containerView.bounds
        }

        if !isFirstResponder && !_containerView.isFirstResponder {
            _containerView.becomeFirstResponder()
        }

        guard isFirstResponder || _containerView.isFirstResponder else { return }
        let targetRect = convert(rect.standardized, from: _containerView)
        state.showingMenu = true
        _interactionController.presentEditMenu(sourceRect: targetRect)
    }

    internal func _hideMenu() {
        if state.showingMenu {
            state.showingMenu = false
            _interactionController.dismissEditMenu()
        }
        if _containerView.isFirstResponder {
            state.ignoreFirstResponder = true
            _containerView.resignFirstResponder()
            state.ignoreFirstResponder = false
        }
    }

    // MARK: - Highlight Display

    internal func _showHighlight(animated: Bool) {
        let fadeDuration: TimeInterval = animated ? kTextViewHighlightFadeDuration : 0
        guard let highlight = _highlight else { return }
        if _highlightLayout == nil {
            let hiText = ((_delectedText ?? _innerText).mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString()
            for (key, value) in highlight.attributes {
                hiText._bs_set(attribute: key, value: value, range: _highlightRange)
            }
            _highlightLayout = TextLayout(container: _innerContainer, text: hiText)
            if _highlightLayout == nil {
                _highlight = nil
            }
        }
        if _highlightLayout != nil && !state.showingHighlight {
            state.showingHighlight = true
            _containerView.set(layout: _highlightLayout, with: fadeDuration)
        }
    }

    internal func _hideHighlight(animated: Bool) {
        let fadeDuration: TimeInterval = animated ? kTextViewHighlightFadeDuration : 0
        if state.showingHighlight {
            state.showingHighlight = false
            _containerView.set(layout: _innerLayout, with: fadeDuration)
        }
    }

    internal func _removeHighlight(animated: Bool) {
        _hideHighlight(animated: animated)
        _highlight = nil
        _highlightLayout = nil
    }

    // MARK: - Scrolling & Keyboard Layout Guide Avoidance

    @objc internal func _scrollSelectedRangeToVisible() {
        _scrollRangeToVisible(_selectedTextRange)
    }

    internal func _scrollRangeToVisible(_ range: TextRange?) {
        guard let range = range, let layout = _innerLayout else { return }
        var rect = layout.rect(for: range)
        if rect.isNull { return }
        rect = _convertRect(fromLayout: rect)
        rect = _containerView.convert(rect, to: self)
        if rect.width < 1 { rect.size.width = 1 }
        if rect.height < 1 { rect.size.height = 1 }

        let extend: CGFloat = 3
        let overlap = _interactionController.keyboardOverlapHeight(in: self)
        if keyboardAvoidanceMode == .layoutGuide && window != nil && isFirstResponder && !isVerticalForm && overlap > 1 {
            var baseInset = _insetModifiedByKeyboard ? _originalContentInset : contentInset
            var baseIndicator = _insetModifiedByKeyboard ? _originalScrollIndicatorInsets : verticalScrollIndicatorInsets
            let desiredBottom = overlap + extraAccessoryViewHeight + extend
            if baseInset.bottom < desiredBottom {
                if !_insetModifiedByKeyboard {
                    _insetModifiedByKeyboard = true
                    _originalContentInset = contentInset
                    _originalScrollIndicatorInsets = verticalScrollIndicatorInsets
                }
                baseInset.bottom = desiredBottom
                baseIndicator.bottom = desiredBottom
                super.contentInset = baseInset
                super.verticalScrollIndicatorInsets = baseIndicator
                super.horizontalScrollIndicatorInsets = baseIndicator
            }
        } else if _insetModifiedByKeyboard {
            _restoreInsets(animated: false)
        }

        scrollRectToVisible(rect.insetBy(dx: -extend, dy: -extend), animated: false)
    }

    internal func _restoreInsets(animated: Bool) {
        guard _insetModifiedByKeyboard else { return }
        _insetModifiedByKeyboard = false
        if animated {
            UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut]) {
                super.contentInset = self._originalContentInset
                super.verticalScrollIndicatorInsets = self._originalScrollIndicatorInsets
                super.horizontalScrollIndicatorInsets = self._originalScrollIndicatorInsets
            }
        } else {
            super.contentInset = _originalContentInset
            super.verticalScrollIndicatorInsets = _originalScrollIndicatorInsets
            super.horizontalScrollIndicatorInsets = _originalScrollIndicatorInsets
        }
    }

    internal func _keyboardChanged() {
        guard isFirstResponder else { return }
        let overlap = _interactionController.keyboardOverlapHeight(in: self)
        if overlap > 1 && keyboardAvoidanceMode == .layoutGuide {
            _scrollRangeToVisible(_selectedTextRange)
        } else {
            _restoreInsets(animated: true)
        }
    }

    // MARK: - Highlight Long Press Task (Timer-Free)

    internal func _startLongPressTimer() {
        _endLongPressTimer()
        let nanos = UInt64(kTextViewLongPressMinimumDuration * 1_000_000_000)
        _longPressTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: nanos)
            } catch {
                return
            }
            guard !Task.isCancelled, let self = self else { return }
            self._trackDidLongPress()
        }
    }

    internal func _endLongPressTimer() {
        _longPressTask?.cancel()
        _longPressTask = nil
    }

    internal func _trackDidLongPress() {
        _endLongPressTimer()
        guard state.showingHighlight, let highlight = _highlight, let layout = _innerLayout else {
            return
        }
        _hideMenu()

        var rect = layout.rect(for: TextRange(range: _highlightRange))
        rect = _convertRect(fromLayout: rect)
        let handledBySpec = _dispatchHighlightAction(trigger: .longPress, at: _highlightRange, rect: rect)
        if let action = highlight.longPressAction {
            action(self, _innerText, _highlightRange, rect)
            _endTouchTracking()
        } else if handledBySpec {
            _endTouchTracking()
        } else if let d = _outerDelegate {
            let shouldHighlight = d.textView?(self, shouldLongPress: highlight, in: _highlightRange) ?? true
            if shouldHighlight {
                d.textView?(self, didLongPress: highlight, in: _highlightRange, rect: rect)
                _endTouchTracking()
            }
        }
    }

    internal func _endTouchTracking() {
        _endLongPressTimer()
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
        _removeHighlight(animated: true)
        _updateSelectionView()
        panGestureRecognizer.isEnabled = isScrollEnabled
    }

    // MARK: - Token & Highlight Queries

    internal func _getClosestTokenRange(at position: TextPosition?) -> TextRange? {
        guard let position = _correctedTextPosition(position) else {
            return nil
        }
        var range = tokenizer.rangeEnclosingPosition(position, with: .word, inDirection: UITextDirection(rawValue: UITextStorageDirection.forward.rawValue)) as? TextRange
        if range?.asRange.length == 0 {
            range = tokenizer.rangeEnclosingPosition(position, with: .word, inDirection: UITextDirection(rawValue: UITextStorageDirection.backward.rawValue)) as? TextRange
        }
        if range == nil || range?.asRange.length == 0 {
            range = _correctedTextRange(_innerLayout?.textRange(byExtending: position, in: .right, offset: 1))
            if range?.asRange.length == 0 {
                range = _correctedTextRange(_innerLayout?.textRange(byExtending: position, in: .left, offset: 1))
            }
        } else if let es = _innerLayout?.textRange(byExtending: range?.start),
                  let ee = _innerLayout?.textRange(byExtending: range?.end) {
            let arr = ([es.start, es.end, ee.start, ee.end] as NSArray).sortedArray(using: #selector(es.start.compare(_:)))
            if let first = arr.first as? TextPosition, let last = arr.last as? TextPosition {
                range = TextRange(start: first, end: last)
            }
        }
        range = _correctedTextRange(range)
        if range?.asRange.length == 0 {
            range = TextRange(range: NSRange(location: 0, length: _innerText.length))
        }
        return _correctedTextRange(range)
    }

    internal func _getClosestTokenRange(at point: CGPoint) -> TextRange? {
        let layoutPoint = _convertPoint(toLayout: point)
        var touchRange = _correctedTextRange(_innerLayout?.closestTextRange(at: layoutPoint))
        if let tr = touchRange,
           let encEnd = tokenizer.rangeEnclosingPosition(tr.end, with: .word, inDirection: UITextDirection(rawValue: UITextStorageDirection.backward.rawValue)) as? TextRange,
           let encStart = tokenizer.rangeEnclosingPosition(tr.start, with: .word, inDirection: UITextDirection(rawValue: UITextStorageDirection.forward.rawValue)) as? TextRange {
            let arr = ([encStart.start, encStart.end, encEnd.start, encEnd.end] as NSArray).sortedArray(using: #selector(encStart.start.compare(_:)))
            if let first = arr.first as? TextPosition, let last = arr.last as? TextPosition {
                touchRange = TextRange(start: first, end: last)
            }
        }
        if let tr = touchRange,
           let es = _innerLayout?.textRange(byExtending: tr.start),
           let ee = _innerLayout?.textRange(byExtending: tr.end) {
            let arr = ([es.start, es.end, ee.start, ee.end] as NSArray).sortedArray(using: #selector(es.start.compare(_:)))
            if let first = arr.first as? TextPosition, let last = arr.last as? TextPosition {
                touchRange = TextRange(start: first, end: last)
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

    internal func _getHighlight(at point: CGPoint, range: NSRangePointer?) -> TextHighlight? {
        guard isHighlightable, _innerLayout?.containsHighlight == true else {
            return nil
        }
        let layoutPoint = _convertPoint(toLayout: point)
        guard let textRange = _correctedTextRange(_innerLayout?.textRange(at: layoutPoint)) else {
            return nil
        }
        var startIndex = textRange.start.offset
        if startIndex >= _innerText.length {
            if _innerText.length == 0 {
                return nil
            }
            startIndex = _innerText.length - 1
        }
        var highlightRange = NSRange(location: 0, length: 0)
        let text = _delectedText ?? _innerText
        guard let highlight = text.attribute(
            NSAttributedString.Key(rawValue: TextAttribute.textHighlightAttributeName),
            at: startIndex,
            longestEffectiveRange: &highlightRange,
            in: NSRange(location: 0, length: _innerText.length)
        ) as? TextHighlight else {
            return nil
        }

        var shouldTap = true
        var shouldLongPress = true
        if highlight.tapAction == nil && highlight.longPressAction == nil && onAction == nil {
            if let d = _outerDelegate {
                shouldTap = d.textView?(self, shouldTap: highlight, in: highlightRange) ?? true
                shouldLongPress = d.textView?(self, shouldLongPress: highlight, in: highlightRange) ?? true
            }
        }
        if !shouldTap && !shouldLongPress {
            return nil
        }
        range?.pointee = highlightRange
        return highlight
    }

    internal func _getMoveDirection() -> TextMoveDirection {
        let moveH = _trackingPoint.x - _touchBeganPoint.x
        let moveV = _trackingPoint.y - _touchBeganPoint.y
        if abs(Float(moveH)) > abs(Float(moveV)) {
            if abs(Float(moveH)) > kTextViewLongPressAllowableMovement {
                return moveH > 0 ? .right : .left
            }
        } else if abs(Float(moveV)) > kTextViewLongPressAllowableMovement {
            return moveV > 0 ? .bottom : .top
        }
        return .none
    }

    internal func _getVisibleSize() -> CGSize {
        var visibleSize = bounds.size
        visibleSize.width -= contentInset.left + contentInset.right
        visibleSize.height -= contentInset.top + contentInset.bottom
        if visibleSize.width < 0 { visibleSize.width = 0 }
        if visibleSize.height < 0 { visibleSize.height = 0 }
        return visibleSize
    }

    // MARK: - Position / Range Validation & Coordinate Conversion

    internal func _isTextPositionValid(_ position: TextPosition?) -> Bool {
        guard let position = position else { return false }
        if position.offset < 0 || position.offset > _innerText.length { return false }
        if position.offset == 0 && position.affinity == .backward { return false }
        if position.offset == _innerText.length && position.affinity == .backward { return false }
        return true
    }

    internal func _isTextRangeValid(_ range: TextRange?) -> Bool {
        return _isTextPositionValid(range?.start) && _isTextPositionValid(range?.end)
    }

    internal func _correctedTextPosition(_ position: TextPosition?) -> TextPosition? {
        guard let position = position else { return nil }
        if _isTextPositionValid(position) { return position }
        if position.offset < 0 { return TextPosition.position(with: 0) }
        if position.offset > _innerText.length { return TextPosition.position(with: _innerText.length) }
        if (position.offset == 0 || position.offset == _innerText.length) && position.affinity == .backward {
            return TextPosition.position(with: position.offset)
        }
        return position
    }

    internal func _correctedTextRange(_ range: TextRange?) -> TextRange? {
        guard let range = range else { return nil }
        if _isTextRangeValid(range) { return range }
        guard let start = _correctedTextPosition(range.start),
              let end = _correctedTextPosition(range.end) else {
            return nil
        }
        return TextRange(start: start, end: end)
    }

    internal func _convertPoint(toLayout point: CGPoint) -> CGPoint {
        guard let layout = _innerLayout else { return point }
        var point = point
        let boundingSize = layout.textBoundingSize
        if layout.container.isVerticalForm {
            let w = max(boundingSize.width, bounds.size.width)
            point.x += layout.container.size.width - w
            if boundingSize.width < bounds.size.width {
                if textVerticalAlignment == .center {
                    point.x += (bounds.size.width - boundingSize.width) * 0.5
                } else if textVerticalAlignment == .bottom {
                    point.x += bounds.size.width - boundingSize.width
                }
            }
            return point
        }
        if boundingSize.height < bounds.size.height {
            if textVerticalAlignment == .center {
                point.y -= (bounds.size.height - boundingSize.height) * 0.5
            } else if textVerticalAlignment == .bottom {
                point.y -= bounds.size.height - boundingSize.height
            }
        }
        return point
    }

    internal func _convertPoint(fromLayout point: CGPoint) -> CGPoint {
        guard let layout = _innerLayout else { return point }
        var point = point
        let boundingSize = layout.textBoundingSize
        if layout.container.isVerticalForm {
            let w = max(boundingSize.width, bounds.size.width)
            point.x -= layout.container.size.width - w
            if boundingSize.width < bounds.size.width {
                if textVerticalAlignment == .center {
                    point.x -= (bounds.size.width - boundingSize.width) * 0.5
                } else if textVerticalAlignment == .bottom {
                    point.x -= bounds.size.width - boundingSize.width
                }
            }
            return point
        }
        if boundingSize.height < bounds.size.height {
            if textVerticalAlignment == .center {
                point.y += (bounds.size.height - boundingSize.height) * 0.5
            } else if textVerticalAlignment == .bottom {
                point.y += bounds.size.height - boundingSize.height
            }
        }
        return point
    }

    internal func _convertRect(toLayout rect: CGRect) -> CGRect {
        var r = rect
        r.origin = _convertPoint(toLayout: r.origin)
        return r
    }

    internal func _convertRect(fromLayout rect: CGRect) -> CGRect {
        var r = rect
        r.origin = _convertPoint(fromLayout: r.origin)
        return r
    }

    internal func _getRootViewController() -> UIViewController? {
        var ctrl: UIViewController? = window?.rootViewController
        if ctrl == nil {
            ctrl = TextUtilities.keyWindowForScene?.rootViewController
        }
        if ctrl == nil {
            ctrl = TextUtilities.windowsForScenes.first?.rootViewController
        }
        if ctrl == nil {
            ctrl = bs_viewController
        }
        while ctrl?.view.window == nil && ctrl?.presentedViewController != nil {
            ctrl = ctrl?.presentedViewController
        }
        return ctrl?.view.window != nil ? ctrl : nil
    }

    // MARK: - UIScrollViewDelegate

    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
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
        (_outerDelegate ?? _scrollDelegate)?.scrollViewDidEndDragging?(scrollView, willDecelerate: decelerate)
    }

    public func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView) {
        (_outerDelegate ?? _scrollDelegate)?.scrollViewWillBeginDecelerating?(scrollView)
    }

    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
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
}
