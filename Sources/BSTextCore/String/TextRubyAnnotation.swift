//
//  TextRubyAnnotation.swift
//  BSTextCore
//
//  Wrapper for CTRubyAnnotationRef (zero UIKit dependency).
//

import Foundation
import CoreText
import os

/**
 Wrapper for CTRubyAnnotationRef.
 */
public final class TextRubyAnnotation: NSObject, NSCopying, NSCoding, NSSecureCoding, Sendable {
    private struct State {
        var alignment = CTRubyAlignment.auto
        var overhang = CTRubyOverhang.auto
        var sizeFactor: CGFloat = 0.5
        var textBefore: String?
        var textAfter: String?
        var textInterCharacter: String?
        var textInline: String?
    }

    private let _state: OSAllocatedUnfairLock<State>

    /// Specifies how the ruby text and the base text should be aligned relative to each other.
    @objc public var alignment: CTRubyAlignment {
        get { _state.withLockUnchecked { $0.alignment } }
        set { _state.withLockUnchecked { $0.alignment = newValue } }
    }

    /// Specifies how the ruby text can overhang adjacent characters.
    @objc public var overhang: CTRubyOverhang {
        get { _state.withLockUnchecked { $0.overhang } }
        set { _state.withLockUnchecked { $0.overhang = newValue } }
    }

    /// Specifies the size of the annotation text as a percent of the size of the base text.
    @objc public var sizeFactor: CGFloat {
        get { _state.withLockUnchecked { $0.sizeFactor } }
        set { _state.withLockUnchecked { $0.sizeFactor = newValue } }
    }

    /// Ruby text positioned before the base text (above horizontal / right of vertical).
    @objc public var textBefore: String? {
        get { _state.withLockUnchecked { $0.textBefore } }
        set { _state.withLockUnchecked { $0.textBefore = newValue } }
    }

    /// Ruby text positioned after the base text (below horizontal / left of vertical).
    @objc public var textAfter: String? {
        get { _state.withLockUnchecked { $0.textAfter } }
        set { _state.withLockUnchecked { $0.textAfter = newValue } }
    }

    /// Ruby text positioned to the right of the base text (e.g. Bopomofo).
    @objc public var textInterCharacter: String? {
        get { _state.withLockUnchecked { $0.textInterCharacter } }
        set { _state.withLockUnchecked { $0.textInterCharacter = newValue } }
    }

    /// Ruby text following the base text inline with no special styling.
    @objc public var textInline: String? {
        get { _state.withLockUnchecked { $0.textInline } }
        set { _state.withLockUnchecked { $0.textInline = newValue } }
    }

    public override init() {
        self._state = OSAllocatedUnfairLock(uncheckedState: State())
        super.init()
    }

    /// Creates a ruby annotation model from a `CTRubyAnnotation`.
    @objc(rubyWithCTRubyRef:)
    public class func ruby(with ctRuby: CTRubyAnnotation) -> TextRubyAnnotation {
        let one = TextRubyAnnotation()
        one._state.withLockUnchecked { state in
            state.alignment = CTRubyAnnotationGetAlignment(ctRuby)
            state.overhang = CTRubyAnnotationGetOverhang(ctRuby)
            state.sizeFactor = CTRubyAnnotationGetSizeFactor(ctRuby)
            state.textBefore = CTRubyAnnotationGetTextForPosition(ctRuby, .before) as String?
            state.textAfter = CTRubyAnnotationGetTextForPosition(ctRuby, .after) as String?
            state.textInterCharacter = CTRubyAnnotationGetTextForPosition(ctRuby, .interCharacter) as String?
            state.textInline = CTRubyAnnotationGetTextForPosition(ctRuby, .inline) as String?
        }
        return one
    }

    /// Creates a new `CTRubyAnnotation` instance from this model.
    @objc public func ctRubyAnnotation() -> CTRubyAnnotation? {
        let snap = _state.withLockUnchecked { $0 }
        let beforeCF = snap.textBefore.map { $0 as CFString }
        let afterCF = snap.textAfter.map { $0 as CFString }
        let interCF = snap.textInterCharacter.map { $0 as CFString }
        let inlineCF = snap.textInline.map { $0 as CFString }

        var textArray: [Unmanaged<CFString>?] = Array(repeating: nil, count: Int(CTRubyPosition.count.rawValue))
        if let s = beforeCF {
            textArray[Int(CTRubyPosition.before.rawValue)] = Unmanaged.passUnretained(s)
        }
        if let s = afterCF {
            textArray[Int(CTRubyPosition.after.rawValue)] = Unmanaged.passUnretained(s)
        }
        if let s = interCF {
            textArray[Int(CTRubyPosition.interCharacter.rawValue)] = Unmanaged.passUnretained(s)
        }
        if let s = inlineCF {
            textArray[Int(CTRubyPosition.inline.rawValue)] = Unmanaged.passUnretained(s)
        }

        return withExtendedLifetime((beforeCF, afterCF, interCF, inlineCF)) {
            textArray.withUnsafeMutableBufferPointer { buf in
                CTRubyAnnotationCreate(snap.alignment, snap.overhang, snap.sizeFactor, buf.baseAddress!)
            }
        }
    }

    // MARK: - NSCopying
    @objc public func copy(with zone: NSZone? = nil) -> Any {
        let snap = _state.withLockUnchecked { $0 }
        let one = TextRubyAnnotation()
        one._state.withLockUnchecked { $0 = snap }
        return one
    }

    // MARK: - NSCoding
    @objc public func encode(with aCoder: NSCoder) {
        let snap = _state.withLockUnchecked { $0 }
        aCoder.encode(Int32(snap.alignment.rawValue), forKey: "alignment")
        aCoder.encode(Int32(snap.overhang.rawValue), forKey: "overhang")
        aCoder.encode(Float(snap.sizeFactor), forKey: "sizeFactor")
        aCoder.encode(snap.textBefore, forKey: "textBefore")
        aCoder.encode(snap.textAfter, forKey: "textAfter")
        aCoder.encode(snap.textInterCharacter, forKey: "textInterCharacter")
        aCoder.encode(snap.textInline, forKey: "textInline")
    }

    @objc required public init?(coder aDecoder: NSCoder) {
        let initial = State(
            alignment: CTRubyAlignment(rawValue: UInt8(truncatingIfNeeded: aDecoder.decodeInt32(forKey: "alignment"))) ?? .auto,
            overhang: CTRubyOverhang(rawValue: UInt8(truncatingIfNeeded: aDecoder.decodeInt32(forKey: "overhang"))) ?? .auto,
            sizeFactor: CGFloat(aDecoder.decodeFloat(forKey: "sizeFactor")),
            textBefore: aDecoder.decodeObject(of: NSString.self, forKey: "textBefore") as String?,
            textAfter: aDecoder.decodeObject(of: NSString.self, forKey: "textAfter") as String?,
            textInterCharacter: aDecoder.decodeObject(of: NSString.self, forKey: "textInterCharacter") as String?,
            textInline: aDecoder.decodeObject(of: NSString.self, forKey: "textInline") as String?
        )
        self._state = OSAllocatedUnfairLock(uncheckedState: initial)
        super.init()
    }

    // MARK: - NSSecureCoding
    @objc public static var supportsSecureCoding: Bool {
        return true
    }
}
