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
    // Store raw pointer bit patterns as Sendable UInt values for strict Swift 6 safety.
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

public final class TextRunDelegate: NSObject, NSCopying, NSCoding, NSSecureCoding, Sendable {
    private struct State {
        var userInfo: NSMutableDictionary?
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var width: CGFloat = 0
    }

    private let _state: OSAllocatedUnfairLock<State>

    public var userInfo: NSMutableDictionary? {
        get { _state.withLockUnchecked { $0.userInfo } }
        set { _state.withLockUnchecked { $0.userInfo = newValue } }
    }

    @objc public var ascent: CGFloat {
        get { _state.withLockUnchecked { $0.ascent } }
        set { _state.withLockUnchecked { $0.ascent = newValue } }
    }

    @objc public var descent: CGFloat {
        get { _state.withLockUnchecked { $0.descent } }
        set { _state.withLockUnchecked { $0.descent = newValue } }
    }

    @objc public var width: CGFloat {
        get { _state.withLockUnchecked { $0.width } }
        set { _state.withLockUnchecked { $0.width = newValue } }
    }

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
        self._state = OSAllocatedUnfairLock(uncheckedState: State())
        super.init()
    }

    // MARK: - NSCoding
    @objc public func encode(with aCoder: NSCoder) {
        let snap = _state.withLockUnchecked { $0 }
        aCoder.encode(Float(snap.ascent), forKey: "ascent")
        aCoder.encode(Float(snap.descent), forKey: "descent")
        aCoder.encode(Float(snap.width), forKey: "width")
        aCoder.encode(snap.userInfo, forKey: "userInfo")
    }

    @objc required public init?(coder aDecoder: NSCoder) {
        let info: NSMutableDictionary?
        if let decoded = aDecoder.decodeObject(of: BSTextCoreArchiverRegistry.allowedClassesSnapshot(), forKey: "userInfo") as? NSDictionary {
            info = decoded.mutableCopy() as? NSMutableDictionary
        } else {
            info = nil
        }
        let initial = State(
            userInfo: info,
            ascent: CGFloat(aDecoder.decodeFloat(forKey: "ascent")),
            descent: CGFloat(aDecoder.decodeFloat(forKey: "descent")),
            width: CGFloat(aDecoder.decodeFloat(forKey: "width"))
        )
        self._state = OSAllocatedUnfairLock(uncheckedState: initial)
        super.init()
    }

    // MARK: - NSCopying
    @objc public func copy(with zone: NSZone? = nil) -> Any {
        let snap = _state.withLockUnchecked { $0 }
        let one = TextRunDelegate()
        one._state.withLockUnchecked { state in
            state.ascent = snap.ascent
            state.descent = snap.descent
            state.width = snap.width
            state.userInfo = snap.userInfo?.mutableCopy() as? NSMutableDictionary
        }
        return one
    }

    // MARK: - NSSecureCoding
    @objc public static var supportsSecureCoding: Bool {
        return true
    }
}
