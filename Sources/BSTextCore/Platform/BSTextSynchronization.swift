//
//  BSTextSynchronization.swift
//  BSTextCore
//
//  iOS 16+ OSAllocatedUnfairLock / iOS 18+ Synchronization.Atomic backed counter.
//

import Foundation
import os
#if canImport(Synchronization)
import Synchronization
#endif

/// Thread-safe 32-bit monotonic atomic counter verified by Swift 6 strict concurrency.
package final class BSTextAtomicInt32: Sendable {
    #if canImport(Synchronization)
    @available(iOS 18.0, *)
    private final class ModernAtomicBox: Sendable {
        let storage: Atomic<Int32>

        init(_ initial: Int32) {
            self.storage = Atomic<Int32>(initial)
        }

        var value: Int32 {
            storage.load(ordering: .acquiring)
        }

        func increment() -> Int32 {
            let result = storage.wrappingAdd(1, ordering: .acquiringAndReleasing)
            return result.newValue
        }
    }
    #endif

    private let modernBox: (any AnyObject & Sendable)?
    private let legacyLock: OSAllocatedUnfairLock<Int32>?

    package init(_ initial: Int32 = 0) {
        #if canImport(Synchronization)
        if #available(iOS 18.0, *) {
            self.modernBox = ModernAtomicBox(initial)
            self.legacyLock = nil
            return
        }
        #endif
        self.modernBox = nil
        self.legacyLock = OSAllocatedUnfairLock(initialState: initial)
    }

    package var value: Int32 {
        #if canImport(Synchronization)
        if #available(iOS 18.0, *), let box = modernBox as? ModernAtomicBox {
            return box.value
        }
        #endif
        return legacyLock?.withLock { $0 } ?? 0
    }

    @discardableResult
    package func increment() -> Int32 {
        #if canImport(Synchronization)
        if #available(iOS 18.0, *), let box = modernBox as? ModernAtomicBox {
            return box.increment()
        }
        #endif
        return legacyLock?.withLock { value in
            value &+= 1
            return value
        } ?? 0
    }
}
