//
//  BSTextCoreArchiverRegistry.swift
//  BSTextCore
//
//  Thread-safe NSSecureCoding class allowlist registry backed by OSAllocatedUnfairLock (iOS 16+).
//

import Foundation
import os

/// Registry of classes permitted during `NSSecureCoding` unarchiving across BSText modules.
public enum BSTextCoreArchiverRegistry {
    private struct State {
        var classes: [AnyClass]
        var identifiers: Set<ObjectIdentifier>
    }

    private static let initialClasses: [AnyClass] = [
        NSAttributedString.self,
        NSMutableAttributedString.self,
        NSString.self,
        NSMutableString.self,
        NSNumber.self,
        NSValue.self,
        NSData.self,
        NSMutableData.self,
        NSDate.self,
        NSURL.self,
        NSUUID.self,
        NSNull.self,
        NSArray.self,
        NSMutableArray.self,
        NSDictionary.self,
        NSMutableDictionary.self,
        NSSet.self,
        NSMutableSet.self,
        NSOrderedSet.self,
        TextBackedString.self,
        TextBinding.self,
        TextRunDelegate.self,
        TextRubyAnnotation.self
    ]

    private static let storage: OSAllocatedUnfairLock<State> = {
        var ids = Set<ObjectIdentifier>()
        ids.reserveCapacity(initialClasses.count)
        for cls in initialClasses {
            ids.insert(ObjectIdentifier(cls))
        }
        return OSAllocatedUnfairLock(uncheckedState: State(classes: initialClasses, identifiers: ids))
    }()

    /// Registers a single class for secure unarchiving. Thread-safe and idempotent.
    public static func registerAllowedClass(_ cls: AnyClass) {
        storage.withLockUnchecked { state in
            let id = ObjectIdentifier(cls)
            if state.identifiers.insert(id).inserted {
                state.classes.append(cls)
            }
        }
    }

    /// Registers multiple classes for secure unarchiving. Thread-safe and idempotent.
    public static func registerAllowedClasses(_ classes: [AnyClass]) {
        storage.withLockUnchecked { state in
            for cls in classes {
                let id = ObjectIdentifier(cls)
                if state.identifiers.insert(id).inserted {
                    state.classes.append(cls)
                }
            }
        }
    }

    /// Returns a snapshot of all currently registered allowlisted classes.
    package static func allowedClassesSnapshot() -> [AnyClass] {
        return storage.withLockUnchecked { $0.classes }
    }
}
