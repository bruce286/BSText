//
//  BSTextCoreUtilities.swift
//  BSTextCore
//
//  Platform-independent math, CoreText, CoreGraphics, Unicode, and pixel-alignment utilities.
//

import Foundation
import CoreText
import CoreGraphics

/// Pure Foundation/CoreText/CoreGraphics utility helpers with explicit `displayScale` parameters.
public enum BSTextCoreUtilities {

    // MARK: - Line Break Helpers

    @inline(__always)
    public static func isLinebreakChar(_ c: unichar) -> Bool {
        switch c {
        case unichar(0x000D), unichar(0x2028), unichar(0x000A), unichar(0x2029):
            return true
        default:
            return false
        }
    }

    @inline(__always)
    public static func isLinebreakString(_ str: String?) -> Bool {
        guard let s = str as NSString?, s.length > 0, s.length <= 2 else {
            return false
        }
        if s.length == 1 {
            return isLinebreakChar(s.character(at: 0))
        }
        return s.character(at: 0) == 0x000D && s.character(at: 1) == 0x000A
    }

    @inline(__always)
    public static func linebreakTailLength(_ str: String?) -> Int {
        guard let s = str as NSString?, s.length > 0 else {
            return 0
        }
        if s.length == 1 {
            return isLinebreakChar(s.character(at: 0)) ? 1 : 0
        }
        let c2 = s.character(at: s.length - 1)
        if isLinebreakChar(c2) {
            let c1 = s.character(at: s.length - 2)
            return (c1 == 0x000D && c2 == 0x000A) ? 2 : 1
        }
        return 0
    }

    // MARK: - CoreText Emoji & Glyph Helpers

    @inline(__always)
    public static func ctFontIsEmoji(_ font: CTFont?) -> Bool {
        guard let f = font else { return false }
        let name = CTFontCopyPostScriptName(f)
        return CFEqual("AppleColorEmoji" as CFTypeRef, name)
    }

    @inline(__always)
    public static func cgFontIsEmoji(_ font: CGFont?) -> Bool {
        guard let n = font?.postScriptName else { return false }
        return CFEqual("AppleColorEmoji" as CFTypeRef, n)
    }

    @inline(__always)
    public static func ctFontContainsColorBitmapGlyphs(_ font: CTFont?) -> Bool {
        guard let f = font else { return false }
        return (CTFontGetSymbolicTraits(f).rawValue & CTFontSymbolicTraits.traitColorGlyphs.rawValue) != 0
    }

    @inline(__always)
    public static func cgGlyphIsBitmap(_ font: CTFont?, glyph: CGGlyph) -> Bool {
        guard ctFontContainsColorBitmapGlyphs(font), let f = font else {
            return false
        }
        return CTFontCreatePathForGlyph(f, glyph, nil) == nil
    }

    @inline(__always)
    public static func emojiAscent(forFontSize fontSize: CGFloat) -> CGFloat {
        if fontSize < 16 {
            return 1.25 * fontSize
        } else if fontSize <= 24 {
            return 0.5 * fontSize + 12
        } else {
            return fontSize
        }
    }

    @inline(__always)
    public static func emojiDescent(forFontSize fontSize: CGFloat) -> CGFloat {
        if fontSize < 16 {
            return 0.390625 * fontSize
        } else if fontSize <= 24 {
            return 0.15625 * fontSize + 3.75
        } else {
            return 0.3125 * fontSize
        }
    }

    @inline(__always)
    public static func emojiGlyphBoundingRect(forFontSize fontSize: CGFloat) -> CGRect {
        let h = emojiAscent(forFontSize: fontSize)
        let originY: CGFloat
        if fontSize < 16 {
            originY = -0.2525 * fontSize
        } else if fontSize <= 24 {
            originY = 0.1225 * fontSize - 6
        } else {
            originY = -0.1275 * fontSize
        }
        return CGRect(x: 0.75, y: originY, width: h, height: h)
    }

    // MARK: - Immutable Vertical Form Character Sets (zero nonisolated(unsafe))

    /// Characters that should rotate when laid out in vertical CJK form.
    public static let verticalFormRotateCharacterSet: CharacterSet = {
        var set = CharacterSet()
        func addRange(_ location: UInt32, _ length: UInt32) {
            if let start = UnicodeScalar(location), let end = UnicodeScalar(location + length - 1) {
                set.insert(charactersIn: start...end)
            }
        }
        func removeRange(_ location: UInt32, _ length: UInt32) {
            if let start = UnicodeScalar(location), let end = UnicodeScalar(location + length - 1) {
                set.remove(charactersIn: start...end)
            }
        }
        addRange(0x1100, 256)   // Hangul Jamo
        addRange(0x2460, 160)   // Enclosed Alphanumerics
        addRange(0x2600, 256)   // Miscellaneous Symbols
        addRange(0x2700, 192)   // Dingbats
        addRange(0x2E80, 128)   // CJK Radicals Supplement
        addRange(0x2F00, 224)   // Kangxi Radicals
        addRange(0x2FF0, 16)    // Ideographic Description Characters
        addRange(0x3000, 64)    // CJK Symbols and Punctuation
        removeRange(0x3008, 10)
        removeRange(0x3014, 12)
        addRange(0x3040, 96)    // Hiragana
        addRange(0x30A0, 96)    // Katakana
        addRange(0x3100, 48)    // Bopomofo
        addRange(0x3130, 96)    // Hangul Compatibility Jamo
        addRange(0x3190, 16)    // Kanbun
        addRange(0x31A0, 32)    // Bopomofo Extended
        addRange(0x31C0, 48)    // CJK Strokes
        addRange(0x31F0, 16)    // Katakana Phonetic Extensions
        addRange(0x3200, 256)   // Enclosed CJK Letters and Months
        addRange(0x3300, 256)   // CJK Compatibility
        addRange(0x3400, 2582)  // CJK Unified Ideographs Extension A
        addRange(0x4E00, 20941) // CJK Unified Ideographs
        addRange(0xAC00, 11172) // Hangul Syllables
        addRange(0xD7B0, 80)    // Hangul Jamo Extended-B
        set.insert(charactersIn: "\u{F8FF}")
        addRange(0xF900, 512)   // CJK Compatibility Ideographs
        addRange(0xFE10, 16)    // Vertical Forms
        addRange(0xFF00, 240)   // Halfwidth and Fullwidth Forms
        addRange(0x1F200, 256)  // Enclosed Ideographic Supplement
        addRange(0x1F300, 768)  // Misc Symbols & Pictographs
        addRange(0x1F600, 80)   // Emoticons
        addRange(0x1F680, 128)  // Transport and Map Symbols
        return set
    }()

    /// Punctuation characters that should both rotate and shift in vertical CJK form.
    public static let verticalFormRotateAndMoveCharacterSet: CharacterSet = {
        return CharacterSet(charactersIn: "，。、．")
    }()

    // MARK: - Math & Affine Transform Helpers

    @inline(__always)
    public static func clamp(_ x: CGFloat, low: CGFloat, high: CGFloat) -> CGFloat {
        return x > high ? high : (x < low ? low : x)
    }

    @inline(__always)
    public static func radians(fromDegrees degrees: CGFloat) -> CGFloat {
        return degrees * .pi / 180
    }

    @inline(__always)
    public static func degrees(fromRadians radians: CGFloat) -> CGFloat {
        return radians * 180 / .pi
    }

    @inline(__always)
    public static func rotation(of transform: CGAffineTransform) -> CGFloat {
        return atan2(transform.b, transform.a)
    }

    @inline(__always)
    public static func scaleX(of transform: CGAffineTransform) -> CGFloat {
        return sqrt(transform.a * transform.a + transform.c * transform.c)
    }

    @inline(__always)
    public static func scaleY(of transform: CGAffineTransform) -> CGFloat {
        return sqrt(transform.b * transform.b + transform.d * transform.d)
    }

    @inline(__always)
    public static func makeSkew(x: CGFloat, y: CGFloat) -> CGAffineTransform {
        var transform = CGAffineTransform.identity
        transform.c = -x
        transform.b = y
        return transform
    }

    /// Pure Swift Gauss-Jordan matrix inversion with partial pivoting (row-major n×n).
    /// Returns `0` on success, `-1` if singular or non-square.
    package static func matrixInvert(_ matrix: inout [Double]) -> Int {
        let count = matrix.count
        let n = Int(sqrt(Double(count)))
        guard n > 0, n * n == count else {
            return -1
        }
        var aug = [Double](repeating: 0, count: n * n * 2)
        let stride = n * 2
        for r in 0..<n {
            for c in 0..<n {
                aug[r * stride + c] = matrix[r * n + c]
            }
            aug[r * stride + n + r] = 1.0
        }
        for col in 0..<n {
            var pivotRow = col
            var maxAbs = abs(aug[col * stride + col])
            if col + 1 < n {
                for r in (col + 1)..<n {
                    let v = abs(aug[r * stride + col])
                    if v > maxAbs {
                        maxAbs = v
                        pivotRow = r
                    }
                }
            }
            if maxAbs < 1e-12 {
                return -1
            }
            if pivotRow != col {
                for c in col..<stride {
                    aug.swapAt(col * stride + c, pivotRow * stride + c)
                }
            }
            let pivot = aug[col * stride + col]
            for c in col..<stride {
                aug[col * stride + c] /= pivot
            }
            for r in 0..<n where r != col {
                let factor = aug[r * stride + col]
                if factor != 0 {
                    for c in col..<stride {
                        aug[r * stride + c] -= factor * aug[col * stride + c]
                    }
                }
            }
        }
        for r in 0..<n {
            for c in 0..<n {
                matrix[r * n + c] = aug[r * stride + n + c]
            }
        }
        return 0
    }

    /// Computes the `CGAffineTransform` mapping 3 points `before` to 3 points `after`.
    /// Returns `.identity` if fewer than 3 points are supplied or the points are collinear.
    public static func affineTransform(from before: [CGPoint], to after: [CGPoint]) -> CGAffineTransform {
        guard before.count >= 3, after.count >= 3 else {
            return .identity
        }
        let p1 = before[0], p2 = before[1], p3 = before[2]
        let q1 = after[0], q2 = after[1], q3 = after[2]

        var A = [Double](repeating: 0, count: 36)
        A[0] = Double(p1.x); A[1] = Double(p1.y); A[4] = 1
        A[8] = Double(p1.x); A[9] = Double(p1.y); A[11] = 1
        A[12] = Double(p2.x); A[13] = Double(p2.y); A[16] = 1
        A[20] = Double(p2.x); A[21] = Double(p2.y); A[23] = 1
        A[24] = Double(p3.x); A[25] = Double(p3.y); A[28] = 1
        A[32] = Double(p3.x); A[33] = Double(p3.y); A[35] = 1

        guard matrixInvert(&A) == 0 else {
            return .identity
        }
        let B: [Double] = [Double(q1.x), Double(q1.y), Double(q2.x), Double(q2.y), Double(q3.x), Double(q3.y)]
        var M = [Double](repeating: 0, count: 6)
        for r in 0..<6 {
            let base = r * 6
            M[r] = A[base] * B[0] + A[base + 1] * B[1] + A[base + 2] * B[2]
                + A[base + 3] * B[3] + A[base + 4] * B[4] + A[base + 5] * B[5]
        }
        return CGAffineTransform(
            a: CGFloat(M[0]),
            b: CGFloat(M[2]),
            c: CGFloat(M[1]),
            d: CGFloat(M[3]),
            tx: CGFloat(M[4]),
            ty: CGFloat(M[5])
        )
    }

    // MARK: - Geometry & Content Fitting

    public static func rectFit(rect: CGRect, size: CGSize, mode: BSTextContentFitMode) -> CGRect {
        var result = rect.standardized
        var s = CGSize(width: abs(size.width), height: abs(size.height))
        let center = CGPoint(x: result.midX, y: result.midY)

        switch mode {
        case .scaleAspectFit, .scaleAspectFill:
            if result.size.width < 0.01 || result.size.height < 0.01 || s.width < 0.01 || s.height < 0.01 {
                result.origin = center
                result.size = .zero
            } else {
                let scale: CGFloat
                if mode == .scaleAspectFit {
                    scale = (s.width / s.height < result.size.width / result.size.height)
                        ? (result.size.height / s.height)
                        : (result.size.width / s.width)
                } else {
                    scale = (s.width / s.height < result.size.width / result.size.height)
                        ? (result.size.width / s.width)
                        : (result.size.height / s.height)
                }
                s.width *= scale
                s.height *= scale
                result.size = s
                result.origin = CGPoint(x: center.x - s.width * 0.5, y: center.y - s.height * 0.5)
            }
        case .center:
            result.size = s
            result.origin = CGPoint(x: center.x - s.width * 0.5, y: center.y - s.height * 0.5)
        case .top:
            result.origin.x = center.x - s.width * 0.5
            result.size = s
        case .bottom:
            result.origin.x = center.x - s.width * 0.5
            result.origin.y += result.size.height - s.height
            result.size = s
        case .left:
            result.origin.y = center.y - s.height * 0.5
            result.size = s
        case .right:
            result.origin.y = center.y - s.height * 0.5
            result.origin.x += result.size.width - s.width
            result.size = s
        case .topLeft:
            result.size = s
        case .topRight:
            result.origin.x += result.size.width - s.width
            result.size = s
        case .bottomLeft:
            result.origin.y += result.size.height - s.height
            result.size = s
        case .bottomRight:
            result.origin.x += result.size.width - s.width
            result.origin.y += result.size.height - s.height
            result.size = s
        case .scaleToFill, .redraw:
            return rect
        }
        return result
    }

    @inline(__always)
    public static func rectArea(_ rect: CGRect) -> CGFloat {
        if rect.isNull { return 0 }
        let r = rect.standardized
        return r.size.width * r.size.height
    }

    @inline(__always)
    public static func distance(from p1: CGPoint, to p2: CGPoint) -> CGFloat {
        return sqrt((p1.x - p2.x) * (p1.x - p2.x) + (p1.y - p2.y) * (p1.y - p2.y))
    }

    @inline(__always)
    public static func distance(from p: CGPoint, to rect: CGRect) -> CGFloat {
        let r = rect.standardized
        if r.contains(p) { return 0 }
        let distV: CGFloat = (r.minY <= p.y && p.y <= r.maxY) ? 0 : (p.y < r.minY ? r.minY - p.y : p.y - r.maxY)
        let distH: CGFloat = (r.minX <= p.x && p.x <= r.maxX) ? 0 : (p.x < r.minX ? r.minX - p.x : p.x - r.maxX)
        return max(distV, distH)
    }

    // MARK: - Explicit-Scale Pixel Alignment

    @inline(__always)
    private static func safeScale(_ scale: CGFloat) -> CGFloat {
        return scale > 0 && scale.isFinite ? scale : 1
    }

    @inline(__always)
    public static func cgFloatPixelFloor(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        let s = safeScale(scale)
        return floor(value * s) / s
    }

    @inline(__always)
    public static func cgFloatPixelRound(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        let s = Double(safeScale(scale))
        return CGFloat(round(Double(value) * s) / s)
    }

    @inline(__always)
    public static func cgFloatPixelCeil(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        let s = safeScale(scale)
        return ceil(value * s) / s
    }

    @inline(__always)
    public static func cgFloatPixelHalf(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        let s = safeScale(scale)
        return (floor(value * s) + 0.5) / s
    }

    @inline(__always)
    public static func cgPointPixelFloor(_ point: CGPoint, scale: CGFloat) -> CGPoint {
        return CGPoint(x: cgFloatPixelFloor(point.x, scale: scale), y: cgFloatPixelFloor(point.y, scale: scale))
    }

    @inline(__always)
    public static func cgPointPixelRound(_ point: CGPoint, scale: CGFloat) -> CGPoint {
        return CGPoint(x: cgFloatPixelRound(point.x, scale: scale), y: cgFloatPixelRound(point.y, scale: scale))
    }

    @inline(__always)
    public static func cgPointPixelCeil(_ point: CGPoint, scale: CGFloat) -> CGPoint {
        return CGPoint(x: cgFloatPixelCeil(point.x, scale: scale), y: cgFloatPixelCeil(point.y, scale: scale))
    }

    @inline(__always)
    public static func cgPointPixelHalf(_ point: CGPoint, scale: CGFloat) -> CGPoint {
        return CGPoint(x: cgFloatPixelHalf(point.x, scale: scale), y: cgFloatPixelHalf(point.y, scale: scale))
    }

    @inline(__always)
    public static func cgSizePixelFloor(_ size: CGSize, scale: CGFloat) -> CGSize {
        return CGSize(width: cgFloatPixelFloor(size.width, scale: scale), height: cgFloatPixelFloor(size.height, scale: scale))
    }

    @inline(__always)
    public static func cgSizePixelRound(_ size: CGSize, scale: CGFloat) -> CGSize {
        return CGSize(width: cgFloatPixelRound(size.width, scale: scale), height: cgFloatPixelRound(size.height, scale: scale))
    }

    @inline(__always)
    public static func cgSizePixelCeil(_ size: CGSize, scale: CGFloat) -> CGSize {
        return CGSize(width: cgFloatPixelCeil(size.width, scale: scale), height: cgFloatPixelCeil(size.height, scale: scale))
    }

    @inline(__always)
    public static func cgSizePixelHalf(_ size: CGSize, scale: CGFloat) -> CGSize {
        return CGSize(width: cgFloatPixelHalf(size.width, scale: scale), height: cgFloatPixelHalf(size.height, scale: scale))
    }

    @inline(__always)
    public static func cgRectPixelFloor(_ rect: CGRect, scale: CGFloat) -> CGRect {
        let origin = cgPointPixelCeil(rect.origin, scale: scale)
        let corner = cgPointPixelFloor(CGPoint(x: rect.origin.x + rect.size.width, y: rect.origin.y + rect.size.height), scale: scale)
        return CGRect(x: origin.x, y: origin.y, width: max(0, corner.x - origin.x), height: max(0, corner.y - origin.y))
    }

    @inline(__always)
    public static func cgRectPixelRound(_ rect: CGRect, scale: CGFloat) -> CGRect {
        let origin = cgPointPixelRound(rect.origin, scale: scale)
        let corner = cgPointPixelRound(CGPoint(x: rect.origin.x + rect.size.width, y: rect.origin.y + rect.size.height), scale: scale)
        return CGRect(x: origin.x, y: origin.y, width: corner.x - origin.x, height: corner.y - origin.y)
    }

    @inline(__always)
    public static func cgRectPixelCeil(_ rect: CGRect, scale: CGFloat) -> CGRect {
        let origin = cgPointPixelFloor(rect.origin, scale: scale)
        let corner = cgPointPixelCeil(CGPoint(x: rect.origin.x + rect.size.width, y: rect.origin.y + rect.size.height), scale: scale)
        return CGRect(x: origin.x, y: origin.y, width: corner.x - origin.x, height: corner.y - origin.y)
    }

    @inline(__always)
    public static func cgRectPixelHalf(_ rect: CGRect, scale: CGFloat) -> CGRect {
        let origin = cgPointPixelHalf(rect.origin, scale: scale)
        let corner = cgPointPixelHalf(CGPoint(x: rect.origin.x + rect.size.width, y: rect.origin.y + rect.size.height), scale: scale)
        return CGRect(x: origin.x, y: origin.y, width: corner.x - origin.x, height: corner.y - origin.y)
    }

    // MARK: - Range Conversions

    @inline(__always)
    public static func nsRange(from cfRange: CFRange) -> NSRange {
        return NSRange(location: cfRange.location, length: cfRange.length)
    }

    @inline(__always)
    public static func cfRange(from nsRange: NSRange) -> CFRange {
        return CFRangeMake(nsRange.location, nsRange.length)
    }
}
