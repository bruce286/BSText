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
public class WeakTimerProxy: NSObject {
    
    weak var target: NSObjectProtocol?
    var sel: Selector?
    public weak var timer: Timer?
    public weak var displayLink: CADisplayLink?
    
    public required init(target: NSObjectProtocol?, sel: Selector?) {
        self.target = target
        self.sel = sel
        super.init()
    }
    
    @objc func fire(_ sender: Any) {
        guard let target = self.target, let sel = self.sel, target.responds(to: sel) else {
            self.timer?.invalidate()
            self.displayLink?.invalidate()
            return
        }
        let selectorName = NSStringFromSelector(sel)
        if selectorName.contains(":") {
            _ = target.perform(sel, with: sender)
        } else {
            _ = target.perform(sel)
        }
    }
    
    override public func forwardingTarget(for aSelector: Selector!) -> Any? {
        if let target = self.target, target.responds(to: aSelector) {
            return target
        }
        self.timer?.invalidate()
        self.displayLink?.invalidate()
        return nil
    }
}

public extension Timer {
    
    @objc(bs_scheduledTimerWithTimeInterval:target:selector:userInfo:repeats:)
    class func bs_scheduledTimer(with timeInterval: TimeInterval, target: NSObjectProtocol, selector: Selector, userInfo aInfo: Any?, repeats yesOrNo: Bool) -> Timer {
        let proxy = WeakTimerProxy(target: target, sel: selector)
        let timer = Timer.scheduledTimer(timeInterval: timeInterval, target: proxy, selector: #selector(WeakTimerProxy.fire(_:)), userInfo: aInfo, repeats: yesOrNo)
        proxy.timer = timer
        return timer
    }
}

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
