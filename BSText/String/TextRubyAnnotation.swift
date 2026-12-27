//
//  TextRubyAnnotation.swift
//  BSText
//
//  Created by BlueSky on 2018/10/24.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import UIKit
import CoreText

/**
 Wrapper for CTRubyAnnotationRef.
 
 Example:
 
 TextRubyAnnotation *ruby = [TextRubyAnnotation new];
 ruby.textBefore = @"zhù yīn";
 CTRubyAnnotationRef ctRuby = ruby.ctRubyAnnotation;
 
 */
public class TextRubyAnnotation: NSObject, NSCopying, NSCoding, NSSecureCoding, @unchecked Sendable {
    
    /// Specifies how the ruby text and the base text should be aligned relative to each other.
    @objc public var alignment = CTRubyAlignment.auto
    
    /// Specifies how the ruby text can overhang adjacent characters.
    @objc public var overhang = CTRubyOverhang.auto
    
    /// Specifies the size of the annotation text as a percent of the size of the base text.
    @objc public var sizeFactor: CGFloat = 0.5
    
    /// The ruby text is positioned before the base text;
    /// i.e. above horizontal text and to the right of vertical text.
    @objc public var textBefore: String?
    
    /// The ruby text is positioned after the base text;
    /// i.e. below horizontal text and to the left of vertical text.
    @objc public var textAfter: String?
    
    /// The ruby text is positioned to the right of the base text whether it is horizontal or vertical.
    /// This is the way that Bopomofo annotations are attached to Chinese text in Taiwan.
    @objc public var textInterCharacter: String?
    
    /// The ruby text follows the base text with no special styling.
    @objc public var textInline: String?
    
    public override init() {
        super.init()
    }
    
    /**
     Create a ruby object from CTRuby object.
     
     @param ctRuby  A CTRuby object.
     
     @return A ruby object, or nil when an error occurs.
     */
    @objc(rubyWithCTRubyRef:)
    public class func ruby(with ctRuby: CTRubyAnnotation) -> TextRubyAnnotation {
        
        let one = TextRubyAnnotation()
        
        one.alignment = CTRubyAnnotationGetAlignment(ctRuby)
        one.overhang = CTRubyAnnotationGetOverhang(ctRuby)
        one.sizeFactor = CTRubyAnnotationGetSizeFactor(ctRuby)
        one.textBefore = (CTRubyAnnotationGetTextForPosition(ctRuby, CTRubyPosition.before)) as String?
        one.textAfter = (CTRubyAnnotationGetTextForPosition(ctRuby, CTRubyPosition.after)) as String?
        one.textInterCharacter = (CTRubyAnnotationGetTextForPosition(ctRuby, CTRubyPosition.interCharacter)) as String?
        one.textInline = (CTRubyAnnotationGetTextForPosition(ctRuby, CTRubyPosition.inline)) as String?
        
        return one
    }
    
    
    /**
     Create a CTRuby object from the instance.
     
     @return A new CTRuby object, or NULL when an error occurs.
     The returned value should be release after used.
     */
    @objc public func ctRubyAnnotation() -> CTRubyAnnotation? {
        let beforeCF = textBefore.map { $0 as CFString }
        let afterCF = textAfter.map { $0 as CFString }
        let interCF = textInterCharacter.map { $0 as CFString }
        let inlineCF = textInline.map { $0 as CFString }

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
                CTRubyAnnotationCreate(alignment, overhang, sizeFactor, buf.baseAddress!)
            }
        }
    }
    
    // MARK: - NSCopying
    @objc public func copy(with zone: NSZone? = nil) -> Any {
        let one = TextRubyAnnotation()
        one.alignment = alignment
        one.overhang = overhang
        one.sizeFactor = sizeFactor
        one.textBefore = textBefore
        one.textAfter = textAfter
        one.textInterCharacter = textInterCharacter
        one.textInline = textInline
        return one
    }
    
    // MARK: - NSCoding
    @objc public func encode(with aCoder: NSCoder) {
        aCoder.encode(Int32(alignment.rawValue), forKey: "alignment")
        aCoder.encode(Int32(overhang.rawValue), forKey: "overhang")
        aCoder.encode(Float(sizeFactor), forKey: "sizeFactor")
        aCoder.encode(textBefore, forKey: "textBefore")
        aCoder.encode(textAfter, forKey: "textAfter")
        aCoder.encode(textInterCharacter, forKey: "textInterCharacter")
        aCoder.encode(textInline, forKey: "textInline")
    }
    
    @objc required convenience public init?(coder aDecoder: NSCoder) {
        self.init()
        alignment = CTRubyAlignment(rawValue: UInt8(truncatingIfNeeded: aDecoder.decodeInt32(forKey: "alignment"))) ?? .auto
        overhang = CTRubyOverhang(rawValue: UInt8(truncatingIfNeeded: aDecoder.decodeInt32(forKey: "overhang"))) ?? .auto
        sizeFactor = CGFloat(aDecoder.decodeFloat(forKey: "sizeFactor"))
        textBefore = aDecoder.decodeObject(of: NSString.self, forKey: "textBefore") as String?
        textAfter = aDecoder.decodeObject(of: NSString.self, forKey: "textAfter") as String?
        textInterCharacter = aDecoder.decodeObject(of: NSString.self, forKey: "textInterCharacter") as String?
        textInline = aDecoder.decodeObject(of: NSString.self, forKey: "textInline") as String?
    }
    
    // MARK: - NSSecureCoding
    @objc public static var supportsSecureCoding: Bool {
        return true
    }
}
