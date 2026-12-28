//
//  TextTransaction.swift
//  BSText
//
//  Created by BlueSky on 2018/10/22.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import BSTextCore
import UIKit
import CoreFoundation
import os

@MainActor
private var transactionSet = Set<TextTransaction>()

private let kRunLoopObserverCallBack: CFRunLoopObserverCallBack = { _, _, _ in
    MainActor.assumeIsolated {
        if transactionSet.isEmpty {
            return
        }
        let currentSet = transactionSet
        transactionSet.removeAll(keepingCapacity: true)

        autoreleasepool {
            for transaction in currentSet {
                guard let target = transaction.target else { continue }
                let _ = target.perform(transaction.selector)
            }
        }
    }
}

@MainActor
private let kTextTransactionSetup: Int = {
    let runloop = CFRunLoopGetMain()
    let observer = CFRunLoopObserverCreate(
        kCFAllocatorDefault,
        CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue,
        true,
        0,
        kRunLoopObserverCallBack,
        nil
    )
    CFRunLoopAddObserver(runloop, observer, .commonModes)
    return 0
}()

public final class TextTransaction: NSObject, Sendable {

    private struct State {
        weak var target: AnyObject?
        var selector: Selector
    }

    private let state: OSAllocatedUnfairLock<State>
    private let targetIdentifier: ObjectIdentifier

    fileprivate var target: AnyObject? {
        state.withLockUnchecked { $0.target }
    }

    fileprivate var selector: Selector {
        state.withLockUnchecked { $0.selector }
    }

    @objc(transactionWithTarget:selector:)
    public class func transaction(with target: AnyObject, selector: Selector) -> TextTransaction {
        return TextTransaction(target: target, selector: selector)
    }

    public init(target: AnyObject, selector: Selector) {
        self.state = OSAllocatedUnfairLock(uncheckedState: State(target: target, selector: selector))
        self.targetIdentifier = ObjectIdentifier(target)
        super.init()
    }

    @objc public func commit() {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                let _ = kTextTransactionSetup
                transactionSet = transactionSet.filter { $0.target != nil }
                guard target != nil else { return }
                transactionSet.insert(self)
            }
        } else {
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let _ = kTextTransactionSetup
                    transactionSet = transactionSet.filter { $0.target != nil }
                    guard self.target != nil else { return }
                    transactionSet.insert(self)
                }
            }
        }
    }

    override public var hash: Int {
        var hasher = Hasher()
        hasher.combine(selector)
        hasher.combine(targetIdentifier)
        return hasher.finalize()
    }

    override public func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? TextTransaction else {
            return false
        }
        if self === other {
            return true
        }
        guard let selfTarget = self.target, let otherTarget = other.target else {
            return false
        }
        return selfTarget === otherTarget && other.selector == selector
    }
}
