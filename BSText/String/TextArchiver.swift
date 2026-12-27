//
//  TextArchiver.swift
//  BSText
//
//  Created by BlueSky on 2018/10/25.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import UIKit

/**
 A subclass of `NSKeyedArchiver` which implements `NSKeyedArchiverDelegate` protocol.
 
 The archiver can encode objects containing
 `CGColor` / `CGImage` / `CTRunDelegate` / `CTRubyAnnotation` (such as `NSAttributedString`).
 */
public class TextArchiver: NSKeyedArchiver, NSKeyedArchiverDelegate {
    
    override public class func archivedData(withRootObject rootObject: Any) -> Data {
        let archiver = TextArchiver(requiringSecureCoding: true)
        archiver.encode(rootObject, forKey: NSKeyedArchiveRootObjectKey)
        archiver.finishEncoding()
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
            return TextRunDelegate.delegate(from: runDelegate)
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
private final class AllowedClassRegistry: @unchecked Sendable {
    static let shared = AllowedClassRegistry()

    private let lock = NSLock()
    private var classes: [AnyClass]
    private var classIDs: Set<ObjectIdentifier>

    private init() {
        let defaults: [AnyClass] = [
            NSAttributedString.self,
            NSMutableAttributedString.self,
            NSParagraphStyle.self,
            NSMutableParagraphStyle.self,
            NSTextTab.self,
            NSShadow.self,
            NSTextAttachment.self,
            UIFont.self,
            UIFontDescriptor.self,
            UIColor.self,
            UIImage.self,
            UIBezierPath.self,
            NSString.self,
            NSMutableString.self,
            NSNumber.self,
            NSValue.self,
            NSData.self,
            NSMutableData.self,
            NSDate.self,
            NSURL.self,
            NSUUID.self,
            NSNull.self,
            NSArray.self,
            NSMutableArray.self,
            NSDictionary.self,
            NSMutableDictionary.self,
            NSSet.self,
            NSMutableSet.self,
            NSOrderedSet.self,
            BSCGColor.self,
            BSCGImage.self,
            TextBackedString.self,
            TextBinding.self,
            TextShadow.self,
            TextDecoration.self,
            TextBorder.self,
            TextAttachment.self,
            TextHighlight.self,
            TextRunDelegate.self,
            TextRubyAnnotation.self,
            TextContainer.self,
            TextLinePositionSimpleModifier.self,
            TextLayout.self,
            BSLabel.self,
            BSTextView.self
        ]
        self.classes = defaults
        self.classIDs = Set(defaults.map { ObjectIdentifier($0) })
    }

    func register(_ cls: AnyClass) {
        lock.lock()
        let id = ObjectIdentifier(cls)
        if classIDs.insert(id).inserted {
            classes.append(cls)
        }
        lock.unlock()
    }

    func snapshot() -> [AnyClass] {
        lock.lock()
        let copy = classes
        lock.unlock()
        return copy
    }
}

public class TextUnarchiver: NSKeyedUnarchiver {
    
    public static var defaultAllowedClasses: [AnyClass] {
        allowedClassesSnapshot()
    }
    
    public static func registerAllowedClass(_ cls: AnyClass) {
        AllowedClassRegistry.shared.register(cls)
    }
    
    internal static func allowedClassesSnapshot() -> [AnyClass] {
        AllowedClassRegistry.shared.snapshot()
    }
    
    override public class func unarchiveObject(with data: Data) -> Any? {
        guard !data.isEmpty else { return nil }
        guard let unarchiver = try? TextUnarchiver(forReadingFrom: data) else {
            return nil
        }
        unarchiver.requiresSecureCoding = true
        defer {
            unarchiver.finishDecoding()
        }
        let decoded = unarchiver.decodeObject(of: Self.allowedClassesSnapshot(), forKey: NSKeyedArchiveRootObjectKey)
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
        var visited = Set<ObjectIdentifier>()
        return restoreCoreFoundationObjects(in: root, visited: &visited)
    }

    private static func restoreCoreFoundationObjects(in root: Any, visited: inout Set<ObjectIdentifier>) -> Any {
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
        if let shadow = root as? TextShadow {
            let id = ObjectIdentifier(shadow)
            guard visited.insert(id).inserted else { return shadow }
            defer { visited.remove(id) }
            if let sub = shadow.subShadow,
               let restored = restoreCoreFoundationObjects(in: sub, visited: &visited) as? TextShadow {
                shadow.subShadow = restored
            }
            return shadow
        }
        if let decoration = root as? TextDecoration {
            let id = ObjectIdentifier(decoration)
            guard visited.insert(id).inserted else { return decoration }
            defer { visited.remove(id) }
            if let shadow = decoration.shadow,
               let restored = restoreCoreFoundationObjects(in: shadow, visited: &visited) as? TextShadow {
                decoration.shadow = restored
            }
            return decoration
        }
        if let border = root as? TextBorder {
            let id = ObjectIdentifier(border)
            guard visited.insert(id).inserted else { return border }
            defer { visited.remove(id) }
            if let shadow = border.shadow,
               let restored = restoreCoreFoundationObjects(in: shadow, visited: &visited) as? TextShadow {
                border.shadow = restored
            }
            return border
        }
        if let attachment = root as? TextAttachment {
            let id = ObjectIdentifier(attachment)
            guard visited.insert(id).inserted else { return attachment }
            defer { visited.remove(id) }
            if let content = attachment.content {
                attachment.content = restoreCoreFoundationObjects(in: content, visited: &visited)
            }
            if let info = attachment.userInfo,
               let restored = restoreCoreFoundationObjects(in: info, visited: &visited) as? NSDictionary {
                attachment.userInfo = restored
            }
            return attachment
        }
        if let highlight = root as? TextHighlight {
            let id = ObjectIdentifier(highlight)
            guard visited.insert(id).inserted else { return highlight }
            defer { visited.remove(id) }
            var updated = [NSAttributedString.Key: Any](minimumCapacity: highlight.attributes.count)
            for (k, v) in highlight.attributes {
                updated[k] = restoreCoreFoundationObjects(in: v, visited: &visited)
            }
            highlight.attributes = updated
            if let info = highlight.userInfo,
               let restored = restoreCoreFoundationObjects(in: info, visited: &visited) as? NSDictionary {
                highlight.userInfo = restored
            }
            return highlight
        }
        if let attrStr = root as? NSAttributedString {
            let id = ObjectIdentifier(attrStr)
            guard visited.insert(id).inserted else { return attrStr }
            defer { visited.remove(id) }
            let mutable = (attrStr as? NSMutableAttributedString) ?? NSMutableAttributedString(attributedString: attrStr)
            let fullRange = NSRange(location: 0, length: mutable.length)
            var replacements: [(NSRange, NSAttributedString.Key, Any)] = []
            mutable.enumerateAttributes(in: fullRange, options: []) { attrs, range, _ in
                for (key, value) in attrs {
                    let restored = restoreCoreFoundationObjects(in: value, visited: &visited)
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
            let id = ObjectIdentifier(dict)
            guard visited.insert(id).inserted else { return dict }
            defer { visited.remove(id) }
            let updated = NSMutableDictionary(capacity: dict.count)
            for (k, v) in dict {
                updated[k] = restoreCoreFoundationObjects(in: v, visited: &visited)
            }
            return updated
        }
        if let array = root as? NSArray {
            let id = ObjectIdentifier(array)
            guard visited.insert(id).inserted else { return array }
            defer { visited.remove(id) }
            let updated = NSMutableArray(capacity: array.count)
            for item in array {
                updated.add(restoreCoreFoundationObjects(in: item, visited: &visited))
            }
            return updated
        }
        if let set = root as? NSSet {
            let id = ObjectIdentifier(set)
            guard visited.insert(id).inserted else { return set }
            defer { visited.remove(id) }
            let updated = NSMutableSet(capacity: set.count)
            for item in set {
                updated.add(restoreCoreFoundationObjects(in: item, visited: &visited))
            }
            return (set is NSMutableSet) ? updated : (updated.copy() as? NSSet ?? updated)
        }
        if let orderedSet = root as? NSOrderedSet {
            let id = ObjectIdentifier(orderedSet)
            guard visited.insert(id).inserted else { return orderedSet }
            defer { visited.remove(id) }
            let updated = NSMutableOrderedSet(capacity: orderedSet.count)
            for item in orderedSet {
                updated.add(restoreCoreFoundationObjects(in: item, visited: &visited))
            }
            return (orderedSet is NSMutableOrderedSet) ? updated : (updated.copy() as? NSOrderedSet ?? updated)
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
