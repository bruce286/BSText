//
//  TextContainer.swift
//  BSText
//
//  Created by BlueSky on 2018/12/5.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import BSTextCore
import UIKit
import os


@inline(__always) package func textClipCGSize(_ size: CGSize) -> CGSize {
    var size = size
    if size.width > TextContainer.textContainerMaxSize.width {
        size.width = TextContainer.textContainerMaxSize.width
    }
    if size.height > TextContainer.textContainerMaxSize.height {
        size.height = TextContainer.textContainerMaxSize.height
    }
    return size
}

@inline(__always) internal func UIEdgeInsetRotateVertical(insets: UIEdgeInsets) -> UIEdgeInsets {
    var one = UIEdgeInsets.zero
    one.top = insets.left
    one.left = insets.bottom
    one.bottom = insets.right
    one.right = insets.top
    return one
}

/**
 The TextContainer class defines a region in which text is laid out.
 TextLayout class uses one or more TextContainer objects to generate layouts.
 
 A TextContainer defines rectangular regions (`size` and `insets`) or
 nonrectangular shapes (`path`), and you can define exclusion paths inside the
 text container's bounding rectangle so that text flows around the exclusion
 path as it is laid out.
 
 All methods in this class is thread-safe.
 
 Example:
 
 ┌─────────────────────────────┐  <------- container
 │                             │
 │    asdfasdfasdfasdfasdfa   <------------ container insets
 │    asdfasdfa   asdfasdfa    │
 │    asdfas         asdasd    │
 │    asdfa        <----------------------- container exclusion path
 │    asdfas         adfasd    │
 │    asdfasdfa   asdfasdfa    │
 │    asdfasdfasdfasdfasdfa    │
 │                             │
 └─────────────────────────────┘
 */
public final class TextContainer: NSObject, NSCoding, NSCopying, NSSecureCoding, Sendable {

    private struct Storage {
        var size = CGSize.zero
        var insets = UIEdgeInsets.zero
        var path: UIBezierPath?
        var exclusionPaths: [UIBezierPath]?
        var pathLineWidth: CGFloat = 0
        var pathFillEvenOdd = true
        var isVerticalForm = false
        var maximumNumberOfRows: Int = 0
        var truncationType = TextTruncationType.none
        var truncationToken: NSAttributedString?
        var linePositionModifier: TextLinePositionModifier?
        var readonly = false
    }

    private let storage = OSAllocatedUnfairLock<Storage>(uncheckedState: Storage())

    /**
     The max text container size in layout.
     */
    @objc public static let textContainerMaxSize = CGSize(width: 0x100000, height: 0x100000)

    /// The constrained size. (if the size is larger than TextContainerMaxSize, it will be clipped)
    @objc public var size: CGSize {
        set {
            storage.withLockUnchecked { s in
                if s.readonly {
                    fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
                }
                if s.path == nil {
                    s.size = textClipCGSize(newValue)
                }
            }
        }
        get {
            storage.withLockUnchecked { $0.size }
        }
    }

    /// The insets for constrained size. The inset value should not be negative. Default is UIEdgeInsetsZero.
    @objc public var insets: UIEdgeInsets {
        set {
            storage.withLockUnchecked { s in
                if s.readonly {
                    fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
                }
                if s.path == nil {
                    var i = newValue
                    if i.top < 0 { i.top = 0 }
                    if i.left < 0 { i.left = 0 }
                    if i.bottom < 0 { i.bottom = 0 }
                    if i.right < 0 { i.right = 0 }
                    s.insets = i
                }
            }
        }
        get {
            storage.withLockUnchecked { $0.insets }
        }
    }

    /// Custom constrained path. Set this property to ignore `size` and `insets`. Default is nil.
    @objc public var path: UIBezierPath? {
        set {
            storage.withLockUnchecked { s in
                if s.readonly {
                    fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
                }
                s.path = newValue?.copy() as? UIBezierPath
                if let p = s.path {
                    let bounds = p.bounds
                    var size = bounds.size
                    var insets = UIEdgeInsets.zero
                    if bounds.origin.x < 0 { size.width += bounds.origin.x }
                    if bounds.origin.x > 0 { insets.left = bounds.origin.x }
                    if bounds.origin.y < 0 { size.height += bounds.origin.y }
                    if bounds.origin.y > 0 { insets.top = bounds.origin.y }
                    s.size = size
                    s.insets = insets
                }
            }
        }
        get {
            storage.withLockUnchecked { $0.path }
        }
    }

    /// An array of `UIBezierPath` for path exclusion. Default is nil.
    @objc public var exclusionPaths: [UIBezierPath]? {
        set {
            storage.withLockUnchecked { s in
                if s.readonly {
                    fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
                }
                s.exclusionPaths = newValue
            }
        }
        get {
            storage.withLockUnchecked { $0.exclusionPaths }
        }
    }

    /// Path line width. Default is 0;
    @objc public var pathLineWidth: CGFloat {
        set {
            storage.withLockUnchecked { s in
                if s.readonly {
                    fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
                }
                s.pathLineWidth = newValue
            }
        }
        get {
            storage.withLockUnchecked { $0.pathLineWidth }
        }
    }

    /// YES:(PathFillEvenOdd) Text is filled in the area that would be painted if the path were given to CGContextEOFillPath.
    /// NO: (PathFillWindingNumber) Text is fill in the area that would be painted if the path were given to CGContextFillPath.
    /// Default is YES;
    @objc public var pathFillEvenOdd: Bool {
        set {
            storage.withLockUnchecked { s in
                if s.readonly {
                    fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
                }
                s.pathFillEvenOdd = newValue
            }
        }
        get {
            storage.withLockUnchecked { $0.pathFillEvenOdd }
        }
    }

    /// Whether the text is vertical form (may used for CJK text layout). Default is NO.
    @objc public var isVerticalForm: Bool {
        set {
            storage.withLockUnchecked { s in
                if s.readonly {
                    fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
                }
                s.isVerticalForm = newValue
            }
        }
        get {
            storage.withLockUnchecked { $0.isVerticalForm }
        }
    }

    /// Maximum number of rows, 0 means no limit. Default is 0.
    @objc public var maximumNumberOfRows: Int {
        set {
            storage.withLockUnchecked { s in
                if s.readonly {
                    fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
                }
                s.maximumNumberOfRows = newValue
            }
        }
        get {
            storage.withLockUnchecked { $0.maximumNumberOfRows }
        }
    }

    /// The line truncation type, default is none.
    @objc public var truncationType: TextTruncationType {
        set {
            storage.withLockUnchecked { s in
                if s.readonly {
                    fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
                }
                s.truncationType = newValue
            }
        }
        get {
            storage.withLockUnchecked { $0.truncationType }
        }
    }

    /// The truncation token. If nil, the layout will use "…" instead. Default is nil.
    @objc public var truncationToken: NSAttributedString? {
        set {
            storage.withLockUnchecked { s in
                if s.readonly {
                    fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
                }
                s.truncationToken = newValue?.copy() as? NSAttributedString
            }
        }
        get {
            storage.withLockUnchecked { $0.truncationToken }
        }
    }

    /// This modifier is applied to the lines before the layout is completed,
    /// give you a chance to modify the line position. Default is nil.
    @objc public var linePositionModifier: TextLinePositionModifier? {
        set {
            storage.withLockUnchecked { s in
                if s.readonly {
                    fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
                }
                s.linePositionModifier = newValue?.copy() as? TextLinePositionModifier
            }
        }
        get {
            storage.withLockUnchecked { $0.linePositionModifier }
        }
    }

    ///< used only in TextLayout.implementation
    package var readonly: Bool {
        get { storage.withLockUnchecked { $0.readonly } }
        set { storage.withLockUnchecked { $0.readonly = newValue } }
    }

    /// Creates a container with the specified size. @param size The size.
    @objc(containerWithSize:)
    public class func container(with size: CGSize) -> TextContainer {
        return container(with: size, insets: UIEdgeInsets.zero)
    }

    /// Creates a container with the specified size and insets. @param size The size. @param insets The text insets.
    @objc(containerWithSize:insets:)
    public class func container(with size: CGSize, insets: UIEdgeInsets) -> TextContainer {
        let one = TextContainer()
        one.size = textClipCGSize(size)
        one.insets = insets
        return one
    }

    /// Creates a container with the specified path. @param path The path.
    @objc(containerWithPath:)
    public class func container(with path: UIBezierPath?) -> TextContainer {
        let one = TextContainer()
        one.path = path
        return one
    }

    // MARK: - NSCopying
    public func copy(with zone: NSZone? = nil) -> Any {
        let snapshot = storage.withLockUnchecked { s in
            Storage(
                size: s.size,
                insets: s.insets,
                path: s.path?.copy() as? UIBezierPath,
                exclusionPaths: s.exclusionPaths?.compactMap { $0.copy() as? UIBezierPath },
                pathLineWidth: s.pathLineWidth,
                pathFillEvenOdd: s.pathFillEvenOdd,
                isVerticalForm: s.isVerticalForm,
                maximumNumberOfRows: s.maximumNumberOfRows,
                truncationType: s.truncationType,
                truncationToken: s.truncationToken?.copy() as? NSAttributedString,
                linePositionModifier: s.linePositionModifier?.copy(with: zone) as? TextLinePositionModifier,
                readonly: false
            )
        }
        let one = TextContainer()
        one.storage.withLockUnchecked { $0 = snapshot }
        return one
    }

    override public func mutableCopy() -> Any {
        return self.copy()
    }

    // MARK: - NSCoding
    @objc public func encode(with aCoder: NSCoder) {
        let s = storage.withLockUnchecked { $0 }
        aCoder.encode(s.size, forKey: "size")
        aCoder.encode(s.insets, forKey: "insets")
        aCoder.encode(s.path, forKey: "path")
        aCoder.encode(s.exclusionPaths, forKey: "exclusionPaths")
        aCoder.encode(Float(s.pathLineWidth), forKey: "pathLineWidth")
        aCoder.encode(s.pathFillEvenOdd, forKey: "pathFillEvenOdd")
        aCoder.encode(s.isVerticalForm, forKey: "isVerticalForm")
        aCoder.encode(s.maximumNumberOfRows, forKey: "maximumNumberOfRows")
        aCoder.encode(s.truncationType.rawValue, forKey: "truncationType")
        aCoder.encode(s.truncationToken, forKey: "truncationToken")
        if s.linePositionModifier?.responds(to: #selector(self.encode(with:))) ?? false {
            aCoder.encode(s.linePositionModifier, forKey: "linePositionModifier")
        }
    }

    required convenience public init?(coder aDecoder: NSCoder) {
        self.init()
        var s = Storage()
        s.size = aDecoder.decodeCGSize(forKey: "size")
        s.insets = aDecoder.decodeUIEdgeInsets(forKey: "insets")
        s.path = aDecoder.decodeObject(of: UIBezierPath.self, forKey: "path")
        s.exclusionPaths = aDecoder.decodeObject(of: [NSArray.self, UIBezierPath.self], forKey: "exclusionPaths") as? [UIBezierPath]
        s.pathFillEvenOdd = aDecoder.decodeBool(forKey: "pathFillEvenOdd")
        s.pathLineWidth = CGFloat(aDecoder.decodeFloat(forKey: "pathLineWidth"))
        s.isVerticalForm = aDecoder.decodeBool(forKey: "isVerticalForm")
        s.maximumNumberOfRows = aDecoder.decodeInteger(forKey: "maximumNumberOfRows")
        s.truncationType = TextTruncationType(rawValue: aDecoder.decodeInteger(forKey: "truncationType")) ?? .none
        s.truncationToken = aDecoder.decodeObject(of: BSTextCoreArchiverRegistry.allowedClassesSnapshot(), forKey: "truncationToken") as? NSAttributedString
        if aDecoder.requiresSecureCoding {
            s.linePositionModifier = aDecoder.decodeObject(of: BSTextCoreArchiverRegistry.allowedClassesSnapshot(), forKey: "linePositionModifier") as? TextLinePositionModifier
        } else {
            s.linePositionModifier = aDecoder.decodeObject(forKey: "linePositionModifier") as? TextLinePositionModifier
        }
        storage.withLockUnchecked { $0 = s }
    }
    
    // MARK: - NSSecureCoding
    public static var supportsSecureCoding: Bool {
        return true
    }

    /// Exports an immutable `BSContainerSpec` snapshot suitable for `BSParagraphLayoutEngine` and `BSLayoutCache`.
    public func toContainerSpec() -> BSContainerSpec {
        let s = storage.withLockUnchecked { $0 }
        let fixedHeight = (s.linePositionModifier as? TextLinePositionSimpleModifier)?.fixedLineHeight
        var fingerprint: UInt64 = 0
        if let token = s.truncationToken {
            var hasher = Hasher()
            hasher.combine(token.length)
            hasher.combine(token.string)
            hasher.combine(token.hash)
            fingerprint = UInt64(bitPattern: Int64(hasher.finalize()))
        }
        return BSContainerSpec(
            size: s.size,
            insets: s.insets.bs_edgeInsets,
            path: s.path?.cgPath,
            exclusionPaths: s.exclusionPaths?.map(\.cgPath) ?? [],
            pathLineWidth: s.pathLineWidth,
            pathFillEvenOdd: s.pathFillEvenOdd,
            isVerticalForm: s.isVerticalForm,
            maximumNumberOfRows: s.maximumNumberOfRows,
            truncationType: s.truncationType,
            fixedLineHeight: fixedHeight,
            truncationTokenFingerprint: fingerprint
        )
    }
}

/**
 The TextLinePositionModifier protocol declares the required method to modify
 the line position in text layout progress. See `TextLinePositionSimpleModifier` for example.
 */
@objc public protocol TextLinePositionModifier: NSObjectProtocol, NSCopying {
    /**
     This method will called before layout is completed. The method should be thread-safe.
     @param lines     An array of TextLine.
     @param text      The full text.
     @param container The layout container.
     */
    func modifyLines(_ lines: [TextLine]?, fromText text: NSAttributedString?, in container: TextContainer?)
}

/**
 A simple implementation of `TextLinePositionModifier`. It can fix each line's position
 to a specified value, lets each line of height be the same.
 */
public class TextLinePositionSimpleModifier: NSObject, TextLinePositionModifier, NSCoding, NSSecureCoding {
    
    ///< The fixed line height (distance between two baseline).
    @objc public var fixedLineHeight: CGFloat = 0

    public override init() {
        super.init()
    }

    public static var supportsSecureCoding: Bool {
        return true
    }

    public func encode(with aCoder: NSCoder) {
        aCoder.encode(Double(fixedLineHeight), forKey: "fixedLineHeight")
    }

    public required convenience init?(coder aDecoder: NSCoder) {
        self.init()
        fixedLineHeight = CGFloat(aDecoder.decodeDouble(forKey: "fixedLineHeight"))
    }
    
    public func modifyLines(_ lines: [TextLine]?, fromText text: NSAttributedString?, in container: TextContainer?) {
        
        guard let l = lines, let c = container else {
            return
        }
        
        let maxCount = l.count
        
        if c.isVerticalForm {
            for i in 0..<maxCount {
                let line = l[i]
                var pos = line.position
                pos.x = c.size.width - c.insets.right - CGFloat(integerLiteral: line.row) * fixedLineHeight - fixedLineHeight * 0.9
                line.position = pos
            }
        } else {
            for i in 0..<maxCount {
                let line = l[i]
                var pos = line.position
                pos.y = CGFloat(integerLiteral: line.row) * fixedLineHeight + fixedLineHeight * 0.9 + c.insets.top
                line.position = pos
            }
        }
    }
    
    public func copy(with zone: NSZone? = nil) -> Any {
        let one = TextLinePositionSimpleModifier()
        one.fixedLineHeight = fixedLineHeight
        return one
    }
}

// CoreText bug when drawing joined emoji existed only on iOS 8.3–8.x (minimum target is iOS 13.0).
internal let needFixJoinedEmojiBug = false

// CoreText may use a larger constraint size in CTFramesetterCreateFrame on iOS 10+ (always true on iOS 13.0+).
internal let needFixLayoutSizeBug = true


