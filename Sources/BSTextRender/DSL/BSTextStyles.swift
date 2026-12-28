//
//  BSTextStyles.swift
//  BSText
//
//  Immutable value-type style configurations and semantic highlight/truncation models.
//

import BSTextCore
import UIKit

/// Immutable shadow configuration that bridges to `TextShadow`.
public struct BSTextShadowStyle: Equatable, Hashable, @unchecked Sendable {
    public var color: UIColor?
    public var offset: CGSize
    public var radius: CGFloat
    public var blendMode: CGBlendMode
    public var subShadow: [BSTextShadowStyle]

    public init(
        color: UIColor?,
        offset: CGSize = CGSize(width: 0, height: 1),
        radius: CGFloat = 2,
        blendMode: CGBlendMode = .normal,
        subShadow: [BSTextShadowStyle] = []
    ) {
        self.color = color
        self.offset = offset
        self.radius = radius
        self.blendMode = blendMode
        self.subShadow = subShadow
    }

    public init(from shadow: TextShadow) {
        self.color = shadow.color
        self.offset = shadow.offset
        self.radius = shadow.radius
        self.blendMode = shadow.blendMode
        var children: [BSTextShadowStyle] = []
        var visited: Set<ObjectIdentifier> = [ObjectIdentifier(shadow)]
        var cursor = shadow.subShadow
        while let node = cursor, visited.insert(ObjectIdentifier(node)).inserted {
            children.append(BSTextShadowStyle(
                color: node.color,
                offset: node.offset,
                radius: node.radius,
                blendMode: node.blendMode,
                subShadow: []
            ))
            cursor = node.subShadow
        }
        self.subShadow = children
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(color)
        hasher.combine(offset.width)
        hasher.combine(offset.height)
        hasher.combine(radius)
        hasher.combine(blendMode.rawValue)
        hasher.combine(subShadow)
    }

    public func toTextShadow() -> TextShadow {
        let shadow = TextShadow()
        shadow.color = color
        shadow.offset = offset
        shadow.radius = radius
        shadow.blendMode = blendMode
        var tail: TextShadow = shadow
        for child in subShadow {
            let next = child.toTextShadow()
            tail.subShadow = next
            while let deeper = tail.subShadow {
                tail = deeper
            }
        }
        return shadow
    }
}

/// Immutable underline/strikethrough configuration that bridges to `TextDecoration`.
public struct BSTextDecorationStyle: Equatable, Hashable, @unchecked Sendable {
    public var style: BSTextLineStyleOptions
    public var width: CGFloat?
    public var color: UIColor?
    public var shadow: BSTextShadowStyle?

    public init(
        style: BSTextLineStyleOptions = .single,
        width: CGFloat? = nil,
        color: UIColor? = nil,
        shadow: BSTextShadowStyle? = nil
    ) {
        self.style = style
        self.width = width
        self.color = color
        self.shadow = shadow
    }

    public init(from decoration: TextDecoration) {
        self.style = decoration.styleOptions
        self.width = decoration.width.map { CGFloat($0.doubleValue) }
        self.color = decoration.color
        self.shadow = decoration.shadow.map { BSTextShadowStyle(from: $0) }
    }

    public static let single = BSTextDecorationStyle(style: .single)

    public func toTextDecoration() -> TextDecoration {
        let deco = TextDecoration()
        deco.styleOptions = style
        deco.width = width.map { NSNumber(value: Double($0)) }
        deco.color = color
        deco.shadow = shadow?.toTextShadow()
        return deco
    }
}

/// Immutable border/pill background configuration that bridges to `TextBorder`.
public struct BSTextBorderStyle: Equatable, Hashable, @unchecked Sendable {
    public var lineStyle: BSTextLineStyleOptions
    public var strokeWidth: CGFloat
    public var strokeColor: UIColor?
    public var fillColor: UIColor?
    public var cornerRadius: CGFloat
    public var insets: UIEdgeInsets
    public var lineJoin: CGLineJoin
    public var shadow: BSTextShadowStyle?

    public init(
        lineStyle: BSTextLineStyleOptions = .single,
        strokeWidth: CGFloat = 0,
        strokeColor: UIColor? = nil,
        fillColor: UIColor? = nil,
        cornerRadius: CGFloat = 0,
        insets: UIEdgeInsets = .zero,
        lineJoin: CGLineJoin = .miter,
        shadow: BSTextShadowStyle? = nil
    ) {
        self.lineStyle = lineStyle
        self.strokeWidth = strokeWidth
        self.strokeColor = strokeColor
        self.fillColor = fillColor
        self.cornerRadius = cornerRadius
        self.insets = insets
        self.lineJoin = lineJoin
        self.shadow = shadow
    }

    public init(from border: TextBorder) {
        self.lineStyle = border.lineStyleOptions
        self.strokeWidth = border.strokeWidth
        self.strokeColor = border.strokeColor
        self.fillColor = border.fillColor
        self.cornerRadius = border.cornerRadius
        self.insets = border.insets
        self.lineJoin = border.lineJoin
        self.shadow = border.shadow.map { BSTextShadowStyle(from: $0) }
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(lineStyle)
        hasher.combine(strokeWidth)
        hasher.combine(strokeColor)
        hasher.combine(fillColor)
        hasher.combine(cornerRadius)
        hasher.combine(insets.top)
        hasher.combine(insets.left)
        hasher.combine(insets.bottom)
        hasher.combine(insets.right)
        hasher.combine(lineJoin.rawValue)
        hasher.combine(shadow)
    }

    public static func fill(
        _ color: UIColor,
        cornerRadius: CGFloat = 4,
        insets: UIEdgeInsets = UIEdgeInsets(top: -1, left: -3, bottom: -1, right: -3)
    ) -> BSTextBorderStyle {
        return BSTextBorderStyle(fillColor: color, cornerRadius: cornerRadius, insets: insets)
    }

    public static func stroke(
        _ color: UIColor,
        width: CGFloat = 1,
        cornerRadius: CGFloat = 4,
        insets: UIEdgeInsets = UIEdgeInsets(top: -1, left: -3, bottom: -1, right: -3)
    ) -> BSTextBorderStyle {
        return BSTextBorderStyle(strokeWidth: width, strokeColor: color, cornerRadius: cornerRadius, insets: insets)
    }

    public func toTextBorder() -> TextBorder {
        let border = TextBorder()
        border.lineStyleOptions = lineStyle
        border.strokeWidth = strokeWidth
        border.strokeColor = strokeColor
        border.fillColor = fillColor
        border.cornerRadius = cornerRadius
        border.insets = insets
        border.lineJoin = lineJoin
        border.shadow = shadow?.toTextShadow()
        return border
    }
}

/// Semantic context delivered to modern `.onTap` / `.onLongPress` highlight closures.
public struct BSTextHighlightContext {
    public weak var containerView: UIView?
    public let text: NSAttributedString
    public let range: NSRange
    public let rect: CGRect
    public let userInfo: [AnyHashable: Any]?

    public var substring: String {
        guard range.location != NSNotFound,
              range.location >= 0,
              range.location + range.length <= text.length else {
            return ""
        }
        return (text.string as NSString).substring(with: range)
    }

    public init(
        containerView: UIView?,
        text: NSAttributedString,
        range: NSRange,
        rect: CGRect,
        userInfo: [AnyHashable: Any]? = nil
    ) {
        self.containerView = containerView
        self.text = text
        self.range = range
        self.rect = rect
        self.userInfo = userInfo
    }
}

/// Declarative highlight configuration that bridges to `TextHighlight`.
public struct BSTextHighlightStyle {
    public var color: UIColor?
    public var backgroundColor: UIColor?
    public var border: BSTextBorderStyle?
    public var backgroundBorder: BSTextBorderStyle?
    public var underline: BSTextDecorationStyle?
    public var userInfo: [AnyHashable: Any]?
    public var onTap: ((BSTextHighlightContext) -> Void)?
    public var onLongPress: ((BSTextHighlightContext) -> Void)?
    public var font: UIFont?
    public var strikethrough: BSTextDecorationStyle?
    public var shadow: BSTextShadowStyle?

    public init(
        color: UIColor? = nil,
        backgroundColor: UIColor? = nil,
        border: BSTextBorderStyle? = nil,
        backgroundBorder: BSTextBorderStyle? = nil,
        underline: BSTextDecorationStyle? = nil,
        userInfo: [AnyHashable: Any]? = nil,
        onTap: ((BSTextHighlightContext) -> Void)? = nil,
        onLongPress: ((BSTextHighlightContext) -> Void)? = nil,
        font: UIFont? = nil,
        strikethrough: BSTextDecorationStyle? = nil,
        shadow: BSTextShadowStyle? = nil
    ) {
        self.color = color
        self.backgroundColor = backgroundColor
        self.border = border
        self.backgroundBorder = backgroundBorder
        self.underline = underline
        self.userInfo = userInfo
        self.onTap = onTap
        self.onLongPress = onLongPress
        self.font = font
        self.strikethrough = strikethrough
        self.shadow = shadow
    }

    public func toTextHighlight() -> TextHighlight {
        let highlight = TextHighlight()
        highlight.color = color
        if let backgroundBorder = backgroundBorder {
            var merged = backgroundBorder
            if merged.fillColor == nil, let backgroundColor = backgroundColor {
                merged.fillColor = backgroundColor
            }
            highlight.backgroundBorder = merged.toTextBorder()
        } else if let backgroundColor = backgroundColor {
            highlight.backgroundBorder = BSTextBorderStyle.fill(backgroundColor, cornerRadius: 3).toTextBorder()
        }
        if let border = border {
            highlight.border = border.toTextBorder()
        }
        if let underline = underline {
            highlight.underline = underline.toTextDecoration()
        }
        if let font = font {
            highlight.font = font
        }
        if let strikethrough = strikethrough {
            highlight.strikethrough = strikethrough.toTextDecoration()
        }
        if let shadow = shadow {
            highlight.shadow = shadow.toTextShadow()
        }
        highlight.userInfo = userInfo as NSDictionary?
        if let onTap = onTap {
            let capturedInfo = userInfo
            highlight.tapAction = { containerView, text, range, rect in
                let ctx = BSTextHighlightContext(
                    containerView: containerView,
                    text: text ?? NSAttributedString(),
                    range: range,
                    rect: rect,
                    userInfo: capturedInfo
                )
                onTap(ctx)
            }
        }
        if let onLongPress = onLongPress {
            let capturedInfo = userInfo
            highlight.longPressAction = { containerView, text, range, rect in
                let ctx = BSTextHighlightContext(
                    containerView: containerView,
                    text: text ?? NSAttributedString(),
                    range: range,
                    rect: rect,
                    userInfo: capturedInfo
                )
                onLongPress(ctx)
            }
        }
        return highlight
    }
}

/// Shared truncation & expand/collapse configuration used by both UIKit `BSLabel.bs` and SwiftUI `BSLabelView`.
public struct BSTruncationConfig {
    public var collapsedLines: Int
    public var ellipsis: String
    public var moreText: String
    public var lessText: String?
    public var actionColor: UIColor
    public var highlightBackgroundColor: UIColor?
    public var font: UIFont?
    public var isExpanded: Bool

    public init(
        collapsedLines: Int = 3,
        ellipsis: String = "… ",
        moreText: String = "More",
        lessText: String? = "Less",
        actionColor: UIColor = .systemBlue,
        highlightBackgroundColor: UIColor? = UIColor.systemBlue.withAlphaComponent(0.12),
        font: UIFont? = nil,
        isExpanded: Bool = false
    ) {
        self.collapsedLines = collapsedLines
        self.ellipsis = ellipsis
        self.moreText = moreText
        self.lessText = lessText
        self.actionColor = actionColor
        self.highlightBackgroundColor = highlightBackgroundColor
        self.font = font
        self.isExpanded = isExpanded
    }

    public static func expandable(
        lines: Int = 3,
        more: String = "展开",
        less: String? = "收起",
        color: UIColor = .systemBlue,
        font: UIFont? = nil
    ) -> BSTruncationConfig {
        return BSTruncationConfig(
            collapsedLines: lines,
            moreText: more,
            lessText: less,
            actionColor: color,
            font: font
        )
    }

    public func makeTokenAttributedString(
        title: String,
        prefix: String,
        baseFont: UIFont,
        baseColor: UIColor,
        onTap: @escaping (BSTextHighlightContext) -> Void
    ) -> NSAttributedString {
        let tokenFont = font ?? baseFont
        let result = NSMutableAttributedString()
        if !prefix.isEmpty {
            result.append(NSAttributedString(string: prefix, attributes: [
                .font: tokenFont,
                .foregroundColor: baseColor
            ]))
        }
        let action = NSMutableAttributedString(string: title, attributes: [
            .font: tokenFont,
            .foregroundColor: actionColor
        ])
        let highlight = BSTextHighlightStyle(
            color: actionColor,
            backgroundColor: highlightBackgroundColor,
            onTap: onTap
        ).toTextHighlight()
        action._bs_set(textHighlight: highlight, range: NSRange(location: 0, length: action.length))
        result.append(action)
        return result
    }
}
