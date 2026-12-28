//
//  TextDebugOption.swift
//  BSText
//
//  Created by BlueSky on 2018/12/10.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import BSTextCore
import UIKit
import os

/**
 The TextDebugTarget protocol defines the method a debug target should implement.
 A debug target can be add to the global container to receive the shared debug
 option changed notification.
 */
@MainActor
@objc public protocol TextDebugTarget: NSObjectProtocol {
    /**
     When the shared debug option changed, this method would be called on main thread.
     It should return as quickly as possible. The option's property should not be changed
     in this method.
     
     Setter: The shared debug option.
     */
    var debugOption: TextDebugOption? { get set }
}

private final class DebugOptionStore: Sendable {
    struct State {
        let targets = NSPointerArray.weakObjects()
        var sharedOption = TextDebugOption()
    }

    static let shared = DebugOptionStore()
    let state = OSAllocatedUnfairLock<State>(uncheckedState: State())
}

@objc public final class TextDebugOption: NSObject, NSCopying, Sendable {

    private struct Storage {
        var baselineColor: UIColor?
        var ctFrameBorderColor: UIColor?
        var ctFrameFillColor: UIColor?
        var ctLineBorderColor: UIColor?
        var ctLineFillColor: UIColor?
        var ctLineNumberColor: UIColor?
        var ctRunBorderColor: UIColor?
        var ctRunFillColor: UIColor?
        var ctRunNumberColor: UIColor?
        var cgGlyphBorderColor: UIColor?
        var cgGlyphFillColor: UIColor?
    }

    private let storage = OSAllocatedUnfairLock<Storage>(uncheckedState: Storage())

    @objc public static var shared: TextDebugOption {
        get {
            DebugOptionStore.shared.state.withLockUnchecked { $0.sharedOption.copy() as! TextDebugOption }
        }
        set {
            let snapshot = newValue.copy() as! TextDebugOption
            DebugOptionStore.shared.state.withLockUnchecked { $0.sharedOption = snapshot }
        }
    }

    /*/< baseline color */
    @objc public var baselineColor: UIColor? {
        get { storage.withLockUnchecked { $0.baselineColor } }
        set { storage.withLockUnchecked { $0.baselineColor = newValue } }
    }
    /*/< CTFrame path border color */
    @objc public var ctFrameBorderColor: UIColor? {
        get { storage.withLockUnchecked { $0.ctFrameBorderColor } }
        set { storage.withLockUnchecked { $0.ctFrameBorderColor = newValue } }
    }
    /*/< CTFrame path fill color */
    @objc public var ctFrameFillColor: UIColor? {
        get { storage.withLockUnchecked { $0.ctFrameFillColor } }
        set { storage.withLockUnchecked { $0.ctFrameFillColor = newValue } }
    }
    /*/< CTLine bounds border color */
    @objc public var ctLineBorderColor: UIColor? {
        get { storage.withLockUnchecked { $0.ctLineBorderColor } }
        set { storage.withLockUnchecked { $0.ctLineBorderColor = newValue } }
    }
    /*/< CTLine bounds fill color */
    @objc public var ctLineFillColor: UIColor? {
        get { storage.withLockUnchecked { $0.ctLineFillColor } }
        set { storage.withLockUnchecked { $0.ctLineFillColor = newValue } }
    }
    /*/< CTLine line number color */
    @objc public var ctLineNumberColor: UIColor? {
        get { storage.withLockUnchecked { $0.ctLineNumberColor } }
        set { storage.withLockUnchecked { $0.ctLineNumberColor = newValue } }
    }
    /*/< CTRun bounds border color */
    @objc public var ctRunBorderColor: UIColor? {
        get { storage.withLockUnchecked { $0.ctRunBorderColor } }
        set { storage.withLockUnchecked { $0.ctRunBorderColor = newValue } }
    }
    /*/< CTRun bounds fill color */
    @objc public var ctRunFillColor: UIColor? {
        get { storage.withLockUnchecked { $0.ctRunFillColor } }
        set { storage.withLockUnchecked { $0.ctRunFillColor = newValue } }
    }
    /*/< CTRun number color */
    @objc public var ctRunNumberColor: UIColor? {
        get { storage.withLockUnchecked { $0.ctRunNumberColor } }
        set { storage.withLockUnchecked { $0.ctRunNumberColor = newValue } }
    }
    /*/< CGGlyph bounds border color */
    @objc public var cgGlyphBorderColor: UIColor? {
        get { storage.withLockUnchecked { $0.cgGlyphBorderColor } }
        set { storage.withLockUnchecked { $0.cgGlyphBorderColor = newValue } }
    }
    ///< CGGlyph bounds fill color
    @objc public var cgGlyphFillColor: UIColor? {
        get { storage.withLockUnchecked { $0.cgGlyphFillColor } }
        set { storage.withLockUnchecked { $0.cgGlyphFillColor = newValue } }
    }

    public override init() {
        super.init()
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        let snapshot = storage.withLockUnchecked { $0 }
        let op = TextDebugOption()
        op.storage.withLockUnchecked { $0 = snapshot }
        return op
    }

    ///< `YES`: at least one debug color is visible. `NO`: all debug color is invisible/nil.
    @objc public var needDrawDebug: Bool {
        let s = storage.withLockUnchecked { $0 }
        return s.baselineColor != nil ||
            s.ctFrameBorderColor != nil ||
            s.ctFrameFillColor != nil ||
            s.ctLineBorderColor != nil ||
            s.ctLineFillColor != nil ||
            s.ctLineNumberColor != nil ||
            s.ctRunBorderColor != nil ||
            s.ctRunFillColor != nil ||
            s.ctRunNumberColor != nil ||
            s.cgGlyphBorderColor != nil ||
            s.cgGlyphFillColor != nil
    }

    ///< Set all debug color to nil.
    @objc public func clear() {
        storage.withLockUnchecked { $0 = Storage() }
    }

    /**
     Add a debug target.
     
     @discussion When `setSharedDebugOption:` is called, all added debug target will
     receive `setDebugOption:` in main thread. It maintains an unsafe_unretained
     reference to this target. The target must to removed before dealloc.
     
     @param target A debug target.
     */
    @objc(addDebugTarget:)
    public class func add(_ target: TextDebugTarget?) {
        DebugOptionStore.shared.state.withLockUnchecked {
            $0.targets.addObject(target)
        }
    }

    /**
     Remove a debug target which is added by `addDebugTarget:`.
     
     @param target A debug target.
     */
    @objc(removeDebugTarget:)
    public class func remove(_ target: TextDebugTarget?) {
        DebugOptionStore.shared.state.withLockUnchecked { state in
            for i in (0..<state.targets.count).reversed() {
                if let obj = state.targets.object(at: i) as? TextDebugTarget,
                   obj === target {
                    state.targets.removePointer(at: i)
                    break
                }
            }
        }
    }

    /**
     Returns the shared debug option.
     
     @return The shared debug option, default is nil.
     */
    @objc public class func sharedDebugOption() -> TextDebugOption? {
        return shared
    }

    /**
     Set a debug option as shared debug option.
     This method must be called on main thread.
     
     @discussion When call this method, the new option will set to all debug target
     which is added by `addDebugTarget:`.
     
     @param option  A new debug option (nil is valid).
     */
    @MainActor
    @objc public class func setSharedDebugOption(_ option: TextDebugOption) {
        assert(Thread.isMainThread, "This method must be called on the main thread")

        let snapshot = option.copy() as! TextDebugOption
        let liveTargets: [TextDebugTarget] = DebugOptionStore.shared.state.withLockUnchecked { state in
            state.sharedOption = snapshot
            state.targets.compact()
            return state.targets.allObjects.compactMap { $0 as? TextDebugTarget }
        }

        for target in liveTargets {
            target.debugOption = snapshot.copy() as? TextDebugOption
        }
    }
}

fileprivate extension NSPointerArray {
    
    func addObject(_ object: AnyObject?) {
        guard let strongObject = object else { return }
        let pointer = Unmanaged.passUnretained(strongObject).toOpaque()
        addPointer(pointer)
    }
    
    func insertObject(_ object: AnyObject?, at index: Int) {
        guard index < count, let strongObject = object else { return }
        let pointer = Unmanaged.passUnretained(strongObject).toOpaque()
        insertPointer(pointer, at: index)
    }
    
    func replaceObject(at index: Int, withObject object: AnyObject?) {
        guard index < count, let strongObject = object else { return }
        let pointer = Unmanaged.passUnretained(strongObject).toOpaque()
        replacePointer(at: index, withPointer: pointer)
    }
    
    func object(at index: Int) -> AnyObject? {
        guard index < count, let pointer = self.pointer(at: index) else { return nil }
        return Unmanaged<AnyObject>.fromOpaque(pointer).takeUnretainedValue()
    }
    
    func removeObject(at index: Int) {
        guard index < count else { return }
        removePointer(at: index)
    }
    
//    如果想清理这个数组,把其中的对象都置为 nil ,你可以调用 compact() 方法:
}
