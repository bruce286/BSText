//
//  BSIncrementalUndoCoordinator.swift
//  BSTextEditor
//
//  Coalescing delta-based undo/redo coordinator bridged directly to `UIResponder.undoManager`.
//

import Foundation
import BSTextCore

/// Classifies editor mutations for undo group coalescing.
public enum BSUndoEditKind: Sendable, Hashable {
    case typing
    case delete
    case paste
    case format
    case programmatic
}

/// Manages coalesced delta-based undo/redo transactions and bridges to a dedicated `UndoManager`.
@MainActor
public final class BSIncrementalUndoCoordinator {
    public let systemUndoManager: UndoManager

    public var coalesceInterval: TimeInterval = 0.45
    public var maxCoalescedCharacters: Int = 64
    public var maximumUndoLevel: Int {
        didSet {
            maximumUndoLevel = max(1, maximumUndoLevel)
            trimIfNeeded()
        }
    }

    internal var onSystemUndo: (() -> Void)?
    internal var onSystemRedo: (() -> Void)?

    private var undoDeltas: [BSTextUndoDelta] = []
    private var redoDeltas: [BSTextUndoDelta] = []

    private var openGroupKind: BSUndoEditKind?
    private var openGroupLastTimestamp: TimeInterval = 0
    private var openGroupStartText: NSAttributedString?
    private var openGroupStartSelectedRange: NSRange = NSRange(location: 0, length: 0)
    private var openGroupCharCount: Int = 0

    private var compositionBaselineText: NSAttributedString?
    private var compositionBaselineSelectedRange: NSRange?
    private var isComposingMarkedText = false

    private var baselineText: NSAttributedString = NSAttributedString()
    private var baselineSelectedRange: NSRange = NSRange(location: 0, length: 0)

    private var isSyncingSystemUndo = false

    public var undoCount: Int { undoDeltas.count }
    public var redoCount: Int { redoDeltas.count }

    public init(maximumUndoLevel: Int = 20, coalesceInterval: TimeInterval = 0.45, maxCoalescedCharacters: Int = 64) {
        let manager = UndoManager()
        manager.groupsByEvent = false
        self.systemUndoManager = manager
        self.maximumUndoLevel = max(1, maximumUndoLevel)
        self.coalesceInterval = max(0, coalesceInterval)
        self.maxCoalescedCharacters = max(1, maxCoalescedCharacters)
    }

    public func reset(baseline: NSAttributedString, selectedRange: NSRange) {
        undoDeltas.removeAll()
        redoDeltas.removeAll()
        clearOpenGroup()
        compositionBaselineText = nil
        compositionBaselineSelectedRange = nil
        isComposingMarkedText = false
        baselineText = (baseline.copy() as? NSAttributedString) ?? NSAttributedString()
        baselineSelectedRange = selectedRange
        isSyncingSystemUndo = true
        systemUndoManager.removeAllActions()
        isSyncingSystemUndo = false
    }

    public func sealCurrentGroup() {
        clearOpenGroup()
    }

    public func beginMarkedComposition(baseline: NSAttributedString, selectedRange: NSRange) {
        guard !isComposingMarkedText else { return }
        sealCurrentGroup()
        compositionBaselineText = (baseline.copy() as? NSAttributedString) ?? NSAttributedString()
        compositionBaselineSelectedRange = selectedRange
        isComposingMarkedText = true
    }

    public func commitMarkedComposition(currentText: NSAttributedString, selectedRange: NSRange) {
        guard isComposingMarkedText else { return }
        let beforeText = compositionBaselineText ?? baselineText
        let beforeRange = compositionBaselineSelectedRange ?? baselineSelectedRange
        isComposingMarkedText = false
        compositionBaselineText = nil
        compositionBaselineSelectedRange = nil

        guard let delta = BSTextUndoDelta.compute(
            from: beforeText,
            to: currentText,
            beforeSelectedRange: beforeRange,
            afterSelectedRange: selectedRange
        ) else {
            return
        }
        redoDeltas.removeAll()
        undoDeltas.append(delta)
        baselineText = (currentText.copy() as? NSAttributedString) ?? NSAttributedString()
        baselineSelectedRange = selectedRange
        trimIfNeeded()
        registerSystemUndoAction()
    }

    public func recordEdit(
        kind: BSUndoEditKind,
        beforeText: NSAttributedString,
        afterText: NSAttributedString,
        beforeSelectedRange: NSRange,
        afterSelectedRange: NSRange,
        timestamp: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        if isComposingMarkedText {
            return
        }

        guard let rawDelta = BSTextUndoDelta.compute(
            from: beforeText,
            to: afterText,
            beforeSelectedRange: beforeSelectedRange,
            afterSelectedRange: afterSelectedRange
        ) else {
            return
        }

        let containsNewline = rawDelta.newSubstring.string.contains("\n") || rawDelta.newSubstring.string.contains("\r")
        let deltaChars = max(rawDelta.oldSubstring.length, rawDelta.newSubstring.length)
        let isCoalescableKind = (kind == .typing && !containsNewline) || kind == .delete

        let canCoalesce: Bool
        if isCoalescableKind,
           let openKind = openGroupKind,
           openKind == kind,
           openGroupStartText != nil,
           !undoDeltas.isEmpty,
           coalesceInterval > 0,
           (timestamp - openGroupLastTimestamp) <= coalesceInterval,
           (openGroupCharCount + deltaChars) <= maxCoalescedCharacters {
            canCoalesce = true
        } else {
            canCoalesce = false
        }

        redoDeltas.removeAll()

        if canCoalesce, let groupStart = openGroupStartText {
            if let merged = BSTextUndoDelta.compute(
                from: groupStart,
                to: afterText,
                beforeSelectedRange: openGroupStartSelectedRange,
                afterSelectedRange: afterSelectedRange
            ) {
                undoDeltas[undoDeltas.count - 1] = merged
                openGroupLastTimestamp = timestamp
                openGroupCharCount += deltaChars
            } else {
                // Edit reverted back to the group baseline (e.g. type then backspace).
                undoDeltas.removeLast()
                clearOpenGroup()
            }
        } else {
            undoDeltas.append(rawDelta)
            if isCoalescableKind && coalesceInterval > 0 {
                openGroupKind = kind
                openGroupLastTimestamp = timestamp
                openGroupStartText = (beforeText.copy() as? NSAttributedString) ?? beforeText
                openGroupStartSelectedRange = beforeSelectedRange
                openGroupCharCount = deltaChars
            } else {
                clearOpenGroup()
            }
            registerSystemUndoAction()
        }

        baselineText = (afterText.copy() as? NSAttributedString) ?? NSAttributedString()
        baselineSelectedRange = afterSelectedRange
        trimIfNeeded()
    }

    public func canUndo(currentText: NSAttributedString) -> Bool {
        if !undoDeltas.isEmpty {
            return true
        }
        return !baselineText.isEqual(to: currentText)
    }

    public func canRedo() -> Bool {
        return !redoDeltas.isEmpty
    }

    public func undo(
        currentText: NSAttributedString,
        currentSelectedRange: NSRange
    ) -> (text: NSAttributedString, selectedRange: NSRange)? {
        sealCurrentGroup()

        if isComposingMarkedText {
            isComposingMarkedText = false
            let restored = (compositionBaselineText?.copy() as? NSAttributedString) ?? baselineText
            let range = compositionBaselineSelectedRange ?? baselineSelectedRange
            compositionBaselineText = nil
            compositionBaselineSelectedRange = nil
            baselineText = restored
            baselineSelectedRange = range
            return (restored, range)
        }

        guard let delta = undoDeltas.popLast() else {
            if !baselineText.isEqual(to: currentText),
               let pending = BSTextUndoDelta.compute(
                   from: baselineText,
                   to: currentText,
                   beforeSelectedRange: baselineSelectedRange,
                   afterSelectedRange: currentSelectedRange
               ) {
                redoDeltas.append(pending)
                let restored = (baselineText.copy() as? NSAttributedString) ?? baselineText
                let range = baselineSelectedRange
                trimIfNeeded()
                registerSystemRedoAction()
                return (restored, range)
            }
            return nil
        }

        guard let result = delta.applyUndo(to: currentText) else {
            return nil
        }
        redoDeltas.append(delta)
        baselineText = (result.text.copy() as? NSAttributedString) ?? result.text
        baselineSelectedRange = result.selectedRange
        trimIfNeeded()
        registerSystemRedoAction()
        return result
    }

    public func redo(
        currentText: NSAttributedString,
        currentSelectedRange: NSRange
    ) -> (text: NSAttributedString, selectedRange: NSRange)? {
        sealCurrentGroup()
        guard let delta = redoDeltas.popLast(),
              let result = delta.applyRedo(to: currentText) else {
            return nil
        }
        undoDeltas.append(delta)
        baselineText = (result.text.copy() as? NSAttributedString) ?? result.text
        baselineSelectedRange = result.selectedRange
        trimIfNeeded()
        registerSystemUndoAction()
        return result
    }

    private func clearOpenGroup() {
        openGroupKind = nil
        openGroupLastTimestamp = 0
        openGroupStartText = nil
        openGroupStartSelectedRange = NSRange(location: 0, length: 0)
        openGroupCharCount = 0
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

    private func registerSystemUndoAction() {
        guard !isSyncingSystemUndo else { return }
        isSyncingSystemUndo = true
        defer { isSyncingSystemUndo = false }
        systemUndoManager.beginUndoGrouping()
        systemUndoManager.registerUndo(withTarget: self) { target in
            guard !target.isSyncingSystemUndo else { return }
            target.isSyncingSystemUndo = true
            defer { target.isSyncingSystemUndo = false }
            target.onSystemUndo?()
        }
        systemUndoManager.endUndoGrouping()
    }

    private func registerSystemRedoAction() {
        guard !isSyncingSystemUndo else { return }
        isSyncingSystemUndo = true
        defer { isSyncingSystemUndo = false }
        systemUndoManager.beginUndoGrouping()
        systemUndoManager.registerUndo(withTarget: self) { target in
            guard !target.isSyncingSystemUndo else { return }
            target.isSyncingSystemUndo = true
            defer { target.isSyncingSystemUndo = false }
            target.onSystemRedo?()
        }
        systemUndoManager.endUndoGrouping()
    }
}
