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
public class TextUnarchiver: NSKeyedUnarchiver {
    
    override public class func unarchiveObject(with data: Data) -> Any? {
        guard !data.isEmpty else { return nil }
        guard let unarchiver = try? TextUnarchiver(forReadingFrom: data) else {
            return nil
        }
        unarchiver.requiresSecureCoding = false
        defer {
            unarchiver.finishDecoding()
        }
        let decoded: Any?
        if unarchiver.containsValue(forKey: NSKeyedArchiveRootObjectKey) {
            decoded = unarchiver.decodeObject(forKey: NSKeyedArchiveRootObjectKey)
        } else {
            decoded = unarchiver.decodeObject()
        }
        return decoded.map { restoreCoreFoundationObjects(in: $0) }
    }
    
    override public class func unarchiveObject(withFile path: String) -> Any? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return nil
        }
        return self.unarchiveObject(with: data)
    }
    
    override private init(forReadingFrom data: Data) throws {
        try super.init(forReadingFrom: data)
        registerLegacyClassAliases()
    }
    
    private func registerLegacyClassAliases() {
        setClass(BSCGColor.self, forClassName: "_TtC6BSTextP33_C72E39273DDC44DAA5EC7067D26023719BSCGColor")
        setClass(BSCGColor.self, forClassName: "BSText.BSCGColor")
        setClass(BSCGColor.self, forClassName: "YYCGColor")
        
        setClass(BSCGImage.self, forClassName: "_TtC6BSTextP33_C72E39273DDC44DAA5EC7067D26023719BSCGImage")
        setClass(BSCGImage.self, forClassName: "BSText.BSCGImage")
        setClass(BSCGImage.self, forClassName: "YYCGImage")
        
        setClass(TextRubyAnnotation.self, forClassName: "YYTextRubyAnnotation")
        setClass(TextRunDelegate.self, forClassName: "YYTextRunDelegate")
    }
    
    /// Replaces archived wrapper objects with their CoreFoundation counterparts after decoding,
    /// avoiding `NSKeyedUnarchiverDelegate.unarchiver(_:didDecode:)` ownership mismatches in Swift.
    private static func restoreCoreFoundationObjects(in root: Any) -> Any {
        if let runDelegate = root as? TextRunDelegate {
            return runDelegate.ctRunDelegate
        }
        if let ruby = root as? TextRubyAnnotation {
            return ruby.ctRubyAnnotation() ?? ruby
        }
        if let color = root as? BSCGColor {
            return color.cgColor ?? root
        }
        if let image = root as? BSCGImage {
            return image.cgImage ?? root
        }
        if let attachment = root as? TextAttachment {
            if let content = attachment.content {
                attachment.content = restoreCoreFoundationObjects(in: content)
            }
            if let info = attachment.userInfo,
               let restored = restoreCoreFoundationObjects(in: info) as? NSDictionary {
                attachment.userInfo = restored
            }
            return attachment
        }
        if let highlight = root as? TextHighlight {
            var updated = [NSAttributedString.Key: Any](minimumCapacity: highlight.attributes.count)
            for (k, v) in highlight.attributes {
                updated[k] = restoreCoreFoundationObjects(in: v)
            }
            highlight.attributes = updated
            return highlight
        }
        if let attrStr = root as? NSAttributedString {
            let mutable = (attrStr as? NSMutableAttributedString) ?? NSMutableAttributedString(attributedString: attrStr)
            let fullRange = NSRange(location: 0, length: mutable.length)
            var replacements: [(NSRange, NSAttributedString.Key, Any)] = []
            mutable.enumerateAttributes(in: fullRange, options: []) { attrs, range, _ in
                for (key, value) in attrs {
                    let restored = restoreCoreFoundationObjects(in: value)
                    if type(of: restored) != type(of: value) {
                        replacements.append((range, key, restored))
                    } else if let lhs = restored as AnyObject?, let rhs = value as AnyObject?, lhs !== rhs {
                        replacements.append((range, key, restored))
                    }
                }
            }
            for (range, key, value) in replacements {
                mutable.addAttribute(key, value: value, range: range)
            }
            return (attrStr is NSMutableAttributedString) ? mutable : (mutable.copy() as? NSAttributedString ?? mutable)
        }
        if let dict = root as? NSDictionary {
            let updated = NSMutableDictionary(capacity: dict.count)
            for (k, v) in dict {
                updated[k] = restoreCoreFoundationObjects(in: v)
            }
            return updated
        }
        if let array = root as? NSArray {
            let updated = NSMutableArray(capacity: array.count)
            for item in array {
                updated.add(restoreCoreFoundationObjects(in: item))
            }
            return updated
        }
        return root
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
        let color = aDecoder.decodeObject(of: UIColor.self, forKey: "color")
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
        let image = aDecoder.decodeObject(of: UIImage.self, forKey: "image")
        self.cgImage = image?.cgImage
    }
    
    // MARK: - NSSecureCoding
    static var supportsSecureCoding: Bool {
        return true
    }
}
