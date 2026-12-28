//
//  WeakTimerProxy.swift
//  BSText
//
//  Created by Bruce on 2018/10/21.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import Foundation
import UIKit
import os

/// Proxy that breaks retain cycles for Timer and CADisplayLink without mutating class method tables.
@available(*, deprecated, message: "Deprecated in BSText 3.0; scheduled for removal in 3.1")
public final class WeakTimerProxy: NSObject, Sendable {

    private struct State {
        weak var target: NSObjectProtocol?
        var sel: Selector?
        weak var timer: Timer?
        weak var displayLink: CADisplayLink?
    }

    private let state: OSAllocatedUnfairLock<State>

    weak var target: NSObjectProtocol? {
        get { state.withLockUnchecked { $0.target } }
        set { state.withLockUnchecked { $0.target = newValue } }
    }

    var sel: Selector? {
        get { state.withLockUnchecked { $0.sel } }
        set { state.withLockUnchecked { $0.sel = newValue } }
    }

    public weak var timer: Timer? {
        get { state.withLockUnchecked { $0.timer } }
        set { state.withLockUnchecked { $0.timer = newValue } }
    }

    public weak var displayLink: CADisplayLink? {
        get { state.withLockUnchecked { $0.displayLink } }
        set { state.withLockUnchecked { $0.displayLink = newValue } }
    }

    public required init(target: NSObjectProtocol?, sel: Selector?) {
        self.state = OSAllocatedUnfairLock(uncheckedState: State(target: target, sel: sel, timer: nil, displayLink: nil))
        super.init()
    }

    @objc func fire(_ sender: Any) {
        let snapshot = state.withLockUnchecked { $0 }
        guard let target = snapshot.target, let sel = snapshot.sel, target.responds(to: sel) else {
            snapshot.timer?.invalidate()
            snapshot.displayLink?.invalidate()
            return
        }
        let colonCount = NSStringFromSelector(sel).reduce(0) { $1 == ":" ? $0 + 1 : $0 }
        switch colonCount {
        case 0:
            _ = target.perform(sel)
        case 1:
            _ = target.perform(sel, with: sender)
        default:
            assertionFailure("WeakTimerProxy only supports 0- or 1-argument selectors, got \(NSStringFromSelector(sel))")
            snapshot.timer?.invalidate()
            snapshot.displayLink?.invalidate()
        }
    }

    override public func forwardingTarget(for aSelector: Selector!) -> Any? {
        let snapshot = state.withLockUnchecked { $0 }
        if let target = snapshot.target, target.responds(to: aSelector) {
            return target
        }
        snapshot.timer?.invalidate()
        snapshot.displayLink?.invalidate()
        return nil
    }
}

@available(*, deprecated, message: "Deprecated in BSText 3.0; scheduled for removal in 3.1")
public extension Timer {
    
    @objc(bs_scheduledTimerWithTimeInterval:target:selector:userInfo:repeats:)
    class func bs_scheduledTimer(with timeInterval: TimeInterval, target: NSObjectProtocol, selector: Selector, userInfo aInfo: Any?, repeats yesOrNo: Bool) -> Timer {
        let proxy = WeakTimerProxy(target: target, sel: selector)
        let timer = Timer.scheduledTimer(timeInterval: timeInterval, target: proxy, selector: #selector(WeakTimerProxy.fire(_:)), userInfo: aInfo, repeats: yesOrNo)
        proxy.timer = timer
        return timer
    }
}

@available(*, deprecated, message: "Deprecated in BSText 3.0; scheduled for removal in 3.1")
public extension CADisplayLink {
    
    @objc(bs_displayLinkWithTarget:selector:)
    class func bs_displayLink(with target: NSObjectProtocol, selector: Selector) -> CADisplayLink {
        let proxy = WeakTimerProxy(target: target, sel: selector)
        let displayLink = CADisplayLink(target: proxy, selector: #selector(WeakTimerProxy.fire(_:)))
        displayLink.add(to: RunLoop.main, forMode: .common)
        proxy.displayLink = displayLink
        return displayLink
    }
}
