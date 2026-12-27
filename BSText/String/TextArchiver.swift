//
//  TextArchiver.swift
//  BSText
//
//  Created by BlueSky on 2018/10/25.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import UIKit
import CoreImage

/**
 A subclass of `NSKeyedArchiver` which implements `NSKeyedArchiverDelegate` protocol.
 
 The archiver can encode objects containing
 `CGColor` / `CGImage` / `CTRunDelegate` / `CTRubyAnnotation` (such as `NSAttributedString`).
 */
public class TextArchiver: NSKeyedArchiver, NSKeyedArchiverDelegate {
    
    override public class func archivedData(withRootObject rootObject: Any) -> Data {
        let archiver = TextArchiver(requiringSecureCoding: false)
        archiver.encodeRootObject(rootObject)
        return archiver.encodedData
    }
    
    override public class func archiveRootObject(_ rootObject: Any, toFile path: String) -> Bool {
        let data = self.archivedData(withRootObject: rootObject)
        do {
            try data.write(to: URL(fileURLWithPath: path), options: .atomicWrite)
            return true
        } catch {
            return false
        }
    }
    
    @available(iOS, introduced: 10.0, deprecated: 12.0, message: "Use init(requiringSecureCoding:) instead")
    private override init() {
        super.init()
        delegate = self
    }
    
    private override init(requiringSecureCoding requiresSecureCoding: Bool) {
        super.init(requiringSecureCoding: requiresSecureCoding)
        delegate = self
    }
    
    // MARK: - NSKeyedArchiverDelegate
    public func archiver(_ archiver: NSKeyedArchiver, willEncode object: Any) -> Any? {
        let typeID = CFGetTypeID(object as CFTypeRef)
        
        if typeID == CTRunDelegateGetTypeID() {
            let runDelegate = object as! CTRunDelegate
            let ref = CTRunDelegateGetRefCon(runDelegate)
            return ref.load(as: TextRunDelegate.self)
        } else if typeID == CTRubyAnnotationGetTypeID() {
            let ctRuby = object as! CTRubyAnnotation
            return TextRubyAnnotation.ruby(with: ctRuby)
        } else if typeID == CGColor.typeID {
            return BSCGColor(cgColor: (object as! CGColor))
        } else if typeID == CGImage.typeID {
            return BSCGImage(cgImage: (object as! CGImage))
        }
        
        return object
    }
}

/**
 A subclass of `NSKeyedUnarchiver` which implements `NSKeyedUnarchiverDelegate`
 protocol. The unarchiver can decode data encoded by `TextArchiver` or `NSKeyedArchiver`,
 including legacy private mangled wrapper class names.
 */
public class TextUnarchiver: NSKeyedUnarchiver, NSKeyedUnarchiverDelegate {
    
    override public class func unarchiveObject(with data: Data) -> Any? {
        guard !data.isEmpty else { return nil }
        guard let unarchiver = try? TextUnarchiver(forReadingFrom: data) else {
            return nil
        }
        unarchiver.requiresSecureCoding = false
        defer {
            unarchiver.finishDecoding()
        }
        if unarchiver.containsValue(forKey: NSKeyedArchiveRootObjectKey) {
            return unarchiver.decodeObject(forKey: NSKeyedArchiveRootObjectKey)
        }
        return unarchiver.decodeObject()
    }
    
    override public class func unarchiveObject(withFile path: String) -> Any? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return nil
        }
        return self.unarchiveObject(with: data)
    }
    
    override private init(forReadingFrom data: Data) throws {
        try super.init(forReadingFrom: data)
        delegate = self
        registerLegacyClassAliases()
    }
    
    private func registerLegacyClassAliases() {
        setClass(BSCGColor.self, forClassName: "_TtC6BSTextP33_C72E39273DDC44DAA5EC7067D26023719BSCGColor")
        setClass(BSCGColor.self, forClassName: "BSText.BSCGColor")
        setClass(BSCGColor.self, forClassName: "YYCGColor")
        
        setClass(BSCGImage.self, forClassName: "_TtC6BSTextP33_C72E39273DDC44DAA5EC7067D26023719BSCGImage")
        setClass(BSCGImage.self, forClassName: "BSText.BSCGImage")
        setClass(BSCGImage.self, forClassName: "YYCGImage")
    }
    
    /// Balances Foundation's `unarchiver:didDecodeObject:` Objective-C ownership contract
    /// (`NS_RELEASES_ARGUMENT` on `object`, `NS_RETURNS_RETAINED` on the return value).
    /// Swift's `@objc` delegate thunk omits both annotations (leaving `object` unconsumed and
    /// returning via `objc_autoreleaseReturnValue`), which cancels out when returning `object`
    /// unchanged, but leaks `object` (+1) and under-retains the replacement (-1) whenever a
    /// different object (e.g. `CTRunDelegate`, `CTRubyAnnotation`, `CGColor`, `CGImage`) is substituted.
    private func substituteDecodedObject(_ original: AnyObject, with replacement: AnyObject?) -> Any? {
        Unmanaged.passUnretained(original).release()
        guard let replacement = replacement else {
            return nil
        }
        _ = Unmanaged.passRetained(replacement)
        return replacement
    }
    
    // MARK: - NSKeyedUnarchiverDelegate
    public func unarchiver(_ unarchiver: NSKeyedUnarchiver, didDecode object: Any?) -> Any? {
        guard let obj = object else {
            return nil
        }
        
        if let runDelegate = obj as? TextRunDelegate {
            return substituteDecodedObject(runDelegate, with: runDelegate.ctRunDelegate)
        } else if let ruby = obj as? TextRubyAnnotation {
            return substituteDecodedObject(ruby, with: ruby.ctRubyAnnotation())
        } else if let color = obj as? BSCGColor {
            return substituteDecodedObject(color, with: color.cgColor)
        } else if let image = obj as? BSCGImage {
            return substituteDecodedObject(image, with: image.cgImage)
        }
        
        return object
    }
}

/**
 A wrapper for `CGColor` with a stable Objective-C archive class name.
 */
@objc(BSTextArchivedCGColor)
fileprivate final class BSCGColor: NSObject, NSCopying, NSCoding, NSSecureCoding {
    
    var cgColor: CGColor?
    
    override init() {
        super.init()
    }
    
    convenience init(cgColor: CGColor?) {
        self.init()
        self.cgColor = cgColor
    }
    
    // MARK: - NSCopying
    func copy(with zone: NSZone? = nil) -> Any {
        return BSCGColor(cgColor: cgColor)
    }
    
    // MARK: - NSCoding
    func encode(with aCoder: NSCoder) {
        let color = cgColor.map { UIColor(cgColor: $0) }
        aCoder.encode(color, forKey: "color")
    }
    
    required init?(coder aDecoder: NSCoder) {
        super.init()
        let color = aDecoder.decodeObject(forKey: "color") as? UIColor
        self.cgColor = color?.cgColor
    }
    
    // MARK: - NSSecureCoding
    static var supportsSecureCoding: Bool {
        return true
    }
}

/**
 A wrapper for `CGImage` with a stable Objective-C archive class name.
 */
@objc(BSTextArchivedCGImage)
fileprivate final class BSCGImage: NSObject, NSCoding, NSCopying, NSSecureCoding {
    
    var cgImage: CGImage?
    
    override init() {
        super.init()
    }
    
    convenience init(cgImage: CGImage?) {
        self.init()
        self.cgImage = cgImage
    }
    
    // MARK: - NSCopying
    func copy(with zone: NSZone? = nil) -> Any {
        return BSCGImage(cgImage: cgImage)
    }
    
    // MARK: - NSCoding
    func encode(with aCoder: NSCoder) {
        let image = cgImage.map { UIImage(cgImage: $0) }
        aCoder.encode(image, forKey: "image")
    }
    
    required init?(coder aDecoder: NSCoder) {
        super.init()
        let image = aDecoder.decodeObject(forKey: "image") as? UIImage
        self.cgImage = image?.cgImage
    }
    
    // MARK: - NSSecureCoding
    static var supportsSecureCoding: Bool {
        return true
    }
}
