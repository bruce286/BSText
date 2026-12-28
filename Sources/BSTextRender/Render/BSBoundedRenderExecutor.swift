//
//  BSBoundedRenderExecutor.swift
//  BSTextRender
//
//  Bounded cooperative render executor with priority ordering and cancellation drop-in-place.
//

import Foundation
import os

/// Scheduling priority for background text rendering tasks.
public enum BSRenderTaskPriority: Int, Comparable, Sendable {
    case background = 0
    case prefetch = 1
    case userVisible = 2

    public static func < (lhs: BSRenderTaskPriority, rhs: BSRenderTaskPriority) -> Bool {
        return lhs.rawValue < rhs.rawValue
    }
}

/// Lock-backed cooperative cancellation token for `BSBoundedRenderExecutor`.
public final class BSRenderTaskToken: Sendable {
    private let cancelled = OSAllocatedUnfairLock<Bool>(initialState: false)

    public init() {}

    public var isCancelled: Bool {
        cancelled.withLock { $0 }
    }

    public func cancel() {
        cancelled.withLock { $0 = true }
    }
}

/// Actor-backed bounded concurrency executor replacing legacy unbounded GCD serial queues.
/// - Limits concurrent render work to `BSRenderConfiguration.maxConcurrentRenderTasks`.
/// - Dequeues higher priorities first; for `.userVisible`, newer submissions run ahead of stale ones (LIFO)
///   to avoid head-of-line blocking during rapid scrolling.
/// - Drops cancelled entries in-place before occupying an execution slot.
public actor BSBoundedRenderExecutor {
    public static let shared = BSBoundedRenderExecutor()

    private struct PendingItem: Sendable {
        let sequence: UInt64
        let priority: BSRenderTaskPriority
        let token: BSRenderTaskToken
        let operation: @Sendable (BSRenderTaskToken) -> Void
    }

    private let depthTracker = OSAllocatedUnfairLock<Int>(initialState: 0)
    private var pending: [PendingItem] = []
    private var activeCount: Int = 0
    private var nextSequence: UInt64 = 0

    public init() {}

    /// Approximate pending + queued task depth safe to read synchronously from telemetry.
    public nonisolated var approximateQueueDepth: Int {
        depthTracker.withLock { $0 }
    }

    /// Enqueues a render operation synchronously from any isolation context.
    @discardableResult
    public nonisolated func enqueue(
        priority: BSRenderTaskPriority = .userVisible,
        token: BSRenderTaskToken = BSRenderTaskToken(),
        operation: @escaping @Sendable (BSRenderTaskToken) -> Void
    ) -> BSRenderTaskToken {
        depthTracker.withLock { $0 += 1 }
        Task(priority: Self.taskPriority(for: priority)) { [weak self] in
            guard let self = self else {
                token.cancel()
                return
            }
            await self.submit(priority: priority, token: token, operation: operation)
        }
        return token
    }

    private func submit(
        priority: BSRenderTaskPriority,
        token: BSRenderTaskToken,
        operation: @escaping @Sendable (BSRenderTaskToken) -> Void
    ) {
        if token.isCancelled {
            decrementDepth()
            return
        }
        nextSequence &+= 1
        pending.append(PendingItem(sequence: nextSequence, priority: priority, token: token, operation: operation))
        drainIfPossible()
    }

    private func drainIfPossible() {
        let maxConcurrency = max(1, BSRenderConfiguration.maxConcurrentRenderTasks)
        while activeCount < maxConcurrency {
            // Drop cancelled entries in-place without consuming execution slots.
            if let cancelledIndex = pending.firstIndex(where: { $0.token.isCancelled }) {
                pending.remove(at: cancelledIndex)
                decrementDepth()
                continue
            }
            guard let bestIndex = nextPendingIndex() else {
                break
            }
            let item = pending.remove(at: bestIndex)
            activeCount += 1
            let taskPriority = Self.taskPriority(for: item.priority)
            Task.detached(priority: taskPriority) { [weak self] in
                if !item.token.isCancelled {
                    item.operation(item.token)
                }
                await self?.taskDidFinish()
            }
        }
    }

    private func taskDidFinish() {
        activeCount = max(0, activeCount - 1)
        decrementDepth()
        drainIfPossible()
    }

    private func decrementDepth() {
        depthTracker.withLock { $0 = max(0, $0 - 1) }
    }

    private func nextPendingIndex() -> Int? {
        guard !pending.isEmpty else { return nil }
        var best = 0
        for idx in 1..<pending.count {
            let candidate = pending[idx]
            let current = pending[best]
            if candidate.priority > current.priority {
                best = idx
            } else if candidate.priority == current.priority {
                if candidate.priority == .userVisible {
                    // LIFO for user-visible frames prevents rapid scroll head-of-line blocking.
                    if candidate.sequence > current.sequence {
                        best = idx
                    }
                } else {
                    if candidate.sequence < current.sequence {
                        best = idx
                    }
                }
            }
        }
        return best
    }

    private static func taskPriority(for priority: BSRenderTaskPriority) -> TaskPriority {
        switch priority {
        case .userVisible: return .userInitiated
        case .prefetch: return .utility
        case .background: return .background
        }
    }
}
