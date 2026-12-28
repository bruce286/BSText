//
//  TextTransaction.swift
//  BSTextRender
//
//  Legacy transaction wrapper delegating to `BSDisplayCommitCoordinator` (60-120 Hz ProMotion).
//

import BSTextCore
import UIKit
import os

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
        let transaction = self
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                guard let host = transaction.target else { return }
                let selector = transaction.selector
                BSDisplayCommitCoordinator.shared.schedule(id: transaction.targetIdentifier, host: host) {
                    guard let liveTarget = transaction.target else { return }
                    _ = liveTarget.perform(selector)
                }
            }
        } else {
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let host = transaction.target else { return }
                    let selector = transaction.selector
                    BSDisplayCommitCoordinator.shared.schedule(id: transaction.targetIdentifier, host: host) {
                        guard let liveTarget = transaction.target else { return }
                        _ = liveTarget.perform(selector)
                    }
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
