//
//  TextRunDelegate.swift
//  BSTextDemo
//
//  Created by BlueSky on 2018/10/19.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import UIKit
import CoreText

private final class ActiveRunDelegateBufferRegistry: @unchecked Sendable {
    static let shared = ActiveRunDelegateBufferRegistry()

    private let lock = NSLock()
    private var pointers = Set<UnsafeRawPointer>()

    func insert(_ pointer: UnsafeRawPointer) {
        lock.lock()
        pointers.insert(pointer)
        lock.unlock()
    }

    func remove(_ pointer: UnsafeRawPointer) {
        lock.lock()
        pointers.remove(pointer)
        lock.unlock()
    }

    func loadDelegate(from pointer: UnsafeRawPointer) -> TextRunDelegate? {
        lock.lock()
        defer { lock.unlock() }
        guard pointers.contains(pointer) else {
            return nil
        }
        return pointer.load(as: TextRunDelegate.self)
    }
}

public class TextRunDelegate: NSObject, NSCopying, NSCoding, NSSecureCoding, @unchecked Sendable {
    
    var userInfo: NSMutableDictionary?
    @objc public var ascent: CGFloat = 0
    @objc public var descent: CGFloat = 0
    @objc public var width: CGFloat = 0

    internal static func delegate(from runDelegate: CTRunDelegate) -> TextRunDelegate? {
        let ref = CTRunDelegateGetRefCon(runDelegate)
        return ActiveRunDelegateBufferRegistry.shared.loadDelegate(from: UnsafeRawPointer(ref))
    }
    
    @objc public var ctRunDelegate: CTRunDelegate {
        
        get {
            // MARK: - 此处要使用本类对象，否则之后需要取出 Delegate 的 ConRef 的时候会出问题
            let extentBuffer = UnsafeMutablePointer<TextRunDelegate>.allocate(capacity: 1)
            extentBuffer.initialize(to: self)
            ActiveRunDelegateBufferRegistry.shared.insert(UnsafeRawPointer(extentBuffer))
            
            var callbacks = CTRunDelegateCallbacks(version: kCTRunDelegateVersion1, dealloc: { (pointer) in
                ActiveRunDelegateBufferRegistry.shared.remove(UnsafeRawPointer(pointer))
                let typed = pointer.assumingMemoryBound(to: TextRunDelegate.self)
                typed.deinitialize(count: 1)
                typed.deallocate()
            }, getAscent: { (pointer) -> CGFloat in
                
                let p = pointer.assumingMemoryBound(to: TextRunDelegate.self)
                return p.pointee.ascent
                
            }, getDescent: { (pointer) -> CGFloat in
                
                let p = pointer.assumingMemoryBound(to: TextRunDelegate.self)
                return p.pointee.descent
                
            }, getWidth: { (pointer) -> CGFloat in
                
                let p = pointer.assumingMemoryBound(to: TextRunDelegate.self)
                return p.pointee.width
            })
            
            return CTRunDelegateCreate(&callbacks, extentBuffer)!
        }
    }
    
    @objc public override init() {
        super.init()
    }
    
    // MARK: - NSCoding
    @objc public func encode(with aCoder: NSCoder) {
        aCoder.encode(Float(ascent), forKey: "ascent")
        aCoder.encode(Float(descent), forKey: "descent")
        aCoder.encode(Float(width), forKey: "width")
        aCoder.encode(userInfo, forKey: "userInfo")
    }
    
    @objc required public init?(coder aDecoder: NSCoder) {
        super.init()
        ascent = CGFloat(aDecoder.decodeFloat(forKey: "ascent"))
        descent = CGFloat(aDecoder.decodeFloat(forKey: "descent"))
        width = CGFloat(aDecoder.decodeFloat(forKey: "width"))
        if let decoded = aDecoder.decodeObject(of: TextUnarchiver.allowedClassesSnapshot(), forKey: "userInfo") as? NSDictionary {
            userInfo = decoded.mutableCopy() as? NSMutableDictionary
        } else {
            userInfo = nil
        }
    }
    
    // MARK: - NSCopying
    @objc public func copy(with zone: NSZone? = nil) -> Any {
        let one = TextRunDelegate()
        one.ascent = ascent
        one.descent = descent
        one.width = width
        one.userInfo = userInfo?.mutableCopy() as? NSMutableDictionary
        return one
    }
    
    // MARK: - NSSecureCoding
    @objc public static var supportsSecureCoding: Bool {
        return true
    }
}
