//
//  BSGeometryValues.swift
//  BSTextCore
//
//  Platform-independent, Codable, Hashable, Sendable geometry and drawing enums.
//

import Foundation
import CoreGraphics

/// UTF-16 range value type matching `NSRange` semantics without ObjC runtime overhead.
public struct BSTextUTF16Range: Codable, Hashable, Sendable {
    public var location: Int
    public var length: Int

    public init(location: Int, length: Int) {
        self.location = location
        self.length = length
    }

    public init(_ nsRange: NSRange) {
        self.location = nsRange.location
        self.length = nsRange.length
    }

    public var nsRange: NSRange {
        return NSRange(location: location, length: length)
    }
}

/// Platform-independent 2D size value type.
public struct BSSize: Codable, Hashable, Sendable {
    public var width: Double
    public var height: Double

    public static let zero = BSSize(width: 0, height: 0)

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public init(_ cgSize: CGSize) {
        self.width = Double(cgSize.width)
        self.height = Double(cgSize.height)
    }

    public var cgSize: CGSize {
        return CGSize(width: width, height: height)
    }
}

/// Platform-independent 2D affine transform value type.
public struct BSAffineTransform: Codable, Hashable, Sendable {
    public var a: Double
    public var b: Double
    public var c: Double
    public var d: Double
    public var tx: Double
    public var ty: Double

    public static let identity = BSAffineTransform(a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0)

    public init(a: Double, b: Double, c: Double, d: Double, tx: Double, ty: Double) {
        self.a = a
        self.b = b
        self.c = c
        self.d = d
        self.tx = tx
        self.ty = ty
    }

    public init(_ cg: CGAffineTransform) {
        self.a = Double(cg.a)
        self.b = Double(cg.b)
        self.c = Double(cg.c)
        self.d = Double(cg.d)
        self.tx = Double(cg.tx)
        self.ty = Double(cg.ty)
    }

    public var cgAffineTransform: CGAffineTransform {
        return CGAffineTransform(a: a, b: b, c: c, d: d, tx: tx, ty: ty)
    }
}

/// Complete 28-case `CGBlendMode` mirror with stable string encoding.
public enum BSBlendMode: String, Codable, Hashable, Sendable {
    case normal
    case multiply
    case screen
    case overlay
    case darken
    case lighten
    case colorDodge
    case colorBurn
    case softLight
    case hardLight
    case difference
    case exclusion
    case hue
    case saturation
    case color
    case luminosity
    case clear
    case copy
    case sourceIn
    case sourceOut
    case sourceAtop
    case destinationOver
    case destinationIn
    case destinationOut
    case destinationAtop
    case xor
    case plusDarker
    case plusLighter

    public init(_ cg: CGBlendMode) {
        switch cg {
        case .normal: self = .normal
        case .multiply: self = .multiply
        case .screen: self = .screen
        case .overlay: self = .overlay
        case .darken: self = .darken
        case .lighten: self = .lighten
        case .colorDodge: self = .colorDodge
        case .colorBurn: self = .colorBurn
        case .softLight: self = .softLight
        case .hardLight: self = .hardLight
        case .difference: self = .difference
        case .exclusion: self = .exclusion
        case .hue: self = .hue
        case .saturation: self = .saturation
        case .color: self = .color
        case .luminosity: self = .luminosity
        case .clear: self = .clear
        case .copy: self = .copy
        case .sourceIn: self = .sourceIn
        case .sourceOut: self = .sourceOut
        case .sourceAtop: self = .sourceAtop
        case .destinationOver: self = .destinationOver
        case .destinationIn: self = .destinationIn
        case .destinationOut: self = .destinationOut
        case .destinationAtop: self = .destinationAtop
        case .xor: self = .xor
        case .plusDarker: self = .plusDarker
        case .plusLighter: self = .plusLighter
        @unknown default: self = .normal
        }
    }

    public var cgBlendMode: CGBlendMode {
        switch self {
        case .normal: return .normal
        case .multiply: return .multiply
        case .screen: return .screen
        case .overlay: return .overlay
        case .darken: return .darken
        case .lighten: return .lighten
        case .colorDodge: return .colorDodge
        case .colorBurn: return .colorBurn
        case .softLight: return .softLight
        case .hardLight: return .hardLight
        case .difference: return .difference
        case .exclusion: return .exclusion
        case .hue: return .hue
        case .saturation: return .saturation
        case .color: return .color
        case .luminosity: return .luminosity
        case .clear: return .clear
        case .copy: return .copy
        case .sourceIn: return .sourceIn
        case .sourceOut: return .sourceOut
        case .sourceAtop: return .sourceAtop
        case .destinationOver: return .destinationOver
        case .destinationIn: return .destinationIn
        case .destinationOut: return .destinationOut
        case .destinationAtop: return .destinationAtop
        case .xor: return .xor
        case .plusDarker: return .plusDarker
        case .plusLighter: return .plusLighter
        }
    }
}

/// Stroke line join style mirroring `CGLineJoin`.
public enum BSLineJoin: String, Codable, Hashable, Sendable {
    case miter
    case round
    case bevel

    public init(_ cg: CGLineJoin) {
        switch cg {
        case .miter: self = .miter
        case .round: self = .round
        case .bevel: self = .bevel
        @unknown default: self = .miter
        }
    }

    public var cgLineJoin: CGLineJoin {
        switch self {
        case .miter: return .miter
        case .round: return .round
        case .bevel: return .bevel
        }
    }
}

/// Vertical alignment mirroring `TextVerticalAlignment`.
public enum BSVerticalAlignment: String, Codable, Hashable, Sendable {
    case top
    case center
    case bottom

    public init(_ legacy: TextVerticalAlignment) {
        switch legacy {
        case .top: self = .top
        case .center: self = .center
        case .bottom: self = .bottom
        }
    }

    public var legacyAlignment: TextVerticalAlignment {
        switch self {
        case .top: return .top
        case .center: return .center
        case .bottom: return .bottom
        }
    }
}
