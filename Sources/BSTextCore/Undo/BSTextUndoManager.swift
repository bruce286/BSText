//
//  BSTextUndoManager.swift
//  BSTextCore
//
//  Character-level delta undo/redo stack storing only the minimal UTF-16 & attribute diff
//  for each edit rather than full document snapshots (zero UIKit dependency).
//

import Foundation
import os

/// Represents the minimal attributed-string transformation between two editor checkpoints.
public struct BSTextUndoDelta: Sendable {
    private struct Substrings {
        let old: NSAttributedString
        let new: NSAttributedString
    }

    /// Range in the `before` attributed string that was replaced.
    public let range: NSRange
    private let _substrings: OSAllocatedUnfairLock<Substrings>
    /// Original substring removed from `range`.
    public var oldSubstring: NSAttributedString {
        _substrings.withLockUnchecked { ($0.old.copy() as? NSAttributedString) ?? $0.old }
    }
    /// New substring inserted into `range`.
    public var newSubstring: NSAttributedString {
        _substrings.withLockUnchecked { ($0.new.copy() as? NSAttributedString) ?? $0.new }
    }
    /// Caret/selection range before the edit.
    public let beforeSelectedRange: NSRange
    /// Caret/selection range after the edit.
    public let afterSelectedRange: NSRange

    public init(
        range: NSRange,
        oldSubstring: NSAttributedString,
        newSubstring: NSAttributedString,
        beforeSelectedRange: NSRange,
        afterSelectedRange: NSRange
    ) {
        self.range = range
        let oldCopy = (oldSubstring.copy() as? NSAttributedString) ?? oldSubstring
        let newCopy = (newSubstring.copy() as? NSAttributedString) ?? newSubstring
        self._substrings = OSAllocatedUnfairLock(uncheckedState: Substrings(old: oldCopy, new: newCopy))
        self.beforeSelectedRange = beforeSelectedRange
        self.afterSelectedRange = afterSelectedRange
    }

    /// Computes the minimal UTF-16 + attribute diff between `before` and `after`.
    /// Returns `nil` when both attributed strings are equal.
    public static func compute(
        from before: NSAttributedString,
        to after: NSAttributedString,
        beforeSelectedRange: NSRange,
        afterSelectedRange: NSRange
    ) -> BSTextUndoDelta? {
        if before.isEqual(to: after) {
            return nil
        }

        let oldLen = before.length
        let newLen = after.length
        let oldStr = before.string as NSString
        let newStr = after.string as NSString

        // 1. Common UTF-16 prefix.
        var prefix = 0
        let maxPrefix = min(oldLen, newLen)
        while prefix < maxPrefix && oldStr.character(at: prefix) == newStr.character(at: prefix) {
            prefix += 1
        }

        // 2. Shrink prefix if attributes differ inside the shared prefix.
        var scanPos = 0
        var adjustedPrefix = prefix
        while scanPos < prefix {
            var oldEff = NSRange(location: 0, length: 0)
            var newEff = NSRange(location: 0, length: 0)
            let oldAttrs = before.attributes(at: scanPos, effectiveRange: &oldEff) as NSDictionary
            let newAttrs = after.attributes(at: scanPos, effectiveRange: &newEff) as NSDictionary
            if !oldAttrs.isEqual(newAttrs) {
                adjustedPrefix = scanPos
                break
            }
            let step = min(oldEff.location + oldEff.length, newEff.location + newEff.length)
            if step <= scanPos {
                adjustedPrefix = scanPos
                break
            }
            scanPos = min(step, prefix)
        }
        prefix = adjustedPrefix

        // 3. Common UTF-16 suffix (non-overlapping with adjusted prefix).
        var suffix = 0
        let maxSuffix = min(oldLen - prefix, newLen - prefix)
        while suffix < maxSuffix &&
            oldStr.character(at: oldLen - 1 - suffix) == newStr.character(at: newLen - 1 - suffix) {
            suffix += 1
        }

        // 4. Shrink suffix if attributes differ inside the shared tail.
        var oldTailEnd = oldLen
        var newTailEnd = newLen
        let minOldTailStart = oldLen - suffix
        var adjustedSuffix = 0
        while oldTailEnd > max(prefix, minOldTailStart) && newTailEnd > prefix {
            let oldIdx = oldTailEnd - 1
            let newIdx = newTailEnd - 1
            var oldEff = NSRange(location: 0, length: 0)
            var newEff = NSRange(location: 0, length: 0)
            let oldAttrs = before.attributes(at: oldIdx, effectiveRange: &oldEff) as NSDictionary
            let newAttrs = after.attributes(at: newIdx, effectiveRange: &newEff) as NSDictionary
            if !oldAttrs.isEqual(newAttrs) {
                break
            }
            let oldStep = max(oldEff.location, prefix)
            let newStep = max(newEff.location, prefix)
            let sharedStep = min(oldTailEnd - oldStep, newTailEnd - newStep)
            if sharedStep <= 0 {
                break
            }
            oldTailEnd -= sharedStep
            newTailEnd -= sharedStep
            adjustedSuffix = min(suffix, oldLen - oldTailEnd)
        }
        suffix = min(adjustedSuffix, min(oldLen - prefix, newLen - prefix))

        let oldRange = NSRange(location: prefix, length: max(0, oldLen - prefix - suffix))
        let newRange = NSRange(location: prefix, length: max(0, newLen - prefix - suffix))
        let oldSub = (before.attributedSubstring(from: oldRange).copy() as? NSAttributedString) ?? NSAttributedString()
        let newSub = (after.attributedSubstring(from: newRange).copy() as? NSAttributedString) ?? NSAttributedString()

        return BSTextUndoDelta(
            range: oldRange,
            oldSubstring: oldSub,
            newSubstring: newSub,
            beforeSelectedRange: beforeSelectedRange,
            afterSelectedRange: afterSelectedRange
        )
    }

    /// Reconstructs the `before` attributed string when applied to `after`.
    package func applyUndo(to current: NSAttributedString) -> (text: NSAttributedString, selectedRange: NSRange)? {
        let targetRange = NSRange(location: range.location, length: newSubstring.length)
        guard targetRange.location >= 0, targetRange.location + targetRange.length <= current.length else {
            return nil
        }
        let mutable = (current.mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString(attributedString: current)
        mutable.replaceCharacters(in: targetRange, with: oldSubstring)
        let restored = (mutable.copy() as? NSAttributedString) ?? mutable
        return (restored, clampRange(beforeSelectedRange, length: restored.length))
    }

    /// Reconstructs the `after` attributed string when applied to `before`.
    package func applyRedo(to current: NSAttributedString) -> (text: NSAttributedString, selectedRange: NSRange)? {
        guard range.location >= 0, range.location + range.length <= current.length else {
            return nil
        }
        let mutable = (current.mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString(attributedString: current)
        mutable.replaceCharacters(in: range, with: newSubstring)
        let restored = (mutable.copy() as? NSAttributedString) ?? mutable
        return (restored, clampRange(afterSelectedRange, length: restored.length))
    }

    private func clampRange(_ r: NSRange, length: Int) -> NSRange {
        guard r.location != NSNotFound, r.location >= 0 else {
            return NSRange(location: 0, length: 0)
        }
        let loc = min(r.location, length)
        let len = max(0, min(r.length, length - loc))
        return NSRange(location: loc, length: len)
    }
}

/// Bounded delta-based undo/redo history for text editors.
public final class BSTextUndoStack {
    public var maximumUndoLevel: Int {
        didSet {
            trimIfNeeded()
        }
    }

    private var checkpointText: NSAttributedString = NSAttributedString()
    private var checkpointSelectedRange: NSRange = NSRange(location: 0, length: 0)
    private var undoDeltas: [BSTextUndoDelta] = []
    private var redoDeltas: [BSTextUndoDelta] = []

    public var undoCount: Int { undoDeltas.count }
    public var redoCount: Int { redoDeltas.count }
    public var lastRecordedDelta: BSTextUndoDelta? { undoDeltas.last }

    public init(maximumUndoLevel: Int = 20) {
        self.maximumUndoLevel = max(1, maximumUndoLevel)
    }

    /// Replaces the baseline state and clears both undo and redo histories.
    public func reset(baseline: NSAttributedString, selectedRange: NSRange) {
        undoDeltas.removeAll()
        redoDeltas.removeAll()
        checkpointText = (baseline.copy() as? NSAttributedString) ?? NSAttributedString()
        checkpointSelectedRange = selectedRange
    }

    /// Clears only the redo stack (e.g. after a new edit).
    public func clearRedo() {
        redoDeltas.removeAll()
    }

    /// Records the minimal delta from the previous checkpoint to `currentText`.
    public func saveCheckpoint(currentText: NSAttributedString, selectedRange: NSRange) {
        guard let delta = BSTextUndoDelta.compute(
            from: checkpointText,
            to: currentText,
            beforeSelectedRange: checkpointSelectedRange,
            afterSelectedRange: selectedRange
        ) else {
            return
        }
        undoDeltas.append(delta)
        checkpointText = (currentText.copy() as? NSAttributedString) ?? NSAttributedString()
        checkpointSelectedRange = selectedRange
        trimIfNeeded()
    }

    public func canUndo(currentText: NSAttributedString) -> Bool {
        if !undoDeltas.isEmpty {
            return true
        }
        return !checkpointText.isEqual(to: currentText)
    }

    public func canRedo() -> Bool {
        return !redoDeltas.isEmpty
    }

    public func undo(
        currentText: NSAttributedString,
        currentSelectedRange: NSRange
    ) -> (text: NSAttributedString, selectedRange: NSRange)? {
        if let pending = BSTextUndoDelta.compute(
            from: checkpointText,
            to: currentText,
            beforeSelectedRange: checkpointSelectedRange,
            afterSelectedRange: currentSelectedRange
        ) {
            redoDeltas.append(pending)
            let restored = (checkpointText.copy() as? NSAttributedString) ?? checkpointText
            checkpointSelectedRange = pending.beforeSelectedRange
            trimIfNeeded()
            return (restored, pending.beforeSelectedRange)
        }

        guard let delta = undoDeltas.popLast(),
              let result = delta.applyUndo(to: currentText) else {
            return nil
        }
        redoDeltas.append(delta)
        checkpointText = (result.text.copy() as? NSAttributedString) ?? result.text
        checkpointSelectedRange = result.selectedRange
        trimIfNeeded()
        return result
    }

    public func redo(
        currentText: NSAttributedString,
        currentSelectedRange: NSRange
    ) -> (text: NSAttributedString, selectedRange: NSRange)? {
        guard let delta = redoDeltas.popLast(),
              let result = delta.applyRedo(to: currentText) else {
            return nil
        }
        undoDeltas.append(delta)
        checkpointText = (result.text.copy() as? NSAttributedString) ?? result.text
        checkpointSelectedRange = result.selectedRange
        trimIfNeeded()
        return result
    }

    private func trimIfNeeded() {
        let limit = max(1, maximumUndoLevel)
        if undoDeltas.count > limit {
            undoDeltas.removeFirst(undoDeltas.count - limit)
        }
        if redoDeltas.count > limit {
            redoDeltas.removeFirst(redoDeltas.count - limit)
        }
    }
}
