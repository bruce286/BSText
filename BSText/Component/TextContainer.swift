//
//  TextContainer.swift
//  BSText
//
//  Created by BlueSky on 2018/12/5.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import UIKit


@inline(__always) internal func textClipCGSize(_ size: CGSize) -> CGSize {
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
public class TextContainer: NSObject, NSCoding, NSCopying, NSSecureCoding, @unchecked Sendable {
    
    /**
     The max text container size in layout.
     */
    @objc public static let textContainerMaxSize = CGSize(width: 0x100000, height: 0x100000)
    
    private var _size = CGSize.zero
    /// The constrained size. (if the size is larger than TextContainerMaxSize, it will be clipped)
    @objc public var size: CGSize {
        set {
            if readonly {
                fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
            }
            lock.wait()
            if _path == nil {
                _size = textClipCGSize(newValue)
            }
            lock.signal()
        }
        get {
            lock.wait()
            let s = _size
            lock.signal()
            return s
        }
    }
    
    private var _insets = UIEdgeInsets.zero
    /// The insets for constrained size. The inset value should not be negative. Default is UIEdgeInsetsZero.
    @objc public var insets: UIEdgeInsets {
        set {
            if readonly {
                fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
            }
            lock.wait()
            if _path == nil {
                var i = newValue
                if i.top < 0 { i.top = 0 }
                if i.left < 0 { i.left = 0 }
                if i.bottom < 0 { i.bottom = 0 }
                if i.right < 0 { i.right = 0 }
                _insets = i
            }
            lock.signal()
        }
        get {
            lock.wait()
            let i = _insets
            lock.signal()
            return i
        }
    }
    
    private var _path: UIBezierPath?
    /// Custom constrained path. Set this property to ignore `size` and `insets`. Default is nil.
    @objc public var path: UIBezierPath? {
        set {
            if readonly {
                fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
            }
            lock.wait()
            _path = newValue?.copy() as? UIBezierPath;
            if (_path != nil) {
                let bounds = _path!.bounds;
                var size = bounds.size;
                var insets = UIEdgeInsets.zero;
                if (bounds.origin.x < 0) { size.width += bounds.origin.x; }
                if (bounds.origin.x > 0) { insets.left = bounds.origin.x; }
                if (bounds.origin.y < 0) { size.height += bounds.origin.y; }
                if (bounds.origin.y > 0) { insets.top = bounds.origin.y; }
                _size = size;
                _insets = insets;
            }
            lock.signal()
        }
        get {
            lock.wait()
            let p = _path
            lock.signal()
            return p
        }
    }
    
    private var _exclusionPaths: [UIBezierPath]?
    /// An array of `UIBezierPath` for path exclusion. Default is nil.
    @objc public var exclusionPaths: [UIBezierPath]? {
        set {
            if readonly {
                fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
            }
            lock.wait()
            _exclusionPaths = newValue
            lock.signal()
        }
        get {
            lock.wait()
            let p = _exclusionPaths
            lock.signal()
            return p
        }
    }
    
    private var _pathLineWidth: CGFloat = 0
    /// Path line width. Default is 0;
    @objc public var pathLineWidth: CGFloat {
        set {
            if readonly {
                fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
            }
            lock.wait()
            _pathLineWidth = newValue
            lock.signal()
        }
        get {
            lock.wait()
            let p = _pathLineWidth
            lock.signal()
            return p
        }
    }
    
    private var _pathFillEvenOdd = true
    /// YES:(PathFillEvenOdd) Text is filled in the area that would be painted if the path were given to CGContextEOFillPath.
    /// NO: (PathFillWindingNumber) Text is fill in the area that would be painted if the path were given to CGContextFillPath.
    /// Default is YES;
    @objc public var pathFillEvenOdd: Bool {
        set {
            if readonly {
                fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
            }
            lock.wait()
            _pathFillEvenOdd = newValue
            lock.signal()
        }
        get {
            lock.wait()
            let p = _pathFillEvenOdd
            lock.signal()
            return p
        }
    }
    
    private var _isVerticalForm = false
    /// Whether the text is vertical form (may used for CJK text layout). Default is NO.
    @objc public var isVerticalForm: Bool {
        set {
            if readonly {
                fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
            }
            lock.wait()
            _isVerticalForm = newValue
            lock.signal()
        }
        get {
            lock.wait()
            let v = _isVerticalForm
            lock.signal()
            return v
        }
    }
    
    private var _maximumNumberOfRows: Int = 0
    /// Maximum number of rows, 0 means no limit. Default is 0.
    @objc public var maximumNumberOfRows: Int {
        set {
            if readonly {
                fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
            }
            lock.wait()
            _maximumNumberOfRows = newValue
            lock.signal()
        }
        get {
            lock.wait()
            let m = _maximumNumberOfRows
            lock.signal()
            return m
        }
    }
    
    private var _truncationType = TextTruncationType.none
    /// The line truncation type, default is none.
    @objc public var truncationType: TextTruncationType {
        set {
            if readonly {
                fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
            }
            lock.wait()
            _truncationType = newValue
            lock.signal()
        }
        get {
            lock.wait()
            let t = _truncationType
            lock.signal()
            return t
        }
    }
    
    private var _truncationToken: NSAttributedString?
    /// The truncation token. If nil, the layout will use "…" instead. Default is nil.
    @objc public var truncationToken: NSAttributedString? {
        set {
            if readonly {
                fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
            }
            lock.wait()
            _truncationToken = newValue?.copy() as? NSAttributedString
            lock.signal()
        }
        get {
            lock.wait()
            let t = _truncationToken
            lock.signal()
            return t
        }
    }
    
    private var _linePositionModifier: TextLinePositionModifier?
    /// This modifier is applied to the lines before the layout is completed,
    /// give you a chance to modify the line position. Default is nil.
    @objc public var linePositionModifier: TextLinePositionModifier? {
        set {
            if readonly {
                fatalError("Cannot change the property of the 'container' in 'TextLayout'.")
            }
            lock.wait()
            _linePositionModifier = newValue?.copy() as? TextLinePositionModifier
            lock.signal()
        }
        get {
            lock.wait()
            let l = _linePositionModifier
            lock.signal()
            return l
        }
    }
    
    
    ///< used only in TextLayout.implementation
    internal var readonly = false
    internal let lock: DispatchSemaphore = DispatchSemaphore(value: 1)

    
    /// Creates a container with the specified size. @param size The size.
    @objc(containerWithSize:)
    public class func container(with size: CGSize) -> TextContainer {
        return container(with: size, insets: UIEdgeInsets.zero)
    }
    
    /// Creates a container with the specified size and insets. @param size The size. @param insets The text insets.
    @objc(containerWithSize:insets:)
    public class func container(with size: CGSize, insets: UIEdgeInsets) -> TextContainer {
        let one = TextContainer.init()
        one.size = textClipCGSize(size)
        one.insets = insets
        return one
    }
    
    /// Creates a container with the specified path. @param path The path.
    @objc(containerWithPath:)
    public class func container(with path: UIBezierPath?) -> TextContainer {
        let one = TextContainer.init()
        one.path = path
        return one
    }
    
    // MARK: - NSCopying
    public func copy(with zone: NSZone? = nil) -> Any {
        let one = TextContainer.init()
        lock.wait()
        one._size = _size
        one._insets = _insets
        one._path = _path
        one._exclusionPaths = _exclusionPaths
        one._pathFillEvenOdd = _pathFillEvenOdd
        one._pathLineWidth = _pathLineWidth
        one._isVerticalForm = _isVerticalForm
        one._maximumNumberOfRows = _maximumNumberOfRows
        one._truncationType = _truncationType
        one._truncationToken = _truncationToken?.copy() as? NSAttributedString
        one._linePositionModifier = _linePositionModifier
        lock.signal()
        return one
    }
    
    override public func mutableCopy() -> Any {
        return self.copy()
    }
    
    // MARK: - NSCoding
    @objc public func encode(with aCoder: NSCoder) {
        aCoder.encode(_size, forKey: "size")
        aCoder.encode(_insets, forKey: "insets")
        aCoder.encode(_path, forKey: "path")
        aCoder.encode(_exclusionPaths, forKey: "exclusionPaths")
        aCoder.encode(_pathFillEvenOdd, forKey: "pathFillEvenOdd")
        aCoder.encode(Float(_pathLineWidth), forKey: "pathLineWidth")
        aCoder.encode(_isVerticalForm, forKey: "isVerticalForm")
        aCoder.encode(_maximumNumberOfRows, forKey: "maximumNumberOfRows")
        aCoder.encode(_truncationType.rawValue, forKey: "truncationType")
        aCoder.encode(_truncationToken, forKey: "truncationToken")
        if (_linePositionModifier?.responds(to: #selector(self.encode(with:))) ?? false) {
            aCoder.encode(linePositionModifier, forKey: "linePositionModifier")
        }
    }
    
    required convenience public init?(coder aDecoder: NSCoder) {
        self.init()
        _size = aDecoder.decodeCGSize(forKey: "size")
        _insets = aDecoder.decodeUIEdgeInsets(forKey: "insets")
        _path = aDecoder.decodeObject(forKey: "path") as? UIBezierPath
        _exclusionPaths = aDecoder.decodeObject(forKey: "exclusionPaths") as? [UIBezierPath]
        _pathFillEvenOdd = aDecoder.decodeBool(forKey: "pathFillEvenOdd")
        _pathLineWidth = CGFloat(aDecoder.decodeFloat(forKey: "pathLineWidth"))
        _isVerticalForm = aDecoder.decodeBool(forKey: "isVerticalForm")
        _maximumNumberOfRows = aDecoder.decodeInteger(forKey: "maximumNumberOfRows")
        _truncationType = TextTruncationType(rawValue: aDecoder.decodeInteger(forKey: "truncationType"))!
        _truncationToken = aDecoder.decodeObject(forKey: "truncationToken") as? NSAttributedString
        _linePositionModifier = aDecoder.decodeObject(forKey: "linePositionModifier") as? TextLinePositionModifier
    }
    
    // MARK: - NSSecureCoding
    public static var supportsSecureCoding: Bool {
        return true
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
public class TextLinePositionSimpleModifier: NSObject, TextLinePositionModifier {
    
    ///< The fixed line height (distance between two baseline).
    @objc public var fixedLineHeight: CGFloat = 0
    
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


