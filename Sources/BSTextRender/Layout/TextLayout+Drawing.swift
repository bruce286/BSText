//
//  TextLayout+Drawing.swift
//  BSText
//
//  CoreGraphics rendering pipeline for `TextLayout`.
//

import BSTextCore
import UIKit

extension TextLayout {

    // MARK: - Draw text layout
    ///=============================================================================
    /// @name Draw text layout
    ///=============================================================================
    
    /**
     Draw the layout and show the attachments.
     
     @discussion If the `view` parameter is not nil, then the attachment views will
     add to this `view`, and if the `layer` parameter is not nil, then the attachment
     layers will add to this `layer`.
     
     @warning This method should be called on main thread if `view` or `layer` parameter
     is not nil and there's UIView or CALayer attachments in layout.
     Otherwise, it can be called on any thread.
     
     @param context The draw context. Pass nil to avoid text and image drawing.
     @param size    The context size.
     @param point   The point at which to draw the layout.
     @param view    The attachment views will add to this view.
     @param layer   The attachment layers will add to this layer.
     @param debug   The debug option. Pass nil to avoid debug drawing.
     @param cancel  The cancel checker block. It will be called in drawing progress.
     If it returns YES, the further draw progress will be canceled.
     Pass nil to ignore this feature.
     */
    @objc(drawInContext:size:point:view:layer:debug:cancel:)
    public func draw(in context: CGContext?, size: CGSize, point: CGPoint, view: UIView?, layer: CALayer?, debug: TextDebugOption?, cancel: (() -> Bool)? = nil) {
        
        if needDrawBlockBorder, let c = context {
            if let _cancel = cancel, _cancel() { return }
            TextDrawBlockBorder(self, context: c, size: size, point: point, cancel: cancel)
        }
        
        if needDrawBackgroundBorder, let c = context {
            if let _cancel = cancel, _cancel() { return }
            TextDrawBorder(self, context: c, size: size, point: point, type: TextBorderType.backgound, cancel: cancel)
        }
        
        if needDrawShadow, let c = context {
            if let _cancel = cancel, _cancel() { return }
            TextDrawShadow(self, context: c, size: size, point: point, cancel: cancel)
        }
        
        if needDrawUnderline, let c = context {
            if let _cancel = cancel, _cancel() { return }
            TextDrawDecoration(self, context: c, size: size, point: point, type: TextDecorationType.underline, cancel: cancel)
        }
        
        if needDrawText, let c = context {
            if let _cancel = cancel, _cancel() { return }
            TextDrawText(self, context: c, size: size, point: point, cancel: cancel)
        }
        
        if needDrawAttachment && (context != nil || view != nil || layer != nil) {
            if let _cancel = cancel, _cancel() { return }
            TextDrawAttachment(self, context: context, size: size, point: point, targetView: view, targetLayer: layer, cancel: cancel)
        }
        
        if needDrawInnerShadow, let c = context {
            if let _cancel = cancel, _cancel() { return }
            TextDrawInnerShadow(self, context: c, size: size, point: point, cancel: cancel)
        }
        
        if needDrawStrikethrough, let c = context {
            if let _cancel = cancel, _cancel() { return }
            TextDrawDecoration(self, context: c, size: size, point: point, type: TextDecorationType.strikethrough, cancel: cancel)
        }
        
        if needDrawBorder, let c = context {
            if let _cancel = cancel, _cancel() { return }
            TextDrawBorder(self, context: c, size: size, point: point, type: TextBorderType.normal, cancel: cancel)
        }
        
        if let d = debug?.needDrawDebug, d, let c = context {
            if let _cancel = cancel, _cancel() { return }
            TextDrawDebug(self, context: c, size: size, point: point, op: debug)
        }
    }

    /// Renders only lines and attachments intersecting `clipRect` using an explicit `UITraitCollection`.
    public func drawClipped(
        in context: CGContext?,
        size: CGSize,
        point: CGPoint,
        clipRect: CGRect,
        resolvedTraitCollection: UITraitCollection,
        debug: TextDebugOption? = nil,
        cancel: (() -> Bool)? = nil
    ) {
        resolvedTraitCollection.performAsCurrent {
            if needDrawBlockBorder, let c = context {
                if let _cancel = cancel, _cancel() { return }
                TextDrawBlockBorder(self, context: c, size: size, point: point, clipRect: clipRect, cancel: cancel)
            }

            if needDrawBackgroundBorder, let c = context {
                if let _cancel = cancel, _cancel() { return }
                TextDrawBorder(self, context: c, size: size, point: point, type: .backgound, clipRect: clipRect, cancel: cancel)
            }

            if needDrawShadow, let c = context {
                if let _cancel = cancel, _cancel() { return }
                TextDrawShadow(self, context: c, size: size, point: point, clipRect: clipRect, cancel: cancel)
            }

            if needDrawUnderline, let c = context {
                if let _cancel = cancel, _cancel() { return }
                TextDrawDecoration(self, context: c, size: size, point: point, type: .underline, clipRect: clipRect, cancel: cancel)
            }

            if needDrawText, let c = context {
                if let _cancel = cancel, _cancel() { return }
                TextDrawText(self, context: c, size: size, point: point, clipRect: clipRect, cancel: cancel)
            }

            if needDrawAttachment && context != nil {
                if let _cancel = cancel, _cancel() { return }
                TextDrawAttachment(self, context: context, size: size, point: point, targetView: nil, targetLayer: nil, clipRect: clipRect, cancel: cancel)
            }

            if needDrawInnerShadow, let c = context {
                if let _cancel = cancel, _cancel() { return }
                TextDrawInnerShadow(self, context: c, size: size, point: point, clipRect: clipRect, cancel: cancel)
            }

            if needDrawStrikethrough, let c = context {
                if let _cancel = cancel, _cancel() { return }
                TextDrawDecoration(self, context: c, size: size, point: point, type: .strikethrough, clipRect: clipRect, cancel: cancel)
            }

            if needDrawBorder, let c = context {
                if let _cancel = cancel, _cancel() { return }
                TextDrawBorder(self, context: c, size: size, point: point, type: .normal, clipRect: clipRect, cancel: cancel)
            }

            if let d = debug?.needDrawDebug, d, let c = context {
                if let _cancel = cancel, _cancel() { return }
                TextDrawDebug(self, context: c, size: size, point: point, op: debug, clipRect: clipRect)
            }
        }
    }
    
    /**
     Draw the layout text and image (without view or layer attachments).
     
     @discussion This method is thread safe and can be called on any thread.
     
     @param context The draw context. Pass nil to avoid text and image drawing.
     @param size    The context size.
     @param debug   The debug option. Pass nil to avoid debug drawing.
     */
    @objc(drawInContext:size:debug:)
    public func draw(in context: CGContext?, size: CGSize, debug: TextDebugOption?) {
        self.draw(in: context, size: size, point: CGPoint.zero, view: nil, layer: nil, debug: debug, cancel: nil)
    }
    
    /**
     Show view and layer attachments.
     
     @warning This method must be called on main thread.
     
     @param view  The attachment views will add to this view.
     @param layer The attachment layers will add to this layer.
     */
    @objc(addAttachmentToView:layer:)
    public func addAttachment(to view: UIView?, layer: CALayer?) {
        assert(Thread.isMainThread, "This method must be called on the main thread")
        self.draw(in: nil, size: CGSize.zero, point: CGPoint.zero, view: view, layer: layer, debug: nil, cancel: nil)
    }
    
    /**
     Remove attachment views and layers from their super container.
     
     @warning This method must be called on main thread.
     */
    @objc(removeAttachmentFromViewAndLayer)
    public func removeAttachmentFromViewAndLayer() {
        assert(Thread.isMainThread, "This method must be called on the main thread")
        guard let att = attachments else {
            return
        }
        for a in att {
            if (a.content is UIView) {
                let v = a.content! as! UIView
                MainActor.assumeIsolated {
                    v.removeFromSuperview()
                }
            } else if (a.content is CALayer) {
                let l = a.content! as! CALayer
                l.removeFromSuperlayer()
            }
        }
    }
}


fileprivate struct TextDecorationType : OptionSet {
    let rawValue: Int
    static let underline = TextDecorationType(rawValue: 1 << 0)
    static let strikethrough = TextDecorationType(rawValue: 1 << 1)
}

fileprivate struct TextBorderType : OptionSet {
    let rawValue: Int
    static let backgound = TextBorderType(rawValue: 1 << 0)
    static let normal = TextBorderType(rawValue: 1 << 1)
}

private func TextMergeRectInSameLine(rect1: CGRect, rect2: CGRect, isVertical: Bool) -> CGRect {
    if isVertical {
        let top = min(rect1.origin.y, rect2.origin.y)
        let bottom = max(rect1.origin.y + rect1.size.height, rect2.origin.y + rect2.size.height)
        let width = max(rect1.size.width, rect2.size.width)
        return CGRect(x: rect1.origin.x, y: top, width: width, height: bottom - top)
    } else {
        let `left` = min(rect1.origin.x, rect2.origin.x)
        let `right` = max(rect1.origin.x + rect1.size.width, rect2.origin.x + rect2.size.width)
        let height = max(rect1.size.height, rect2.size.height)
        return CGRect(x: `left`, y: rect1.origin.y, width: `right` - `left`, height: height)
    }
}

private func TextGetRunsMaxMetric(runs: CFArray, xHeight: UnsafeMutablePointer<CGFloat>, underlinePosition: UnsafeMutablePointer<CGFloat>?, lineThickness: UnsafeMutablePointer<CGFloat>) {
    let xHeight = xHeight
    let underlinePosition = underlinePosition
    let lineThickness = lineThickness
    var maxXHeight: CGFloat = 0
    var maxUnderlinePos: CGFloat = 0
    var maxLineThickness: CGFloat = 0
    let max = CFArrayGetCount(runs)
    for i in 0..<max {
        let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, i), to: CTRun.self)
        
        if let attrs = CTRunGetAttributes(run) as? [String: AnyObject] {
            if let font = attrs[kCTFontAttributeName as String] as! CTFont? {
                
                let xHeight = CTFontGetXHeight(font)
                if xHeight > maxXHeight {
                    maxXHeight = xHeight
                }
                let underlinePos = CTFontGetUnderlinePosition(font)
                if underlinePos < maxUnderlinePos {
                    maxUnderlinePos = underlinePos
                }
                let lineThickness = CTFontGetUnderlineThickness(font)
                if lineThickness > maxLineThickness {
                    maxLineThickness = lineThickness
                }
            }
        }
    }
    xHeight.pointee = maxXHeight
    if underlinePosition != nil {
        underlinePosition!.pointee = maxUnderlinePos
    }
    lineThickness.pointee = maxLineThickness
}

private func TextDrawRun(line: TextLine, run: CTRun, context: CGContext, size: CGSize, isVertical: Bool, runRanges: [TextRunGlyphRange]?, verticalOffset: CGFloat) {
    
    let runTextMatrix: CGAffineTransform = CTRunGetTextMatrix(run)
    let runTextMatrixIsID = runTextMatrix.isIdentity
    let runAttrs = CTRunGetAttributes(run) as! [String: AnyObject]
    
    let glyphTransformValue = runAttrs[TextAttribute.textGlyphTransformAttributeName] as? NSValue
    let resolvedTraits = UITraitCollection.current
    let dynamicFill = (runAttrs[NSAttributedString.Key.foregroundColor.rawValue] as? UIColor)?.resolvedColor(with: resolvedTraits).cgColor
    let staticFill = runAttrs[kCTForegroundColorAttributeName as String] as! CGColor?
    let dynamicStroke = (runAttrs[NSAttributedString.Key.strokeColor.rawValue] as? UIColor)?.resolvedColor(with: resolvedTraits).cgColor
    let staticStroke = runAttrs[kCTStrokeColorAttributeName as String] as! CGColor?
    let needsDynamicColorOverride = (dynamicFill != nil && dynamicFill != staticFill) || (dynamicStroke != nil && dynamicStroke != staticStroke)
    
    if !isVertical && glyphTransformValue == nil && !needsDynamicColorOverride {
        // draw run
        if !runTextMatrixIsID {
            context.saveGState()
            let trans: CGAffineTransform = context.textMatrix
            context.textMatrix = trans.concatenating(runTextMatrix)
        }
        CTRunDraw(run, context, CFRangeMake(0, 0))
        if !runTextMatrixIsID {
            context.restoreGState()
        }
    } else {
        
        guard let runFont = runAttrs[kCTFontAttributeName as String] as! CTFont? else {
            return
        }
        
        let glyphCount: Int = CTRunGetGlyphCount(run)
        if glyphCount <= 0 {
            return
        }
        let glyphs = UnsafeMutablePointer<CGGlyph>.allocate(capacity: glyphCount)
        let glyphPositions = UnsafeMutablePointer<CGPoint>.allocate(capacity: glyphCount)
        CTRunGetGlyphs(run, CFRangeMake(0, 0), glyphs)
        CTRunGetPositions(run, CFRangeMake(0, 0), glyphPositions)
        
        let fillColor = dynamicFill ?? staticFill ?? UIColor.label.resolvedColor(with: resolvedTraits).cgColor
        let strokeWidth = CGFloat((runAttrs[kCTStrokeWidthAttributeName as String] as? NSNumber)?.doubleValue ?? 0)
        
        context.saveGState()
        do {
            context.setFillColor(fillColor)
            if strokeWidth == 0 {
                context.setTextDrawingMode(.fill)
            } else {
                
                let strokeColor = dynamicStroke ?? staticStroke ?? fillColor
                context.setStrokeColor(strokeColor)
                context.setLineWidth(CTFontGetSize(runFont) * abs(strokeWidth * 0.01))
                if strokeWidth > 0 {
                    context.setTextDrawingMode(.stroke)
                } else {
                    context.setTextDrawingMode(.fillStroke)
                }
            }
            
            if isVertical {
                let runStrIdx = UnsafeMutablePointer<CFIndex>.allocate(capacity: glyphCount + 1)
                CTRunGetStringIndices(run, CFRangeMake(0, 0), runStrIdx)
                let localRunStrRange: CFRange = CTRunGetStringRange(run)
                let runStrRange = CFRange(location: localRunStrRange.location + line.ctStringOffset, length: localRunStrRange.length)
                runStrIdx[glyphCount] = runStrRange.location + runStrRange.length
                let glyphAdvances = UnsafeMutablePointer<CGSize>.allocate(capacity: glyphCount)
                CTRunGetAdvances(run, CFRangeMake(0, 0), glyphAdvances)
                let ascent: CGFloat = CTFontGetAscent(runFont)
                let descent: CGFloat = CTFontGetDescent(runFont)
                let glyphTransform = glyphTransformValue?.cgAffineTransformValue
                let isColorBitmap = TextUtilities.textCTFontContainsColorBitmapGlyphs(runFont)
                let cgFont = isColorBitmap ? nil : CTFontCopyGraphicsFont(runFont, nil)
                let fontSize = CTFontGetSize(runFont)
                var zeroPoint = CGPoint.zero
                
                for oneRange in runRanges ?? [] {
                    let range = oneRange.glyphRangeInRun
                    let rangeMax = range.location + range.length
                    let mode: TextRunGlyphDrawMode = oneRange.drawMode
                    
                    for g in range.location..<rangeMax {
                    
                        context.saveGState()
                        do {
                            context.textMatrix = .identity
                            if glyphTransformValue != nil {
                                context.textMatrix = glyphTransform!
                            }
                            if mode != .horizontal {
                                // CJK glyph, need rotated
                                let ofs = (ascent - descent) * 0.5
                                let w = glyphAdvances[g].width * 0.5
                                var x = line.position.x + verticalOffset + (glyphPositions + g).pointee.y + (ofs - w)
                                var y = -line.position.y + size.height - glyphPositions[g].x - (ofs + w)
                                if mode == TextRunGlyphDrawMode.verticalRotateMove {
                                    x += w
                                    y += w
                                }
                                context.textPosition = CGPoint(x: x, y: y)
                            } else {
                                context.rotate(by: TextUtilities.textRadians(from: (-90)))
                                context.textPosition = CGPoint(x: line.position.y - size.height + glyphPositions[g].x, y: line.position.x + verticalOffset + glyphPositions[g].y)
                            }
                            if isColorBitmap {
                                CTFontDrawGlyphs(runFont, glyphs + g, &zeroPoint, 1, context)
                            } else if let cgFont = cgFont {
                                context.setFont(cgFont)
                                context.setFontSize(fontSize)
                                CTFontDrawGlyphs(runFont, glyphs + g, &zeroPoint, 1, context)
                            }
                        }
                        context.restoreGState()
                    }
                }
                
                runStrIdx.deallocate()
                glyphAdvances.deallocate()
                
            } else {
                if glyphTransformValue != nil {
                    let glyphTransform: CGAffineTransform = glyphTransformValue!.cgAffineTransformValue
                    var zeroPoint = CGPoint.zero
                
                    for g in 0..<glyphCount {
                        context.saveGState()
                        do {
                            context.textMatrix = glyphTransform
                            context.textPosition = CGPoint(x: line.position.x + glyphPositions[g].x, y: size.height - (line.position.y + glyphPositions[g].y))
                            CTFontDrawGlyphs(runFont, glyphs + g, &zeroPoint, 1, context)
                        }
                        context.restoreGState()
                    }
                    
                } else {
                    if !runTextMatrixIsID {
                        context.textMatrix = context.textMatrix.concatenating(runTextMatrix)
                    }
                    CTFontDrawGlyphs(runFont, glyphs, glyphPositions, glyphCount, context)
                }
            }
        }
        context.restoreGState()
        
        glyphs.deallocate()
        glyphPositions.deallocate()
    }
}

private func TextSetLinePatternInContext(styleRawValue: Int, width: CGFloat, phase: CGFloat, context: CGContext) {
    
    context.setLineWidth(width)
    context.setLineCap(CGLineCap.butt)
    context.setLineJoin(CGLineJoin.miter)
    let dash: CGFloat = 12
    let dot: CGFloat = 5
    let space: CGFloat = 3
    let pattern = styleRawValue & 0xf00
    if pattern == TextLineStyle.none.rawValue {
        // TextLineStylePatternSolid
        context.setLineDash(phase: phase, lengths: [])
    } else if pattern == TextLineStyle.patternDot.rawValue {
        let lengths = [width * dot, width * space]
        context.setLineDash(phase: phase, lengths: lengths)
    } else if pattern == TextLineStyle.patternDash.rawValue {
        let lengths = [width * dash, width * space]
        context.setLineDash(phase: phase, lengths: lengths)
    } else if pattern == TextLineStyle.patternDashDot.rawValue {
        let lengths = [width * dash, width * space, width * dot, width * space]
        context.setLineDash(phase: phase, lengths: lengths)
    } else if pattern == TextLineStyle.patternDashDotDot.rawValue {
        let lengths = [width * dash, width * space, width * dot, width * space, width * dot, width * space]
        context.setLineDash(phase: phase, lengths: lengths)
    } else if pattern == TextLineStyle.patternCircleDot.rawValue {
        let lengths = [width * 0, width * 3]
        context.setLineDash(phase: phase, lengths: lengths)
        context.setLineCap(CGLineCap.round)
        context.setLineJoin(CGLineJoin.round)
    }
}

private func TextDrawBorderRects(context: CGContext, size: CGSize, border: TextBorder, rects: [NSValue], isVertical: Bool) {
    
    if rects.count == 0 {
        return
    }
    
    let resolvedTraits = UITraitCollection.current
    if let shadow = border.shadow, let color = shadow.color {
        context.saveGState()
        context.setShadow(offset: shadow.offset, blur: shadow.radius, color: color.resolvedColor(with: resolvedTraits).cgColor)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
    }
    var paths = [UIBezierPath]()
    for value in rects {
        var rect = value.cgRectValue
        if isVertical {
            rect = rect.inset(by: UIEdgeInsetRotateVertical(insets: border.insets))
        } else {
            rect = rect.inset(by: border.insets)
        }
        rect = TextUtilities.textCGRect(pixelRound: rect)
        let path = UIBezierPath(roundedRect: rect, cornerRadius: border.cornerRadius)
        path.close()
        paths.append(path)
    }
    if let color = border.fillColor {
        context.saveGState()
        context.setFillColor(color.resolvedColor(with: resolvedTraits).cgColor)
        for path in paths {
            context.addPath(path.cgPath)
        }
        context.fillPath()
        context.restoreGState()
    }
    if let strokeColor = border.strokeColor, border.lineStyleRawValue > 0, border.strokeWidth > 0 {
        let resolvedStrokeColor = strokeColor.resolvedColor(with: resolvedTraits).cgColor
        //-------------------------- single line ------------------------------//
        context.saveGState()
        for path in paths {
            
            var bounds: CGRect = path.bounds.union(CGRect(origin: CGPoint.zero, size: size))
            bounds = bounds.insetBy(dx: -2 * border.strokeWidth, dy: -2 * border.strokeWidth)
            context.addRect(bounds)
            context.addPath(path.cgPath)
            context.clip(using: .evenOdd)
        }
        context.setStrokeColor(resolvedStrokeColor)
        TextSetLinePatternInContext(styleRawValue: border.lineStyleRawValue, width: border.strokeWidth, phase: 0, context: context)
        var inset: CGFloat = -border.strokeWidth * 0.5
        if (border.lineStyleRawValue & 0xff) == TextLineStyle.thick.rawValue {
            inset *= 2
            context.setLineWidth(border.strokeWidth * 2)
        }
        var radiusDelta: CGFloat = -inset
        if border.cornerRadius <= 0 {
            radiusDelta = 0
        }
        context.setLineJoin(border.lineJoin)
        for value in rects {
            var rect = value.cgRectValue
            if isVertical {
                rect = rect.inset(by: UIEdgeInsetRotateVertical(insets: border.insets))
            } else {
                rect = rect.inset(by: border.insets)
            }
            rect = rect.insetBy(dx: inset, dy: inset)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: border.cornerRadius + radiusDelta)
            path.close()
            context.addPath(path.cgPath)
        }
        context.strokePath()
        context.restoreGState()
        
        //------------------------- second line ------------------------------//
        if (border.lineStyleRawValue & 0xff) == TextLineStyle.double.rawValue {
            
            context.saveGState()
            var inset: CGFloat = -border.strokeWidth * 2
            for value in rects {
                var rect = value.cgRectValue
                rect = rect.inset(by: border.insets)
                rect = rect.insetBy(dx: inset, dy: inset)
                let path = UIBezierPath(roundedRect: rect, cornerRadius: border.cornerRadius + 2 * border.strokeWidth)
                path.close()
                
                var bounds: CGRect = path.bounds.union(CGRect(origin: CGPoint.zero, size: size))
                bounds = bounds.insetBy(dx: -2 * border.strokeWidth, dy: -2 * border.strokeWidth)
                context.addRect(bounds)
                context.addPath(path.cgPath)
                context.clip(using: .evenOdd)
            }
            context.setStrokeColor(resolvedStrokeColor)
            TextSetLinePatternInContext(styleRawValue: border.lineStyleRawValue, width: border.strokeWidth, phase: 0, context: context)
            context.setLineJoin(border.lineJoin)
            inset = -border.strokeWidth * 2.5
            radiusDelta = border.strokeWidth * 2
            if border.cornerRadius <= 0 {
                radiusDelta = 0
            }
            for value in rects {
                var rect = value.cgRectValue
                rect = rect.inset(by: border.insets)
                rect = rect.insetBy(dx: inset, dy: inset)
                let path = UIBezierPath(roundedRect: rect, cornerRadius: border.cornerRadius + radiusDelta)
                path.close()
                context.addPath(path.cgPath)
            }
            context.strokePath()
            context.restoreGState()
        }
    }
    
    if let _ = border.shadow?.color {
        context.endTransparencyLayer()
        context.restoreGState()
    }
}

private func TextDrawLineStyle(context: CGContext, length: CGFloat, lineWidth: CGFloat, styleRawValue: Int, position: CGPoint, color: CGColor, isVertical: Bool) {
    
    let styleBase = styleRawValue & 0xff
    if styleBase == 0 {
        return
    }
    context.saveGState()
    do {
        if isVertical {
            var x: CGFloat
            var y1: CGFloat
            var y2: CGFloat
            var w: CGFloat
            y1 = TextUtilities.textCGFloat(pixelRound: position.y)
            y2 = TextUtilities.textCGFloat(pixelRound: (position.y + length))
            w = styleBase == TextLineStyle.thick.rawValue ? lineWidth * 2 : lineWidth
            let linePixel = TextUtilities.textCGFloat(toPixel: w)
            if abs(Float(linePixel - floor(linePixel))) < 0.1 {
                let iPixel = Int(linePixel)
                if iPixel == 0 || (iPixel % 2) != 0 {
                    // odd line pixel
                    x = TextUtilities.textCGFloat(pixelHalf: position.x)
                } else {
                    x = TextUtilities.textCGFloat(pixelFloor: position.x)
                }
            } else {
                x = position.x
            }
            
            context.setStrokeColor(color)
            
            TextSetLinePatternInContext(styleRawValue: styleRawValue, width: lineWidth, phase: position.y, context: context)
            context.setLineWidth(w)
            if styleBase == TextLineStyle.single.rawValue {
                context.move(to: CGPoint(x: x, y: y1))
                context.addLine(to: CGPoint(x: x, y: y2))
                context.strokePath()
            } else if styleBase == TextLineStyle.thick.rawValue {
                context.move(to: CGPoint(x: x, y: y1))
                context.addLine(to: CGPoint(x: x, y: y2))
                context.strokePath()
            } else if styleBase == TextLineStyle.double.rawValue {
                context.move(to: CGPoint(x: x - w, y: y1))
                context.addLine(to: CGPoint(x: x - w, y: y2))
                context.strokePath()
                context.move(to: CGPoint(x: x + w, y: y1))
                context.addLine(to: CGPoint(x: x + w, y: y2))
                context.strokePath()
            }
        } else {
            var x1: CGFloat = 0
            var x2: CGFloat = 0
            var y: CGFloat = 0
            var w: CGFloat = 0
            x1 = TextUtilities.textCGFloat(pixelRound: position.x)
            x2 = TextUtilities.textCGFloat(pixelRound: position.x + length)
            w = styleBase == TextLineStyle.thick.rawValue ? lineWidth * 2 : lineWidth
            let linePixel = TextUtilities.textCGFloat(toPixel: w)
            if abs(Float(linePixel - floor(linePixel))) < 0.1 {
                let iPixel = Int(linePixel)
                if iPixel == 0 || (iPixel % 2) != 0 {
                    // odd line pixel
                    y = TextUtilities.textCGFloat(pixelHalf: position.y)
                } else {
                    y = TextUtilities.textCGFloat(pixelFloor: position.y)
                }
            } else {
                y = position.y
            }
            context.setStrokeColor(color)
            TextSetLinePatternInContext(styleRawValue: styleRawValue, width: lineWidth, phase: position.x, context: context)
            context.setLineWidth(w)
            if styleBase == TextLineStyle.single.rawValue {
                context.move(to: CGPoint(x: x1, y: y))
                context.addLine(to: CGPoint(x: x2, y: y))
                context.strokePath()
            } else if styleBase == TextLineStyle.thick.rawValue {
                context.move(to: CGPoint(x: x1, y: y))
                context.addLine(to: CGPoint(x: x2, y: y))
                context.strokePath()
            } else if styleBase == TextLineStyle.double.rawValue {
                context.move(to: CGPoint(x: x1, y: y - w))
                context.addLine(to: CGPoint(x: x2, y: y - w))
                context.strokePath()
                context.move(to: CGPoint(x: x1, y: y + w))
                context.addLine(to: CGPoint(x: x2, y: y + w))
                context.strokePath()
            }
        }
    }
    
    context.restoreGState()
}

@inline(__always)
private func TextLineIntersectsClip(_ line: TextLine, point: CGPoint, clipRect: CGRect?) -> Bool {
    guard let clipRect = clipRect else { return true }
    return line.bounds.offsetBy(dx: point.x, dy: point.y).intersects(clipRect)
}

private func TextDrawText(_ layout: TextLayout, context: CGContext, size: CGSize, point: CGPoint, clipRect: CGRect? = nil, cancel: (() -> Bool)? = nil) {
    context.saveGState()
    do {
        context.translateBy(x: point.x, y: point.y)
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        let isVertical = layout.container.isVerticalForm
        let verticalOffset = isVertical ? (size.width - layout.container.size.width) : 0
        let lines = layout.lines
        
        for l in lines {
            if let _cancel = cancel, _cancel() {
                break
            }
            var line = l
            if let tmpL = layout.truncatedLine, tmpL.index == line.index {
                line = tmpL
            }
            if !TextLineIntersectsClip(line, point: point, clipRect: clipRect) {
                continue
            }
            let lineRunRanges = line.verticalRotateRange
            let posX: CGFloat = line.position.x
            let posY: CGFloat = size.height - line.position.y
            let runs = CTLineGetGlyphRuns(line.ctLine!)
            let rMax = CFArrayGetCount(runs)
            for r in 0..<rMax {
                let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, r), to: CTRun.self)
                context.textMatrix = .identity
                context.textPosition = CGPoint(x: posX, y: posY)
                TextDrawRun(line: line, run: run, context: context, size: size, isVertical: isVertical, runRanges: lineRunRanges?[r], verticalOffset: verticalOffset)
            }
        }
        // Use this to draw frame for test/debug.
        // CGContextTranslateCTM(context, verticalOffset, size.height);
        // CTFrameDraw(layout.frame, context);
    }
    context.restoreGState()
}

private func TextDrawBlockBorder(_ layout: TextLayout, context: CGContext, size: CGSize, point: CGPoint, clipRect: CGRect? = nil, cancel: (() -> Bool)? = nil) {
    
    context.saveGState()
    context.translateBy(x: point.x, y: point.y)
    let isVertical = layout.container.isVerticalForm
    let verticalOffset: CGFloat = isVertical ? (size.width - layout.container.size.width) : 0
    let lines = layout.lines
    
    var l = 0, lMax = lines.count
    while l < lMax {
        if let _cancel = cancel, _cancel() {
            break
        }
        var line = lines[l]
        if let tmpL = layout.truncatedLine, tmpL.index == line.index {
            line = tmpL
        }
        if !TextLineIntersectsClip(line, point: point, clipRect: clipRect) {
            l += 1
            continue
        }
        let runs = CTLineGetGlyphRuns(line.ctLine!)
        let rMax = CFArrayGetCount(runs)
        for r in 0..<rMax {
            let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, r), to: CTRun.self)
            let glyphCount = CTRunGetGlyphCount(run)
            if glyphCount == 0 {
                continue
            }
            let attrs = CTRunGetAttributes(run) as? [AnyHashable : Any]
            
            guard let border = attrs?[TextAttribute.textBlockBorderAttributeName] as? TextBorder else {
                continue
            }
            var lineStartIndex = line.index
            while lineStartIndex > 0 {
                if (lines[lineStartIndex - 1]).row == line.row {
                    lineStartIndex = (lineStartIndex - 1)
                } else {
                    break
                }
            }
            var unionRect = CGRect.zero
            let lineStartRow = (lines[lineStartIndex]).row
            var lineContinueIndex = lineStartIndex
            var lineContinueRow = lineStartRow
            
            repeat {
                let one = lines[lineContinueIndex]
                if lineContinueIndex == lineStartIndex {
                    unionRect = one.bounds
                } else {
                    unionRect = unionRect.union(one.bounds)
                }
                if lineContinueIndex + 1 == lMax {
                    break
                }
                let next = lines[lineContinueIndex + 1]
                if next.row != lineContinueRow {
                    let nextBorder = layout.text?._bs_attribute(NSAttributedString.Key(rawValue: TextAttribute.textBlockBorderAttributeName), at: next.range.location) as? TextBorder
                    if nextBorder == border {
                        lineContinueRow += 1
                    } else {
                        break
                    }
                }
                lineContinueIndex += 1
            } while true
            
            if isVertical {
                let insets: UIEdgeInsets = layout.container.insets
                unionRect.origin.y = insets.top
                unionRect.size.height = layout.container.size.height - insets.top - insets.bottom
            } else {
                let insets: UIEdgeInsets = layout.container.insets
                unionRect.origin.x = insets.left
                unionRect.size.width = layout.container.size.width - insets.left - insets.right
            }
            unionRect.origin.x += verticalOffset
            TextDrawBorderRects(context: context, size: size, border: border, rects: [NSValue(cgRect: unionRect)], isVertical: isVertical)
            l = lineContinueIndex
            break
        }
        l += 1
    }
    context.restoreGState()
}

private func TextDrawBorder(_ layout: TextLayout, context: CGContext, size: CGSize, point: CGPoint, type: TextBorderType, clipRect: CGRect? = nil, cancel: (() -> Bool)? = nil) {
    
    context.saveGState()
    context.translateBy(x: point.x, y: point.y)
    let isVertical = layout.container.isVerticalForm
    let verticalOffset: CGFloat = isVertical ? (size.width - layout.container.size.width) : 0
    let lines = layout.lines
    let borderKey = (type == TextBorderType.normal ? TextAttribute.textBorderAttributeName : TextAttribute.textBackgroundBorderAttributeName)
    var needJumpRun = false
    var jumpRunIndex: Int = 0
    
    var l = 0, lMax = lines.count
    while l < lMax {
        if let _cancel = cancel, _cancel() {
            break
        }
        var line = lines[l]
        if let tmpL = layout.truncatedLine, tmpL.index == line.index {
            line = tmpL
        }
        if !needJumpRun && !TextLineIntersectsClip(line, point: point, clipRect: clipRect) {
            l += 1
            continue
        }
        let runs = CTLineGetGlyphRuns(line.ctLine!)
        var r = 0, rMax = CFArrayGetCount(runs)
        while r < rMax {
            
            if needJumpRun {
                needJumpRun = false
                r = jumpRunIndex + 1
                if r >= rMax {
                    break
                }
            }
            let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, r), to: CTRun.self)
            let glyphCount = CTRunGetGlyphCount(run)
            if glyphCount == 0 {
                r += 1
                continue
            }
            let attrs = CTRunGetAttributes(run) as? [AnyHashable : AnyObject]
            
            guard let border = attrs?[borderKey] as? TextBorder else {
                r += 1
                continue
            }
            let localRunRange: CFRange = CTRunGetStringRange(run)
            if localRunRange.location == kCFNotFound || localRunRange.length == 0 {
                r += 1
                continue
            }
            let runRange = CFRange(location: localRunRange.location + line.ctStringOffset, length: localRunRange.length)
            if runRange.location + runRange.length > layout.text?.length ?? 0 {
                r += 1
                continue
            }
            var runRects = [NSValue]()
            var endLineIndex = l
            var endRunIndex: Int = r
            var endFound = false
            for ll in l..<lMax {
                if endFound {
                    break
                }
                var iLine = lines[ll]
                if let tmpL = layout.truncatedLine, tmpL.index == iLine.index {
                    iLine = tmpL
                }
                let iRuns = CTLineGetGlyphRuns(iLine.ctLine!)
                var extLineRect = CGRect.null
                
                let rr_ = (ll == l) ? r : 0, rrMax = CFArrayGetCount(iRuns)
                for rr in rr_..<rrMax {
                    let iRun = unsafeBitCast(CFArrayGetValueAtIndex(iRuns, rr), to: CTRun.self)
                    let iAttrs = CTRunGetAttributes(iRun) as? [AnyHashable : Any]
                    let iBorder = iAttrs?[borderKey] as? TextBorder
                    if !(border == iBorder) {
                        endFound = true
                        break
                    }
                    endLineIndex = ll
                    endRunIndex = rr
                    var iRunPosition = CGPoint.zero
                    CTRunGetPositions(iRun, CFRangeMake(0, 1), &iRunPosition)
                    var ascent: CGFloat = 0
                    var descent: CGFloat = 0
                    let iRunWidth: CGFloat = CGFloat(CTRunGetTypographicBounds(iRun, CFRangeMake(0, 0), &ascent, &descent, nil))
                    if isVertical {
                        TextUtilities.numberSwap(&iRunPosition.x, b: &iRunPosition.y)
                        iRunPosition.y += iLine.position.y
                        let iRect = CGRect(x: verticalOffset + iLine.position.x - descent, y: iRunPosition.y, width: ascent + descent, height: iRunWidth)
                        if extLineRect.isNull {
                            extLineRect = iRect
                        } else {
                            extLineRect = extLineRect.union(iRect)
                        }
                    } else {
                        iRunPosition.x += iLine.position.x
                        let iRect = CGRect(x: iRunPosition.x, y: iLine.position.y - ascent, width: iRunWidth, height: ascent + descent)
                        if extLineRect.isNull {
                            extLineRect = iRect
                        } else {
                            extLineRect = extLineRect.union(iRect)
                        }
                    }
                }
                if !extLineRect.isNull {
                    runRects.append(NSValue(cgRect: extLineRect))
                }
            }
            var drawRects = [NSValue]()
            guard let firstRect = runRects.first?.cgRectValue else {
                r += 1
                continue
            }
            var curRect = firstRect
            let reMax = runRects.count
            for re in 0..<reMax {
                let rect = runRects[re].cgRectValue
                if isVertical {
                    if abs(Float((rect.origin.x) - (curRect.origin.x))) < 1 {
                        curRect = TextMergeRectInSameLine(rect1: rect, rect2: curRect, isVertical: isVertical)
                    } else {
                        drawRects.append(NSValue(cgRect: curRect))
                        curRect = rect
                    }
                } else {
                    if abs(Float((rect.origin.y) - (curRect.origin.y))) < 1 {
                        curRect = TextMergeRectInSameLine(rect1: rect, rect2: curRect, isVertical: isVertical)
                    } else {
                        drawRects.append(NSValue(cgRect: curRect))
                        curRect = rect
                    }
                }
            }
            if !curRect.equalTo(CGRect.zero) {
                drawRects.append(NSValue(cgRect: curRect))
            }
            TextDrawBorderRects(context: context, size: size, border: border, rects: drawRects, isVertical: isVertical)
            if l == endLineIndex {
                r = endRunIndex
            } else {
                l = endLineIndex - 1
                needJumpRun = true
                jumpRunIndex = endRunIndex
                break
            }
            r += 1
        }
        l += 1
    }
    context.restoreGState()
}

private func TextDrawDecoration(_ layout: TextLayout, context: CGContext, size: CGSize, point: CGPoint, type: TextDecorationType, clipRect: CGRect? = nil, cancel: (() -> Bool)? = nil) {
    
    let lines = layout.lines
    context.saveGState()
    context.translateBy(x: point.x, y: point.y)
    let isVertical = layout.container.isVerticalForm
    let verticalOffset: CGFloat = isVertical ? (size.width - layout.container.size.width) : 0
    context.translateBy(x: verticalOffset, y: 0)
    
    let lMax = layout.lines.count
    for l in 0..<lMax {
        if let _cancel = cancel, _cancel() {
            break
        }
        var line = lines[l]
        if let tmpL = layout.truncatedLine, tmpL.index == line.index {
            line = tmpL
        }
        if !TextLineIntersectsClip(line, point: point, clipRect: clipRect) {
            continue
        }
        let runs = CTLineGetGlyphRuns(line.ctLine!)
        let rMax = CFArrayGetCount(runs)
        var xHeight: CGFloat = 0
        var underlinePosition: CGFloat = 0
        var lineThickness: CGFloat = 0
        var metricsComputed = false
        for r in 0..<rMax {
            let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, r), to: CTRun.self)
            let glyphCount = CTRunGetGlyphCount(run)
            if glyphCount == 0 {
                continue
            }
            let attrs = CTRunGetAttributes(run) as? [AnyHashable : Any]
            let underline = attrs?[TextAttribute.textUnderlineAttributeName] as? TextDecoration
            let strikethrough = attrs?[TextAttribute.textStrikethroughAttributeName] as? TextDecoration
            var needDrawUnderline = false
            var needDrawStrikethrough = false
            if (type.rawValue & TextDecorationType.underline.rawValue) != 0 && (underline?.styleRawValue ?? 0) > 0 {
                needDrawUnderline = true
            }
            if (type.rawValue & TextDecorationType.strikethrough.rawValue) != 0 && (strikethrough?.styleRawValue ?? 0) > 0 {
                needDrawStrikethrough = true
            }
            if !needDrawUnderline && !needDrawStrikethrough {
                continue
            }
            let localRunRange: CFRange = CTRunGetStringRange(run)
            if localRunRange.location == kCFNotFound || localRunRange.length == 0 { continue }
            let runRange = CFRange(location: localRunRange.location + line.ctStringOffset, length: localRunRange.length)
            if runRange.location + runRange.length > layout.text!.length {
                continue
            }
            let runStr = layout.text!.attributedSubstring(from: NSRange(location: runRange.location, length: runRange.length)).string
            if TextUtilities.textIsLinebreakString((runStr)) {
                continue // may need more checks...
            }
            if !metricsComputed {
                TextGetRunsMaxMetric(runs: runs, xHeight: &xHeight, underlinePosition: &underlinePosition, lineThickness: &lineThickness)
                metricsComputed = true
            }
            var underlineStart = CGPoint.zero
            var strikethroughStart = CGPoint.zero
            var length: CGFloat = 0
            if isVertical {
                underlineStart.x = line.position.x + underlinePosition
                strikethroughStart.x = line.position.x + xHeight / 2
                var runPosition = CGPoint.zero
                CTRunGetPositions(run, CFRangeMake(0, 1), &runPosition)
                strikethroughStart.y = runPosition.x + line.position.y
                underlineStart.y = strikethroughStart.y
                length = CGFloat(CTRunGetTypographicBounds(run, CFRangeMake(0, 0), nil, nil, nil))
            } else {
                underlineStart.y = line.position.y - underlinePosition
                strikethroughStart.y = line.position.y - xHeight / 2
                var runPosition = CGPoint.zero
                CTRunGetPositions(run, CFRangeMake(0, 1), &runPosition)
                strikethroughStart.x = runPosition.x + line.position.x
                underlineStart.x = strikethroughStart.x
                length = CGFloat(CTRunGetTypographicBounds(run, CFRangeMake(0, 0), nil, nil, nil))
            }
            
            let resolvedTraits = UITraitCollection.current
            if needDrawUnderline, let underline = underline {
                let color: CGColor = underline.color?.resolvedColor(with: resolvedTraits).cgColor
                    ?? (attrs?[NSAttributedString.Key.foregroundColor] as? UIColor)?.resolvedColor(with: resolvedTraits).cgColor
                    ?? (attrs?[kCTForegroundColorAttributeName] as! CGColor?)
                    ?? UIColor.label.resolvedColor(with: resolvedTraits).cgColor
                
                let thickness = underline.width.map { CGFloat($0.floatValue) } ?? lineThickness
                var shadow = underline.shadow
                while let currentShadow = shadow {
                    guard let shadowColor = currentShadow.color else {
                        shadow = currentShadow.subShadow
                        continue
                    }
                    let offsetAlterX: CGFloat = size.width + 0xffff
                    context.saveGState()
                    do {
                        var offset = currentShadow.offset
                        offset.width -= offsetAlterX
                        context.saveGState()
                        do {
                            context.setShadow(offset: offset, blur: currentShadow.radius, color: shadowColor.resolvedColor(with: resolvedTraits).cgColor)
                            context.setBlendMode(currentShadow.blendMode)
                            context.translateBy(x: offsetAlterX, y: 0)
                            TextDrawLineStyle(context: context, length: length, lineWidth: thickness, styleRawValue: underline.styleRawValue, position: underlineStart, color: color, isVertical: isVertical)
                        }
                        context.restoreGState()
                    }
                    context.restoreGState()
                    shadow = currentShadow.subShadow
                }
                TextDrawLineStyle(context: context, length: length, lineWidth: thickness, styleRawValue: underline.styleRawValue, position: underlineStart, color: color, isVertical: isVertical)
            }
            
            if needDrawStrikethrough, let strikethrough = strikethrough {
                let color: CGColor = strikethrough.color?.resolvedColor(with: resolvedTraits).cgColor
                    ?? (attrs?[NSAttributedString.Key.foregroundColor] as? UIColor)?.resolvedColor(with: resolvedTraits).cgColor
                    ?? (attrs?[kCTForegroundColorAttributeName] as! CGColor?)
                    ?? UIColor.label.resolvedColor(with: resolvedTraits).cgColor
                
                let thickness = strikethrough.width.map { CGFloat($0.floatValue) } ?? lineThickness
                var shadow = strikethrough.shadow
                while let currentShadow = shadow {
                    guard let shadowColor = currentShadow.color else {
                        shadow = currentShadow.subShadow
                        continue
                    }
                    let offsetAlterX: CGFloat = size.width + 0xffff
                    context.saveGState()
                    do {
                        var offset = currentShadow.offset
                        offset.width -= offsetAlterX
                        context.saveGState()
                        do {
                            context.setShadow(offset: offset, blur: currentShadow.radius, color: shadowColor.resolvedColor(with: resolvedTraits).cgColor)
                            context.setBlendMode(currentShadow.blendMode)
                            context.translateBy(x: offsetAlterX, y: 0)
                            TextDrawLineStyle(context: context, length: length, lineWidth: thickness, styleRawValue: strikethrough.styleRawValue, position: strikethroughStart, color: color, isVertical: isVertical)
                        }
                        context.restoreGState()
                    }
                    context.restoreGState()
                    shadow = currentShadow.subShadow
                }
                TextDrawLineStyle(context: context, length: length, lineWidth: thickness, styleRawValue: strikethrough.styleRawValue, position: strikethroughStart, color: color, isVertical: isVertical)
            }
        }
    }
    context.restoreGState()
}

private func TextDrawAttachment(_ layout: TextLayout, context: CGContext?, size: CGSize, point: CGPoint, targetView: UIView?, targetLayer: CALayer?, clipRect: CGRect? = nil, cancel: (() -> Bool)? = nil) {
    
    let isVertical = layout.container.isVerticalForm
    let verticalOffset: CGFloat = isVertical ? (size.width - layout.container.size.width) : 0
    let max = layout.attachments?.count ?? 0
    for i in 0..<max {
        let a = layout.attachments![i]
        if a.content == nil {
            continue
        }
        var image: UIImage? = nil
        var view: UIView? = nil
        var layer: CALayer? = nil
        if (a.content is UIImage) {
            image = a.content as? UIImage
        } else if (a.content is UIView) {
            view = a.content as? UIView
        } else if (a.content is CALayer) {
            layer = a.content as? CALayer
        }
        if image == nil && view == nil && layer == nil {
            continue
        }
        if image != nil && context == nil {
            continue
        }
        if view != nil && targetView == nil {
            continue
        }
        if layer != nil && targetLayer == nil {
            continue
        }
        if let _cancel = cancel, _cancel() {
            break
        }
        let asize: CGSize
        if let img = image {
            asize = img.size
        } else if let v = view {
            guard Thread.isMainThread else { continue }
            asize = MainActor.assumeIsolated { v.frame.size }
        } else {
            guard Thread.isMainThread else { continue }
            asize = layer!.frame.size
        }
        var rect = (layout.attachmentRects?[i])?.cgRectValue
        if isVertical {
            rect = rect?.inset(by: UIEdgeInsetRotateVertical(insets: a.contentInsets))
        } else {
            rect = rect?.inset(by: a.contentInsets)
        }
        rect = TextUtilities.textCGRectFit(with: a.contentMode, rect: rect!, size: asize)
        rect = TextUtilities.textCGRect(pixelRound: rect!)
        rect = rect?.standardized
        rect?.origin.x += point.x + verticalOffset
        rect?.origin.y += point.y
        if let clipRect = clipRect, let r = rect, !r.intersects(clipRect) {
            continue
        }
        if image != nil {
            if let ref = image!.cgImage {
                context?.saveGState()
                context?.translateBy(x: 0, y: rect!.maxY + rect!.minY)
                context?.scaleBy(x: 1, y: -1)
                context?.draw(ref, in: rect!)
                context?.restoreGState()
            }
        } else if let v = view {
            guard Thread.isMainThread else { continue }
            let finalRect = rect!
            MainActor.assumeIsolated {
                v.frame = finalRect
                targetView?.addSubview(v)
            }
        } else if layer != nil {
            guard Thread.isMainThread else { continue }
            layer!.frame = rect!
            targetLayer?.addSublayer(layer!)
        }
    }
}

private func TextDrawShadow(_ layout: TextLayout, context: CGContext, size: CGSize, point: CGPoint, clipRect: CGRect? = nil, cancel: (() -> Bool)? = nil) {
    
    // move out of context. (0xFFFF is just a random large number)
    let offsetAlterX: CGFloat = size.width + 0xffff
    let isVertical = layout.container.isVerticalForm
    let verticalOffset: CGFloat = isVertical ? (size.width - layout.container.size.width) : 0
    let resolvedTraits = UITraitCollection.current
    context.saveGState()
    do {
        context.translateBy(x: point.x, y: point.y)
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        let lines = layout.lines
        let lMax = layout.lines.count
        for l in 0..<lMax {
            if let _cancel = cancel, _cancel() {
                break
            }
            var line = lines[l]
            if let tmp = layout.truncatedLine, tmp.index == line.index {
                line = tmp
            }
            if !TextLineIntersectsClip(line, point: point, clipRect: clipRect) {
                continue
            }
            let lineRunRanges = line.verticalRotateRange
            let linePosX = line.position.x
            let linePosY: CGFloat = size.height - line.position.y
            let runs = CTLineGetGlyphRuns(line.ctLine!)
            let rMax = CFArrayGetCount(runs)
            for r in 0..<rMax {
                let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, r), to: CTRun.self)
                context.textMatrix = .identity
                context.textPosition = CGPoint(x: linePosX, y: linePosY)
                let attrs = CTRunGetAttributes(run) as? [AnyHashable : Any]
                var shadow = attrs?[TextAttribute.textShadowAttributeName] as? TextShadow
                let nsShadow = TextShadow.shadow(with: (attrs?[NSAttributedString.Key.shadow] as? NSShadow)) // NSShadow compatible
                
                if nsShadow != nil {
                    nsShadow!.subShadow = shadow
                    shadow = nsShadow
                }
            
                while shadow != nil {
                    if shadow?.color == nil {
                        shadow = shadow?.subShadow
                        continue
                    }
                    var offset: CGSize = shadow!.offset
                    offset.width -= offsetAlterX
                    context.saveGState()
                    do {
                        let resolvedColor = shadow!.color!.resolvedColor(with: resolvedTraits)
                        context.setShadow(offset: offset, blur: shadow!.radius, color: resolvedColor.cgColor)
                        context.setBlendMode(shadow!.blendMode)
                        context.translateBy(x: offsetAlterX, y: 0)
                        TextDrawRun(line: line, run: run, context: context, size: size, isVertical: isVertical, runRanges: lineRunRanges?[r], verticalOffset: verticalOffset)
                    }
                    context.restoreGState()
                    shadow = shadow!.subShadow
                }
            }
        }
    }
    context.restoreGState()
}

private func TextDrawInnerShadow(_ layout: TextLayout, context: CGContext, size: CGSize, point: CGPoint, clipRect: CGRect? = nil, cancel: (() -> Bool)? = nil) {
    
    context.saveGState()
    context.translateBy(x: point.x, y: point.y)
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: 1, y: -1)
    context.textMatrix = .identity
    let isVertical = layout.container.isVerticalForm
    let verticalOffset: CGFloat = isVertical ? (size.width - layout.container.size.width) : 0
    let resolvedTraits = UITraitCollection.current
    let lines = layout.lines
    
    let lMax = lines.count
    for l in 0..<lMax {
        if let _cancel = cancel, _cancel() {
            break
        }
        var line = lines[l]
        if let tmp = layout.truncatedLine, tmp.index == line.index {
            line = tmp
        }
        if !TextLineIntersectsClip(line, point: point, clipRect: clipRect) {
            continue
        }
        let lineRunRanges = line.verticalRotateRange
        let linePosX = line.position.x
        let linePosY: CGFloat = size.height - line.position.y
        let runs = CTLineGetGlyphRuns(line.ctLine!)
        let rMax = CFArrayGetCount(runs)
        for r in 0..<rMax {
            let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, r), to: CTRun.self)
            if CTRunGetGlyphCount(run) == 0 {
                continue
            }
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: linePosX, y: linePosY)
            let attrs = CTRunGetAttributes(run) as? [AnyHashable : Any]
            var shadow = attrs?[TextAttribute.textInnerShadowAttributeName] as? TextShadow
            while shadow != nil {
                if shadow?.color == nil {
                    shadow = shadow?.subShadow
                    continue
                }
                var runPosition = CGPoint.zero
                CTRunGetPositions(run, CFRangeMake(0, 1), &runPosition)
                var runImageBounds: CGRect = CTRunGetImageBounds(run, context, CFRangeMake(0, 0))
                runImageBounds.origin.x += runPosition.x
                if runImageBounds.size.width < 0.1 || runImageBounds.size.height < 0.1 {
                    continue
                }
                let runAttrs = CTRunGetAttributes(run) as! [String: AnyObject]
                
                if let _ = runAttrs[TextAttribute.textGlyphTransformAttributeName] as? NSValue {
                    runImageBounds = CGRect(x: 0, y: 0, width: size.width, height: size.height)
                }
                // text inner shadow (2 transparency layers: outer glyph mask + inner cutout shadow)
                let resolvedColor = shadow!.color!.resolvedColor(with: resolvedTraits)
                context.saveGState()
                do {
                    context.setBlendMode(shadow!.blendMode)
                    context.setShadow(offset: CGSize.zero, blur: 0, color: nil)
                    context.setAlpha(resolvedColor.cgColor.alpha)
                    context.clip(to: runImageBounds)
                    context.beginTransparencyLayer(auxiliaryInfo: nil)
                    do {
                        TextDrawRun(line: line, run: run, context: context, size: size, isVertical: isVertical, runRanges: lineRunRanges?[r], verticalOffset: verticalOffset)
                        context.setBlendMode(CGBlendMode.sourceIn)
                        let opaqueShadowColor = resolvedColor.withAlphaComponent(1).cgColor
                        context.beginTransparencyLayer(auxiliaryInfo: nil)
                        do {
                            context.setShadow(offset: shadow!.offset, blur: shadow!.radius, color: opaqueShadowColor)
                            context.setFillColor(opaqueShadowColor)
                            context.fill(runImageBounds)
                            context.setShadow(offset: CGSize.zero, blur: 0, color: nil)
                            context.setBlendMode(CGBlendMode.destinationOut)
                            TextDrawRun(line: line, run: run, context: context, size: size, isVertical: isVertical, runRanges: lineRunRanges?[r], verticalOffset: verticalOffset)
                        }
                        context.endTransparencyLayer()
                    }
                    context.endTransparencyLayer()
                }
                context.restoreGState()
                shadow = shadow!.subShadow
            }
        }
    }
    context.restoreGState()
}

private func TextDrawDebug(_ layout: TextLayout, context: CGContext, size: CGSize, point: CGPoint, op: TextDebugOption?, clipRect: CGRect? = nil) {
    
    let resolvedTraits = UITraitCollection.current
    func drawDebugNumber(_ text: String, color: UIColor, at position: CGPoint) {
        let resolvedCG = color.resolvedColor(with: resolvedTraits).cgColor
        let font = CTFontCreateWithName("Helvetica" as CFString, 6, nil)
        let attr = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(rawValue: kCTFontAttributeName as String): font,
            NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): resolvedCG
        ])
        let ctLine = CTLineCreateWithAttributedString(attr as CFAttributedString)
        context.saveGState()
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = CGPoint(x: position.x, y: position.y + 6)
        CTLineDraw(ctLine, context)
        context.restoreGState()
    }

    context.saveGState()
    context.translateBy(x: point.x, y: point.y)
    context.setLineWidth(1.0 / TextUtilities.textScreenScale)
    context.setLineDash(phase: 0, lengths: [])
    context.setLineJoin(CGLineJoin.miter)
    context.setLineCap(CGLineCap.butt)
    let isVertical = layout.container.isVerticalForm
    let verticalOffset: CGFloat = (isVertical ? (size.width - layout.container.size.width) : 0)
    context.translateBy(x: verticalOffset, y: 0)
    
    if op?.ctFrameBorderColor != nil || op?.ctFrameFillColor != nil {
        var path = layout.container.path
        if path == nil {
            var rect = CGRect.zero
            rect.size = layout.container.size
            rect = rect.inset(by: layout.container.insets)
            if op?.ctFrameBorderColor != nil {
                rect = TextUtilities.textCGRect(pixelHalf: rect)
            } else {
                rect = TextUtilities.textCGRect(pixelRound: rect)
            }
            path = UIBezierPath(rect: rect)
        }
        path?.close()
        for ex in layout.container.exclusionPaths ?? [] {
            path?.append(ex)
        }
        if let fillColor = op?.ctFrameFillColor {
            context.setFillColor(fillColor.resolvedColor(with: resolvedTraits).cgColor)
            if layout.container.pathLineWidth > 0 {
                context.saveGState()
                do {
                    context.beginTransparencyLayer(auxiliaryInfo: nil)
                    do {
                        context.addPath(path!.cgPath)
                        if layout.container.pathFillEvenOdd {
                            context.fillPath(using: .evenOdd)
                        } else {
                            context.fillPath()
                        }
                        context.setBlendMode(CGBlendMode.destinationOut)
                        context.setFillColor(UIColor.black.cgColor)
                        let cgPath = path!.cgPath.copy(strokingWithWidth: layout.container.pathLineWidth, lineCap: .butt, lineJoin: .miter, miterLimit: 0, transform: .identity)
                        //if cgPath
                        context.addPath(cgPath)
                        context.fillPath()
                    }
                    context.endTransparencyLayer()
                }
                context.restoreGState()
            } else {
                context.addPath(path!.cgPath)
                if layout.container.pathFillEvenOdd {
                    context.fillPath(using: .evenOdd)
                } else {
                    context.fillPath()
                }
            }
        }
        if let borderColor = op?.ctFrameBorderColor {
            context.saveGState()
            do {
                if layout.container.pathLineWidth > 0 {
                    context.setLineWidth(layout.container.pathLineWidth)
                }
                context.setStrokeColor(borderColor.resolvedColor(with: resolvedTraits).cgColor)
                context.addPath(path!.cgPath)
                context.strokePath()
            }
            context.restoreGState()
        }
    }
    
    let lines = layout.lines
    let lMax = lines.count
    for l in 0..<lMax {
        var line = lines[l]
        if let tmp = layout.truncatedLine, tmp.index == line.index {
            line = tmp
        }
        if !TextLineIntersectsClip(line, point: point, clipRect: clipRect) {
            continue
        }
        let lineBounds = line.bounds
        if let fillColor = op?.ctLineFillColor {
            context.setFillColor(fillColor.resolvedColor(with: resolvedTraits).cgColor)
            context.addRect(TextUtilities.textCGRect(pixelRound: lineBounds))
            context.fillPath()
        }
        if let borderColor = op?.ctLineBorderColor {
            context.setStrokeColor(borderColor.resolvedColor(with: resolvedTraits).cgColor)
            context.addRect(TextUtilities.textCGRect(pixelHalf: lineBounds))
            context.strokePath()
        }
        if let baseColor = op?.baselineColor {
            context.setStrokeColor(baseColor.resolvedColor(with: resolvedTraits).cgColor)
            if isVertical {
                let x: CGFloat = TextUtilities.textCGFloat(pixelHalf: line.position.x)
                let y1: CGFloat = TextUtilities.textCGFloat(pixelHalf: line.top)
                let y2: CGFloat = TextUtilities.textCGFloat(pixelHalf: line.bottom)
                context.move(to: CGPoint(x: x, y: y1))
                context.addLine(to: CGPoint(x: x, y: y2))
                context.strokePath()
            } else {
                let x1: CGFloat = TextUtilities.textCGFloat(pixelHalf: lineBounds.origin.x)
                let x2: CGFloat = TextUtilities.textCGFloat(pixelHalf: (lineBounds.origin.x + lineBounds.size.width))
                let y: CGFloat = TextUtilities.textCGFloat(pixelHalf: line.position.y)
                context.move(to: CGPoint(x: x1, y: y))
                context.addLine(to: CGPoint(x: x2, y: y))
                context.strokePath()
            }
        }
        if let numColor = op?.ctLineNumberColor {
            drawDebugNumber(l.description, color: numColor, at: CGPoint(x: line.position.x, y: line.position.y - (isVertical ? 1 : 6)))
        }
        if op?.ctRunFillColor != nil || op?.ctRunBorderColor != nil || op?.ctRunNumberColor != nil || op?.cgGlyphFillColor != nil || op?.cgGlyphBorderColor != nil {
            let runs = CTLineGetGlyphRuns(line.ctLine!)
            let rMax = CFArrayGetCount(runs)
            for r in 0..<rMax {
                let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, r), to: CTRun.self)
                let glyphCount: CFIndex = CTRunGetGlyphCount(run)
                if glyphCount == 0 {
                    continue
                }
                let glyphPositions = UnsafeMutablePointer<CGPoint>.allocate(capacity: glyphCount)
                CTRunGetPositions(run, CFRangeMake(0, glyphCount), glyphPositions)
                let glyphAdvances = UnsafeMutablePointer<CGSize>.allocate(capacity: glyphCount)
                CTRunGetAdvances(run, CFRangeMake(0, glyphCount), glyphAdvances)
                var runPosition: CGPoint = glyphPositions[0]
                
                if isVertical {
                    TextUtilities.numberSwap(&runPosition.x, b: &runPosition.y)
                    runPosition.x = line.position.x
                    runPosition.y += line.position.y
                } else {
                    runPosition.x += line.position.x
                    runPosition.y = line.position.y - runPosition.y
                }
                var ascent: CGFloat = 0
                var descent: CGFloat = 0
                var leading: CGFloat = 0
                let width = CGFloat(CTRunGetTypographicBounds(run, CFRangeMake(0, 0), &ascent, &descent, &leading))
                var runTypoBounds = CGRect.zero
                if isVertical {
                    runTypoBounds = CGRect(x: runPosition.x - descent, y: runPosition.y, width: ascent + descent, height: width)
                } else {
                    runTypoBounds = CGRect(x: runPosition.x, y: line.position.y - ascent, width: width, height: ascent + descent)
                }
                if let fillColor = op?.ctRunFillColor {
                    context.setFillColor(fillColor.resolvedColor(with: resolvedTraits).cgColor)
                    context.addRect(TextUtilities.textCGRect(pixelRound: runTypoBounds))
                    context.fillPath()
                }
                if let borderColor = op?.ctRunBorderColor {
                    context.setStrokeColor(borderColor.resolvedColor(with: resolvedTraits).cgColor)
                    context.addRect(TextUtilities.textCGRect(pixelHalf: runTypoBounds))
                    context.strokePath()
                }
                if let numColor = op?.ctRunNumberColor {
                    drawDebugNumber(r.description, color: numColor, at: CGPoint(x: runTypoBounds.origin.x, y: runTypoBounds.origin.y - 1))
                }
                if op?.cgGlyphBorderColor != nil || op?.cgGlyphFillColor != nil {
                    for g in 0..<glyphCount {
                        var pos: CGPoint = glyphPositions[g]
                        let adv: CGSize = glyphAdvances[g]
                        var rect = CGRect.zero
                        if isVertical {
                            TextUtilities.numberSwap(&pos.x, b: &pos.y)
                            pos.x = runPosition.x
                            pos.y += line.position.y
                            rect = CGRect(x: pos.x - descent, y: pos.y, width: runTypoBounds.size.width, height: adv.width)
                        } else {
                            pos.x += line.position.x
                            pos.y = runPosition.y
                            rect = CGRect(x: pos.x, y: pos.y - ascent, width: adv.width, height: runTypoBounds.size.height)
                        }
                        if let fillColor = op?.cgGlyphFillColor {
                            context.setFillColor(fillColor.resolvedColor(with: resolvedTraits).cgColor)
                            context.addRect(TextUtilities.textCGRect(pixelRound: rect))
                            context.fillPath()
                        }
                        if let borderColor = op?.cgGlyphBorderColor {
                            context.setStrokeColor(borderColor.resolvedColor(with: resolvedTraits).cgColor)
                            context.addRect(TextUtilities.textCGRect(pixelHalf: rect))
                            context.strokePath()
                        }
                    }
                }
                glyphPositions.deallocate()
                glyphAdvances.deallocate()
            }
        }
    }
    context.restoreGState()
}
