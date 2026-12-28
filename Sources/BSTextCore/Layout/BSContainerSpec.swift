//
//  BSContainerSpec.swift
//  BSTextCore
//
//  Immutable, Sendable value descriptor for text container geometry and truncation rules.
//

import Foundation
import CoreGraphics
import os

/// Value-type container specification used by `BSParagraphLayoutEngine` and `BSLayoutCache`.
public struct BSContainerSpec: Hashable, Sendable {
    public static let maxSize = CGSize(width: 0x100000, height: 0x100000)

    private struct PathState {
        var path: CGPath?
        var exclusionPaths: [CGPath]
    }

    public var size: CGSize
    public var insets: BSTextEdgeInsets
    public var pathLineWidth: CGFloat
    public var pathFillEvenOdd: Bool
    public var isVerticalForm: Bool
    public var maximumNumberOfRows: Int
    public var truncationType: TextTruncationType
    public var fixedLineHeight: CGFloat?
    public var truncationTokenFingerprint: UInt64

    private var pathStorage: OSAllocatedUnfairLock<PathState>

    public var path: CGPath? {
        get {
            pathStorage.withLockUnchecked { $0.path }
        }
        set {
            let copied = newValue?.copy()
            let currentExclusions = pathStorage.withLockUnchecked { $0.exclusionPaths }
            pathStorage = OSAllocatedUnfairLock(uncheckedState: PathState(path: copied, exclusionPaths: currentExclusions))
        }
    }

    public var exclusionPaths: [CGPath] {
        get {
            pathStorage.withLockUnchecked { $0.exclusionPaths }
        }
        set {
            let copiedExclusions = newValue.compactMap { $0.copy() }
            let currentPath = pathStorage.withLockUnchecked { $0.path }
            pathStorage = OSAllocatedUnfairLock(uncheckedState: PathState(path: currentPath, exclusionPaths: copiedExclusions))
        }
    }

    public var isRectangularHorizontal: Bool {
        let state = pathStorage.withLockUnchecked { $0 }
        return state.path == nil && state.exclusionPaths.isEmpty && !isVerticalForm && fixedLineHeight == nil
    }

    public init(
        size: CGSize = BSContainerSpec.maxSize,
        insets: BSTextEdgeInsets = .zero,
        path: CGPath? = nil,
        exclusionPaths: [CGPath] = [],
        pathLineWidth: CGFloat = 0,
        pathFillEvenOdd: Bool = true,
        isVerticalForm: Bool = false,
        maximumNumberOfRows: Int = 0,
        truncationType: TextTruncationType = .none,
        fixedLineHeight: CGFloat? = nil,
        truncationTokenFingerprint: UInt64 = 0
    ) {
        self.size = CGSize(
            width: min(max(0, size.width), Self.maxSize.width),
            height: min(max(0, size.height), Self.maxSize.height)
        )
        self.insets = BSTextEdgeInsets(
            top: max(0, insets.top),
            left: max(0, insets.left),
            bottom: max(0, insets.bottom),
            right: max(0, insets.right)
        )
        self.pathLineWidth = pathLineWidth
        self.pathFillEvenOdd = pathFillEvenOdd
        self.isVerticalForm = isVerticalForm
        self.maximumNumberOfRows = max(0, maximumNumberOfRows)
        self.truncationType = truncationType
        self.fixedLineHeight = fixedLineHeight
        self.truncationTokenFingerprint = truncationTokenFingerprint
        let copiedPath = path?.copy()
        let copiedExclusions = exclusionPaths.compactMap { $0.copy() }
        self.pathStorage = OSAllocatedUnfairLock(uncheckedState: PathState(path: copiedPath, exclusionPaths: copiedExclusions))
    }

    public static func == (lhs: BSContainerSpec, rhs: BSContainerSpec) -> Bool {
        guard lhs.size == rhs.size,
              lhs.insets == rhs.insets,
              lhs.pathLineWidth == rhs.pathLineWidth,
              lhs.pathFillEvenOdd == rhs.pathFillEvenOdd,
              lhs.isVerticalForm == rhs.isVerticalForm,
              lhs.maximumNumberOfRows == rhs.maximumNumberOfRows,
              lhs.truncationType == rhs.truncationType,
              lhs.fixedLineHeight == rhs.fixedLineHeight,
              lhs.truncationTokenFingerprint == rhs.truncationTokenFingerprint else {
            return false
        }
        let ls = lhs.pathStorage.withLockUnchecked { $0 }
        let rs = rhs.pathStorage.withLockUnchecked { $0 }
        guard ls.path == rs.path else { return false }
        guard ls.exclusionPaths.count == rs.exclusionPaths.count else { return false }
        for (a, b) in zip(ls.exclusionPaths, rs.exclusionPaths) where a != b {
            return false
        }
        return true
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(size.width)
        hasher.combine(size.height)
        hasher.combine(insets)
        hasher.combine(pathLineWidth)
        hasher.combine(pathFillEvenOdd)
        hasher.combine(isVerticalForm)
        hasher.combine(maximumNumberOfRows)
        hasher.combine(truncationType.rawValue)
        hasher.combine(fixedLineHeight)
        hasher.combine(truncationTokenFingerprint)
        let state = pathStorage.withLockUnchecked { $0 }
        if let path = state.path {
            hasher.combine(true)
            Self.hashPath(path, into: &hasher)
        } else {
            hasher.combine(false)
        }
        hasher.combine(state.exclusionPaths.count)
        for p in state.exclusionPaths {
            Self.hashPath(p, into: &hasher)
        }
    }

    private static func hashPath(_ path: CGPath, into hasher: inout Hasher) {
        let bbox = path.boundingBoxOfPath
        hasher.combine(bbox.origin.x)
        hasher.combine(bbox.origin.y)
        hasher.combine(bbox.size.width)
        hasher.combine(bbox.size.height)
        var elementCount = 0
        var signature: UInt64 = 1469598103934665603
        path.applyWithBlock { elementPtr in
            let el = elementPtr.pointee
            elementCount += 1
            signature ^= UInt64(el.type.rawValue)
            signature &*= 1099511628211
            switch el.type {
            case .moveToPoint, .addLineToPoint:
                signature ^= UInt64(el.points[0].x.bitPattern)
                signature &*= 1099511628211
                signature ^= UInt64(el.points[0].y.bitPattern)
                signature &*= 1099511628211
            case .addQuadCurveToPoint:
                for i in 0..<2 {
                    signature ^= UInt64(el.points[i].x.bitPattern)
                    signature ^= UInt64(el.points[i].y.bitPattern)
                }
            case .addCurveToPoint:
                for i in 0..<3 {
                    signature ^= UInt64(el.points[i].x.bitPattern)
                    signature ^= UInt64(el.points[i].y.bitPattern)
                }
            case .closeSubpath:
                break
            @unknown default:
                break
            }
        }
        hasher.combine(elementCount)
        hasher.combine(signature)
    }
}
