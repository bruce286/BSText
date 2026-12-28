//
//  WeakTimerProxy.swift
//  BSText
//
//  Created by Bruce on 2018/10/21.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import Foundation
import UIKit

/// Proxy that breaks retain cycles for Timer and CADisplayLink without mutating class method tables.
@available(*, deprecated, message: "Deprecated in BSText 3.0; scheduled for removal in 3.1")
public class WeakTimerProxy: NSObject, @unchecked Sendable {
    
    private let lock = NSLock()
    private weak var _target: NSObjectProtocol?
    private var _sel: Selector?
    private weak var _timer: Timer?
    private weak var _displayLink: CADisplayLink?

    weak var target: NSObjectProtocol? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _target
        }
        set {
            lock.lock()
            _target = newValue
            lock.unlock()
        }
    }

    var sel: Selector? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _sel
        }
        set {
            lock.lock()
            _sel = newValue
            lock.unlock()
        }
    }

    public weak var timer: Timer? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _timer
        }
        set {
            lock.lock()
            _timer = newValue
            lock.unlock()
        }
    }

    public weak var displayLink: CADisplayLink? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _displayLink
        }
        set {
            lock.lock()
            _displayLink = newValue
            lock.unlock()
        }
    }
    
    public required init(target: NSObjectProtocol?, sel: Selector?) {
        self._target = target
        self._sel = sel
        super.init()
    }
    
    @objc func fire(_ sender: Any) {
        lock.lock()
        let currentTarget = _target
        let currentSel = _sel
        let currentTimer = _timer
        let currentDisplayLink = _displayLink
        lock.unlock()
        guard let target = currentTarget, let sel = currentSel, target.responds(to: sel) else {
            currentTimer?.invalidate()
            currentDisplayLink?.invalidate()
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
            currentTimer?.invalidate()
            currentDisplayLink?.invalidate()
        }
    }
    
    override public func forwardingTarget(for aSelector: Selector!) -> Any? {
        lock.lock()
        let currentTarget = _target
        let currentTimer = _timer
        let currentDisplayLink = _displayLink
        lock.unlock()
        if let target = currentTarget, target.responds(to: aSelector) {
            return target
        }
        currentTimer?.invalidate()
        currentDisplayLink?.invalidate()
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
