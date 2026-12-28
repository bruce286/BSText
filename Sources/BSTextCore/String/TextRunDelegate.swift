//
//  TextRunDelegate.swift
//  BSTextCore
//
//  Safe CTRunDelegate wrapper backed by OSAllocatedUnfairLock pointer registry (zero UIKit dependency).
//

import Foundation
import CoreText
import os

private enum ActiveRunDelegateBufferRegistry {
    // Store raw pointer bit patterns as Sendable UInt values to eliminate @unchecked Sendable.
    private static let pointers = OSAllocatedUnfairLock<Set<UInt>>(initialState: Set<UInt>())

    static func insert(_ pointer: UnsafeRawPointer) {
        let key = UInt(bitPattern: pointer)
        pointers.withLock { _ = $0.insert(key) }
    }

    static func remove(_ pointer: UnsafeRawPointer) {
        let key = UInt(bitPattern: pointer)
        pointers.withLock { _ = $0.remove(key) }
    }

    static func loadDelegate(from pointer: UnsafeRawPointer) -> TextRunDelegate? {
        let key = UInt(bitPattern: pointer)
        return pointers.withLock { set in
            guard set.contains(key),
                  let safePointer = UnsafeRawPointer(bitPattern: key) else {
                return nil
            }
            return safePointer.load(as: TextRunDelegate.self)
        }
    }
}

public class TextRunDelegate: NSObject, NSCopying, NSCoding, NSSecureCoding, @unchecked Sendable {
    public var userInfo: NSMutableDictionary?
    @objc public var ascent: CGFloat = 0
    @objc public var descent: CGFloat = 0
    @objc public var width: CGFloat = 0

    package static func delegate(from runDelegate: CTRunDelegate) -> TextRunDelegate? {
        let ref = CTRunDelegateGetRefCon(runDelegate)
        return ActiveRunDelegateBufferRegistry.loadDelegate(from: UnsafeRawPointer(ref))
    }

    @objc public var ctRunDelegate: CTRunDelegate {
        let extentBuffer = UnsafeMutablePointer<TextRunDelegate>.allocate(capacity: 1)
        extentBuffer.initialize(to: self)
        ActiveRunDelegateBufferRegistry.insert(UnsafeRawPointer(extentBuffer))

        var callbacks = CTRunDelegateCallbacks(
            version: kCTRunDelegateVersion1,
            dealloc: { pointer in
                ActiveRunDelegateBufferRegistry.remove(UnsafeRawPointer(pointer))
                let typed = pointer.assumingMemoryBound(to: TextRunDelegate.self)
                typed.deinitialize(count: 1)
                typed.deallocate()
            },
            getAscent: { pointer in
                pointer.assumingMemoryBound(to: TextRunDelegate.self).pointee.ascent
            },
            getDescent: { pointer in
                pointer.assumingMemoryBound(to: TextRunDelegate.self).pointee.descent
            },
            getWidth: { pointer in
                pointer.assumingMemoryBound(to: TextRunDelegate.self).pointee.width
            }
        )

        return CTRunDelegateCreate(&callbacks, extentBuffer)!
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
        if let decoded = aDecoder.decodeObject(of: BSTextCoreArchiverRegistry.allowedClassesSnapshot(), forKey: "userInfo") as? NSDictionary {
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
