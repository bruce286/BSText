//
//  TextUtilities+UIKit.swift
//  BSTextRender
//
//  UIKit-facing TextUtilities facade. Pure math, CoreText, CoreGraphics, Unicode,
//  and pixel-alignment implementations live in `BSTextCore.BSTextCoreUtilities`.
//

import BSTextCore
import UIKit
import os.lock

public class TextUtilities: NSObject {

    // MARK: - Application & Scene Helpers

    @objc public static let isAppExtension: Bool = {
        if Bundle.main.bundlePath.hasSuffix(".appex") {
            return true
        }
        guard let cls = NSClassFromString("UIApplication") as? NSObject.Type else {
            return true
        }
        let sel = NSSelectorFromString("sharedApplication")
        return !cls.responds(to: sel)
    }()

    @MainActor
    @objc public static var sharedApplication: UIApplication? {
        guard !TextUtilities.isAppExtension,
              let cls = NSClassFromString("UIApplication") as? NSObject.Type else {
            return nil
        }
        let sel = NSSelectorFromString("sharedApplication")
        guard cls.responds(to: sel) else {
            return nil
        }
        return cls.perform(sel)?.takeUnretainedValue() as? UIApplication
    }

    @MainActor
    @objc public static var keyWindowForScene: UIWindow? {
        guard let app = TextUtilities.sharedApplication else {
            return nil
        }
        for scene in app.connectedScenes {
            guard scene.activationState == .foregroundActive, let windowScene = scene as? UIWindowScene else {
                continue
            }
            if let window = windowScene.windows.first(where: { $0.isKeyWindow }) {
                return window
            }
        }
        for scene in app.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else {
                continue
            }
            if let window = windowScene.windows.first(where: { $0.isKeyWindow }) {
                return window
            }
        }
        return nil
    }

    @MainActor
    @objc public static var windowsForScenes: [UIWindow] {
        guard let app = TextUtilities.sharedApplication else {
            return []
        }
        return app.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
    }

    // MARK: - General & Linebreak Forwarding

    public static func numberSwap<T>(_ a: inout T, b: inout T) {
        (a, b) = (b, a)
    }

    @objc public static func textClamp(x: CGFloat, low: CGFloat, high: CGFloat) -> CGFloat {
        return BSTextCoreUtilities.clamp(x, low: low, high: high)
    }

    @objc @inline(__always) public static func textIsLinebreakChar(_ c: unichar) -> Bool {
        return BSTextCoreUtilities.isLinebreakChar(c)
    }

    @objc @inline(__always) public static func textIsLinebreakString(_ str: String?) -> Bool {
        return BSTextCoreUtilities.isLinebreakString(str)
    }

    @objc @inline(__always) public static func textLinebreakTailLength(_ str: String?) -> Int {
        return BSTextCoreUtilities.linebreakTailLength(str)
    }

    @objc(textCheckingTypeFromUIDataDetectorType:)
    @inline(__always) public static func textCheckingType(from types: UIDataDetectorTypes) -> NSTextCheckingResult.CheckingType {
        var t = NSTextCheckingResult.CheckingType(rawValue: 0)
        if types.rawValue & UIDataDetectorTypes.phoneNumber.rawValue != 0 {
            t.insert(.phoneNumber)
        }
        if types.rawValue & UIDataDetectorTypes.link.rawValue != 0 {
            t.insert(.link)
        }
        if types.rawValue & UIDataDetectorTypes.address.rawValue != 0 {
            t.insert(.address)
        }
        if types.rawValue & UIDataDetectorTypes.calendarEvent.rawValue != 0 {
            t.insert(.date)
        }
        return t
    }

    // MARK: - Font & Emoji Helpers

    @objc @inline(__always) public static func textUIFontIsEmoji(_ font: UIFont?) -> Bool {
        return font?.fontName == "AppleColorEmoji"
    }

    @objc @inline(__always) public static func textCTFontIsEmoji(_ font: CTFont?) -> Bool {
        return BSTextCoreUtilities.ctFontIsEmoji(font)
    }

    @objc @inline(__always) public static func textCGFontIsEmoji(_ font: CGFont?) -> Bool {
        return BSTextCoreUtilities.cgFontIsEmoji(font)
    }

    @objc @inline(__always) public static func textCTFontContainsColorBitmapGlyphs(_ font: CTFont?) -> Bool {
        return BSTextCoreUtilities.ctFontContainsColorBitmapGlyphs(font)
    }

    @objc @inline(__always) public static func textCGGlyphIsBitmap(_ font: CTFont?, glyph: CGGlyph) -> Bool {
        return BSTextCoreUtilities.cgGlyphIsBitmap(font, glyph: glyph)
    }

    @objc(textEmojiGetAscentWithFontSize:)
    @inline(__always) public static func textEmojiGetAscent(with fontSize: CGFloat) -> CGFloat {
        return BSTextCoreUtilities.emojiAscent(forFontSize: fontSize)
    }

    @objc(textEmojiGetDescentWithFontSize:)
    @inline(__always) public static func textEmojiGetDescent(with fontSize: CGFloat) -> CGFloat {
        return BSTextCoreUtilities.emojiDescent(forFontSize: fontSize)
    }

    @objc(textEmojiGetGlyphBoundingRectWithFontSize:)
    @inline(__always) public static func textEmojiGetGlyphBoundingRect(with fontSize: CGFloat) -> CGRect {
        return BSTextCoreUtilities.emojiGlyphBoundingRect(forFontSize: fontSize)
    }

    @objc public static var textVerticalFormRotateCharacterSet: NSCharacterSet {
        return BSTextCoreUtilities.verticalFormRotateCharacterSet as NSCharacterSet
    }

    @objc public static var textVerticalFormRotateAndMoveCharacterSet: NSCharacterSet {
        return BSTextCoreUtilities.verticalFormRotateAndMoveCharacterSet as NSCharacterSet
    }

    // MARK: - Math & Affine Transform Forwarding

    @objc(textRadiansFromDegrees:)
    @inline(__always) public static func textRadians(from degrees: CGFloat) -> CGFloat {
        return BSTextCoreUtilities.radians(fromDegrees: degrees)
    }

    @objc(textDegreesFromRadians:)
    @inline(__always) public static func textDegrees(from radians: CGFloat) -> CGFloat {
        return BSTextCoreUtilities.degrees(fromRadians: radians)
    }

    @objc(textCGAffineTransformGetRotation:)
    @inline(__always) public static func textCGAffineTransformGetRotation(_ transform: CGAffineTransform) -> CGFloat {
        return BSTextCoreUtilities.rotation(of: transform)
    }

    @objc(textCGAffineTransformGetScaleX:)
    @inline(__always) public static func textCGAffineTransformGetScaleX(_ transform: CGAffineTransform) -> CGFloat {
        return BSTextCoreUtilities.scaleX(of: transform)
    }

    @objc(textCGAffineTransformGetScaleY:)
    @inline(__always) public static func textCGAffineTransformGetScaleY(_ transform: CGAffineTransform) -> CGFloat {
        return BSTextCoreUtilities.scaleY(of: transform)
    }

    @objc(textCGAffineTransformGetTranslateX:)
    @inline(__always) public static func textCGAffineTransformGetTranslateX(_ transform: CGAffineTransform) -> CGFloat {
        return transform.tx
    }

    @objc(textCGAffineTransformGetTranslateY:)
    @inline(__always) public static func textCGAffineTransformGetTranslateY(_ transform: CGAffineTransform) -> CGFloat {
        return transform.ty
    }

    public static func textCGAffineTransformGet(from before: [CGPoint], _ after: [CGPoint]) -> CGAffineTransform {
        return BSTextCoreUtilities.affineTransform(from: before, to: after)
    }

    @MainActor
    @objc(textCGAffineTransformGetFromView:to:)
    public static func textCGAffineTransformGet(from: UIView?, to: UIView?) -> CGAffineTransform {
        guard let from = from, let to = to else {
            return .identity
        }
        let before = [CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 0)]
        let after = before.map { from.bs_convertPoint($0, toViewOrWindow: to) }
        return BSTextCoreUtilities.affineTransform(from: before, to: after)
    }

    @objc @inline(__always) public static func textCGAffineTransformMakeSkew(_ x: CGFloat, y: CGFloat) -> CGAffineTransform {
        return BSTextCoreUtilities.makeSkew(x: x, y: y)
    }

    @objc @inline(__always) public static func textUIEdgeInsetsInvert(_ insets: UIEdgeInsets) -> UIEdgeInsets {
        return UIEdgeInsets(top: -insets.top, left: -insets.left, bottom: -insets.bottom, right: -insets.right)
    }

    // MARK: - Content Mode & Gravity

    static let textCAGravityToUIViewContentModeDic: [CALayerContentsGravity: Int] = [
        .center: UIView.ContentMode.center.rawValue,
        .top: UIView.ContentMode.top.rawValue,
        .bottom: UIView.ContentMode.bottom.rawValue,
        .left: UIView.ContentMode.left.rawValue,
        .right: UIView.ContentMode.right.rawValue,
        .topLeft: UIView.ContentMode.topLeft.rawValue,
        .topRight: UIView.ContentMode.topRight.rawValue,
        .bottomLeft: UIView.ContentMode.bottomLeft.rawValue,
        .bottomRight: UIView.ContentMode.bottomRight.rawValue,
        .resize: UIView.ContentMode.scaleToFill.rawValue,
        .resizeAspect: UIView.ContentMode.scaleAspectFit.rawValue,
        .resizeAspectFill: UIView.ContentMode.scaleAspectFill.rawValue
    ]

    @objc public static func textCAGravityToUIViewContentMode(_ gravity: CALayerContentsGravity?) -> UIView.ContentMode {
        guard let g = gravity,
              let raw = textCAGravityToUIViewContentModeDic[g],
              let mode = UIView.ContentMode(rawValue: raw) else {
            return .scaleToFill
        }
        return mode
    }

    @objc public static func textUIViewContentModeToCAGravity(contentMode: UIView.ContentMode) -> String {
        switch contentMode {
        case .scaleToFill, .redraw:
            return CALayerContentsGravity.resize.rawValue
        case .scaleAspectFit:
            return CALayerContentsGravity.resizeAspect.rawValue
        case .scaleAspectFill:
            return CALayerContentsGravity.resizeAspectFill.rawValue
        case .center:
            return CALayerContentsGravity.center.rawValue
        case .top:
            return CALayerContentsGravity.top.rawValue
        case .bottom:
            return CALayerContentsGravity.bottom.rawValue
        case .left:
            return CALayerContentsGravity.left.rawValue
        case .right:
            return CALayerContentsGravity.right.rawValue
        case .topLeft:
            return CALayerContentsGravity.topLeft.rawValue
        case .topRight:
            return CALayerContentsGravity.topRight.rawValue
        case .bottomLeft:
            return CALayerContentsGravity.bottomLeft.rawValue
        case .bottomRight:
            return CALayerContentsGravity.bottomRight.rawValue
        default:
            return CALayerContentsGravity.resize.rawValue
        }
    }

    @objc(textCGRectFitWithContentMode:rect:size:)
    public static func textCGRectFit(with contentMode: UIView.ContentMode, rect: CGRect, size: CGSize) -> CGRect {
        return BSTextCoreUtilities.rectFit(rect: rect, size: size, mode: contentMode.bs_contentFitMode)
    }

    // MARK: - Display Scale & Screen Metrics

    private final class ScreenScaleStore: @unchecked Sendable {
        static let shared = ScreenScaleStore()
        private let lock = NSLock()
        private var scale: CGFloat = 0

        func get() -> CGFloat {
            lock.lock()
            let current = scale
            lock.unlock()
            return current
        }

        func set(_ newScale: CGFloat) {
            guard newScale > 0 else { return }
            lock.lock()
            scale = newScale
            lock.unlock()
        }
    }

    @objc public static func updateCachedScreenScale(_ scale: CGFloat) {
        ScreenScaleStore.shared.set(scale)
    }

    /// Resolves the effective display scale for a specific view, falling back to `textScreenScale`.
    @MainActor
    package static func resolvedDisplayScale(for view: UIView?) -> CGFloat {
        if let traitScale = view?.traitCollection.displayScale, traitScale > 0 {
            return traitScale
        }
        if let screenScale = view?.window?.screen.scale, screenScale > 0 {
            return screenScale
        }
        let fallback = TextUtilities.textScreenScale
        return fallback > 0 ? fallback : 1
    }

    @objc public static var textScreenScale: CGFloat {
        if Thread.isMainThread {
            let mainScale = MainActor.assumeIsolated { () -> CGFloat in
                let traitScale = UITraitCollection.current.displayScale
                if traitScale > 0 {
                    return traitScale
                }
                return TextUtilities.keyWindowForScene?.screen.scale ?? 0
            }
            if mainScale > 0 {
                ScreenScaleStore.shared.set(mainScale)
                return mainScale
            }
        }
        let cached = ScreenScaleStore.shared.get()
        return cached > 0 ? cached : 1
    }

    @MainActor
    @objc public static var textScreenSize: CGSize {
        let screenSize = TextUtilities.keyWindowForScene?.windowScene?.screen.bounds.size ?? CGSize(width: 375, height: 812)
        return CGSize(width: min(screenSize.height, screenSize.width), height: max(screenSize.height, screenSize.width))
    }

    // MARK: - Pixel Alignment Forwarding

    @objc(textCGFloatToPixel:)
    @inline(__always) public static func textCGFloat(toPixel value: CGFloat) -> CGFloat {
        return value * textScreenScale
    }

    @objc(textCGFloatFromPixel:)
    @inline(__always) public static func textCGFloat(fromPixel value: CGFloat) -> CGFloat {
        return value / textScreenScale
    }

    @objc(textCGFloatPixelFloor:)
    @inline(__always) public static func textCGFloat(pixelFloor value: CGFloat) -> CGFloat {
        return BSTextCoreUtilities.cgFloatPixelFloor(value, scale: textScreenScale)
    }

    @objc(textCGFloatPixelRound:)
    @inline(__always) public static func textCGFloat(pixelRound value: CGFloat) -> CGFloat {
        return BSTextCoreUtilities.cgFloatPixelRound(value, scale: textScreenScale)
    }

    @objc(textCGFloatPixelCeil:)
    @inline(__always) public static func textCGFloat(pixelCeil value: CGFloat) -> CGFloat {
        return BSTextCoreUtilities.cgFloatPixelCeil(value, scale: textScreenScale)
    }

    @objc(textCGFloatPixelHalf:)
    @inline(__always) public static func textCGFloat(pixelHalf value: CGFloat) -> CGFloat {
        return BSTextCoreUtilities.cgFloatPixelHalf(value, scale: textScreenScale)
    }

    @objc(TextCGPointPixelFloor:)
    @inline(__always) public static func TextCGPoint(pixelFloor point: CGPoint) -> CGPoint {
        return BSTextCoreUtilities.cgPointPixelFloor(point, scale: textScreenScale)
    }

    @objc(TextCGPointPixelRound:)
    @inline(__always) public static func TextCGPoint(pixelRound point: CGPoint) -> CGPoint {
        return BSTextCoreUtilities.cgPointPixelRound(point, scale: textScreenScale)
    }

    @objc(TextCGPointPixelCeil:)
    @inline(__always) public static func TextCGPoint(pixelCeil point: CGPoint) -> CGPoint {
        return BSTextCoreUtilities.cgPointPixelCeil(point, scale: textScreenScale)
    }

    @objc(TextCGPointPixelHalf:)
    @inline(__always) public static func TextCGPoint(pixelHalf point: CGPoint) -> CGPoint {
        return BSTextCoreUtilities.cgPointPixelHalf(point, scale: textScreenScale)
    }

    @objc(TextCGSizePixelFloor:)
    @inline(__always) public static func TextCGSize(pixelFloor size: CGSize) -> CGSize {
        return BSTextCoreUtilities.cgSizePixelFloor(size, scale: textScreenScale)
    }

    @objc(TextCGSizePixelRound:)
    @inline(__always) public static func TextCGSize(pixelRound size: CGSize) -> CGSize {
        return BSTextCoreUtilities.cgSizePixelRound(size, scale: textScreenScale)
    }

    @objc(TextCGSizePixelCeil:)
    @inline(__always) public static func TextCGSize(pixelCeil size: CGSize) -> CGSize {
        return BSTextCoreUtilities.cgSizePixelCeil(size, scale: textScreenScale)
    }

    @objc(TextCGSizePixelHalf:)
    @inline(__always) public static func TextCGSize(pixelHalf size: CGSize) -> CGSize {
        return BSTextCoreUtilities.cgSizePixelHalf(size, scale: textScreenScale)
    }

    @objc(textCGRectPixelFloor:)
    @inline(__always) public static func textCGRect(pixelFloor rect: CGRect) -> CGRect {
        return BSTextCoreUtilities.cgRectPixelFloor(rect, scale: textScreenScale)
    }

    @objc(textCGRectPixelRound:)
    @inline(__always) public static func textCGRect(pixelRound rect: CGRect) -> CGRect {
        return BSTextCoreUtilities.cgRectPixelRound(rect, scale: textScreenScale)
    }

    @objc(textCGRectPixelCeil:)
    @inline(__always) public static func textCGRect(pixelCeil rect: CGRect) -> CGRect {
        return BSTextCoreUtilities.cgRectPixelCeil(rect, scale: textScreenScale)
    }

    @objc(textCGRectPixelHalf:)
    @inline(__always) public static func textCGRect(pixelHalf rect: CGRect) -> CGRect {
        return BSTextCoreUtilities.cgRectPixelHalf(rect, scale: textScreenScale)
    }

    @objc(textCGRectGetCenter:)
    @inline(__always) public static func textCGRectGetCenter(_ rect: CGRect) -> CGPoint {
        return CGPoint(x: rect.midX, y: rect.midY)
    }

    @objc(textCGRectGetArea:)
    @inline(__always) public static func textCGRectGetArea(_ rect: CGRect) -> CGFloat {
        return BSTextCoreUtilities.rectArea(rect)
    }

    @objc(textCGPointGetDistanceToPoint:p2:)
    @inline(__always) public static func textCGPointGetDistance(to p1: CGPoint, p2: CGPoint) -> CGFloat {
        return BSTextCoreUtilities.distance(from: p1, to: p2)
    }

    @objc(textCGPointGetDistanceToRect:r:)
    @inline(__always) public static func textCGPointGetDistance(to p: CGPoint, r: CGRect) -> CGFloat {
        return BSTextCoreUtilities.distance(from: p, to: r)
    }

    @objc(textUIEdgeInsetPixelFloor:)
    @inline(__always) public static func textUIEdgeInset(pixelFloor insets: UIEdgeInsets) -> UIEdgeInsets {
        let scale = textScreenScale
        return UIEdgeInsets(
            top: BSTextCoreUtilities.cgFloatPixelFloor(insets.top, scale: scale),
            left: BSTextCoreUtilities.cgFloatPixelFloor(insets.left, scale: scale),
            bottom: BSTextCoreUtilities.cgFloatPixelFloor(insets.bottom, scale: scale),
            right: BSTextCoreUtilities.cgFloatPixelFloor(insets.right, scale: scale)
        )
    }

    @objc(textUIEdgeInsetPixelCeil:)
    @inline(__always) public static func textUIEdgeInset(pixelCeil insets: UIEdgeInsets) -> UIEdgeInsets {
        let scale = textScreenScale
        return UIEdgeInsets(
            top: BSTextCoreUtilities.cgFloatPixelCeil(insets.top, scale: scale),
            left: BSTextCoreUtilities.cgFloatPixelCeil(insets.left, scale: scale),
            bottom: BSTextCoreUtilities.cgFloatPixelCeil(insets.bottom, scale: scale),
            right: BSTextCoreUtilities.cgFloatPixelCeil(insets.right, scale: scale)
        )
    }

    // MARK: - UIFont Trait Helpers

    @objc(textFontWithBold:)
    @inline(__always) public static func textFont(withBold font: UIFont?) -> UIFont? {
        guard let font = font else { return nil }
        guard let descriptor = font.fontDescriptor.withSymbolicTraits(.traitBold) else { return nil }
        return UIFont(descriptor: descriptor, size: font.pointSize)
    }

    @objc(textFontWithItalic:)
    @inline(__always) public static func textFont(withItalic font: UIFont?) -> UIFont? {
        guard let font = font else { return nil }
        guard let descriptor = font.fontDescriptor.withSymbolicTraits(.traitItalic) else { return nil }
        return UIFont(descriptor: descriptor, size: font.pointSize)
    }

    @objc(textFontWithBoldItalic:)
    @inline(__always) public static func textFont(withBoldItalic font: UIFont?) -> UIFont? {
        guard let font = font else { return nil }
        guard let descriptor = font.fontDescriptor.withSymbolicTraits([.traitBold, .traitItalic]) else { return nil }
        return UIFont(descriptor: descriptor, size: font.pointSize)
    }

    // MARK: - Range Conversions

    @objc(textNSRangeFromCFRange:)
    @inline(__always) public static func textNSRange(from cfRange: CFRange) -> NSRange {
        return BSTextCoreUtilities.nsRange(from: cfRange)
    }

    @objc(textCFRangeFromNSRange:)
    @inline(__always) public static func textCFRange(from nsRange: NSRange) -> CFRange {
        return BSTextCoreUtilities.cfRange(from: nsRange)
    }
}
