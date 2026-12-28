//
//  BSDisplayCommitCoordinator.swift
//  BSTextRender
//
//  60-120 Hz ProMotion CADisplayLink commit coalescer with headless fallback for XCTest.
//

import Foundation
import QuartzCore
import UIKit
import os

@MainActor
private final class BSDisplayLinkProxy: NSObject {
    weak var owner: BSDisplayCommitCoordinator?

    init(owner: BSDisplayCommitCoordinator) {
        self.owner = owner
        super.init()
    }

    @objc func tick(_ sender: CADisplayLink) {
        owner?.flushPendingCommitsNow()
    }
}

/// Coalesces per-frame layout/display commits across views and labels using a single shared
/// `CADisplayLink` configured for 60-120 Hz ProMotion. Automatically pauses when idle and schedules
/// a one-shot main-queue fallback so headless XCTest runs without a window VSync still flush.
@MainActor
public final class BSDisplayCommitCoordinator {
    public static let shared = BSDisplayCommitCoordinator()

    private struct Entry {
        weak var host: AnyObject?
        let action: @MainActor () -> Void
    }

    private var pending: [ObjectIdentifier: Entry] = [:]
    private let displayLinkStorage = OSAllocatedUnfairLock<CADisplayLink?>(uncheckedState: nil)
    private var displayLink: CADisplayLink? {
        get { displayLinkStorage.withLockUnchecked { $0 } }
        set { displayLinkStorage.withLockUnchecked { $0 = newValue } }
    }
    private var fallbackScheduled = false

    public init() {}

    /// Schedules a coalesced commit keyed by `id`. A newer call for the same `id` replaces the prior action.
    public func schedule(id: ObjectIdentifier, host: AnyObject, action: @escaping @MainActor () -> Void) {
        pending[id] = Entry(host: host, action: action)
        ensureDisplayLinkActive()
        scheduleFallbackIfNeeded()
    }

    /// Immediately executes all pending commits (for synchronous flush / testing).
    public func flushPendingCommitsNow() {
        fallbackScheduled = false
        guard !pending.isEmpty else {
            displayLink?.isPaused = true
            return
        }
        let snapshot = pending
        pending.removeAll(keepingCapacity: true)
        displayLink?.isPaused = true
        for entry in snapshot.values {
            guard entry.host != nil else { continue }
            entry.action()
        }
    }

    private func ensureDisplayLinkActive() {
        if let link = displayLink {
            link.isPaused = false
            return
        }
        let proxy = BSDisplayLinkProxy(owner: self)
        let link = CADisplayLink(target: proxy, selector: #selector(BSDisplayLinkProxy.tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        link.isPaused = false
        displayLink = link
    }

    private func scheduleFallbackIfNeeded() {
        guard !fallbackScheduled else { return }
        fallbackScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.flushPendingCommitsNow()
        }
    }

    deinit {
        displayLinkStorage.withLockUnchecked { link in
            link?.invalidate()
            link = nil
        }
    }
}
