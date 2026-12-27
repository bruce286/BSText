//
//  BSTextBuilder.swift
//  BSText
//
//  Single-buffer `@BSTextBuilder` DSL, deferred `BSTextBuilderSpan`, and `.bs` fluent APIs
//  for NSAttributedString, NSMutableAttributedString, BSLabel, and BSTextView.
//

import UIKit
import ObjectiveC

// MARK: - Single-Buffer Component Protocol

/// A composable rich-text fragment that writes directly into a shared `BSTextBuilderBuffer`.
public protocol BSTextComponent {
    func write(into buffer: inout BSTextBuilderBuffer)
}

public extension BSTextComponent {
    /// Materializes this single component into an immutable `NSAttributedString`.
    func asAttributedString() -> NSAttributedString {
        var buffer = BSTextBuilderBuffer()
        write(into: &buffer)
        return buffer.build()
    }
}

/// Single mutable buffer used during `@BSTextBuilder` evaluation to avoid intermediate copies.
public struct BSTextBuilderBuffer {
    public private(set) var storage: NSMutableAttributedString

    public init(capacity: Int = 0) {
        self.storage = NSMutableAttributedString()
    }

    public mutating func append(_ string: String, attributes: [NSAttributedString.Key: Any] = [:]) {
        guard !string.isEmpty else { return }
        storage.append(NSAttributedString(string: string, attributes: attributes))
    }

    public mutating func append(_ attributed: NSAttributedString) {
        guard attributed.length > 0 else { return }
        storage.append(attributed)
    }

    public mutating func applyDefaultAttributes(_ attributes: [NSAttributedString.Key: Any], in range: NSRange) {
        guard !attributes.isEmpty, range.length > 0 else { return }
        for (key, value) in attributes {
            storage.enumerateAttribute(key, in: range, options: []) { existing, subRange, _ in
                if existing == nil {
                    storage.addAttribute(key, value: value, range: subRange)
                }
            }
        }
    }

    public func build() -> NSAttributedString {
        return (storage.copy() as? NSAttributedString) ?? storage
    }

    public func buildMutable() -> NSMutableAttributedString {
        return storage
    }
}

extension String: BSTextComponent {
    public func write(into buffer: inout BSTextBuilderBuffer) {
        buffer.append(self)
    }
}

extension NSAttributedString: BSTextComponent {
    public func write(into buffer: inout BSTextBuilderBuffer) {
        buffer.append(self)
    }
}

/// Groups multiple components so default attributes apply uniformly across them.
public struct BSTextGroup: BSTextComponent {
    private let components: [BSTextComponent]
    private var defaultAttributes: [NSAttributedString.Key: Any]

    public init(_ components: [BSTextComponent], defaultAttributes: [NSAttributedString.Key: Any] = [:]) {
        self.components = components
        self.defaultAttributes = defaultAttributes
    }

    public func write(into buffer: inout BSTextBuilderBuffer) {
        let start = buffer.storage.length
        for component in components {
            component.write(into: &buffer)
        }
        let end = buffer.storage.length
        if end > start && !defaultAttributes.isEmpty {
            buffer.applyDefaultAttributes(defaultAttributes, in: NSRange(location: start, length: end - start))
        }
    }
}

// MARK: - Zero-Copy Deferred Span for Immutable String / NSAttributedString `.bs`

/// Value-type span that accumulates attributes lazily until written into a single buffer.
public struct BSTextBuilderSpan: BSTextComponent {
    private enum Source {
        case string(String)
        case attributed(NSAttributedString)
    }

    private let source: Source
    private var attributes: [NSAttributedString.Key: Any]
    private var paragraphMutations: [(NSMutableParagraphStyle) -> Void]

    init(string: String, attributes: [NSAttributedString.Key: Any] = [:], paragraphMutations: [(NSMutableParagraphStyle) -> Void] = []) {
        self.source = .string(string)
        self.attributes = attributes
        self.paragraphMutations = paragraphMutations
    }

    init(attributed: NSAttributedString, attributes: [NSAttributedString.Key: Any] = [:], paragraphMutations: [(NSMutableParagraphStyle) -> Void] = []) {
        self.source = .attributed(attributed)
        self.attributes = attributes
        self.paragraphMutations = paragraphMutations
    }

    private static func clonedAttributes(_ attributes: [NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any] {
        guard !attributes.isEmpty else { return attributes }
        var cloned = [NSAttributedString.Key: Any](minimumCapacity: attributes.count)
        for (key, value) in attributes {
            if let copyable = value as? NSCopying {
                cloned[key] = copyable.copy()
            } else {
                cloned[key] = value
            }
        }
        return cloned
    }

    public func write(into buffer: inout BSTextBuilderBuffer) {
        let start = buffer.storage.length
        switch source {
        case .string(let str):
            guard !str.isEmpty else { return }
            var finalAttrs = Self.clonedAttributes(attributes)
            if !paragraphMutations.isEmpty {
                let style = bsMutableParagraphStyle(from: finalAttrs[.paragraphStyle])
                for mutate in paragraphMutations { mutate(style) }
                finalAttrs[.paragraphStyle] = style
            }
            buffer.append(str, attributes: finalAttrs)
        case .attributed(let attr):
            guard attr.length > 0 else { return }
            buffer.append(attr)
            let range = NSRange(location: start, length: attr.length)
            if !attributes.isEmpty {
                buffer.storage.addAttributes(Self.clonedAttributes(attributes), range: range)
            }
            if !paragraphMutations.isEmpty {
                buffer.storage.enumerateAttribute(.paragraphStyle, in: range, options: []) { existing, subRange, _ in
                    let style = bsMutableParagraphStyle(from: existing)
                    for mutate in paragraphMutations { mutate(style) }
                    buffer.storage.addAttribute(.paragraphStyle, value: style, range: subRange)
                }
            }
        }
    }

    public func build() -> NSAttributedString {
        return asAttributedString()
    }

    // MARK: Fluent modifiers (copy-on-write dictionary, zero intermediate NSMutableAttributedString)

    public func font(_ font: UIFont) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.font] = font
        return copy
    }

    public func color(_ color: UIColor) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.foregroundColor] = color
        return copy
    }

    public func backgroundColor(_ color: UIColor) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.backgroundColor] = color
        return copy
    }

    public func kern(_ kern: CGFloat) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.kern] = kern
        return copy
    }

    public func baselineOffset(_ offset: CGFloat) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.baselineOffset] = offset
        return copy
    }

    public func stroke(color: UIColor, width: CGFloat) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.strokeColor] = color
        copy.attributes[.strokeWidth] = width
        return copy
    }

    public func underline(_ style: BSTextDecorationStyle = .single) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.bsUnderline] = style.toTextDecoration()
        return copy
    }

    public func underline(color: UIColor? = nil, width: CGFloat? = nil, style: BSTextLineStyleOptions = .single) -> BSTextBuilderSpan {
        return underline(BSTextDecorationStyle(style: style, width: width, color: color))
    }

    public func strikethrough(_ style: BSTextDecorationStyle = .single) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.bsStrikethrough] = style.toTextDecoration()
        return copy
    }

    public func strikethrough(color: UIColor? = nil, width: CGFloat? = nil, style: BSTextLineStyleOptions = .single) -> BSTextBuilderSpan {
        return strikethrough(BSTextDecorationStyle(style: style, width: width, color: color))
    }

    public func shadow(_ style: BSTextShadowStyle) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.bsShadow] = style.toTextShadow()
        return copy
    }

    public func innerShadow(_ style: BSTextShadowStyle) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.bsInnerShadow] = style.toTextShadow()
        return copy
    }

    public func border(_ style: BSTextBorderStyle) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.bsBorder] = style.toTextBorder()
        return copy
    }

    public func backgroundBorder(_ style: BSTextBorderStyle) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.bsBackgroundBorder] = style.toTextBorder()
        return copy
    }

    public func blockBorder(_ style: BSTextBorderStyle) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.bsBlockBorder] = style.toTextBorder()
        return copy
    }

    public func binding(deleteConfirm: Bool = false) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.bsBinding] = TextBinding.binding(with: deleteConfirm)
        return copy
    }

    public func highlight(_ style: BSTextHighlightStyle) -> BSTextBuilderSpan {
        var copy = self
        copy.attributes[.bsHighlight] = style.toTextHighlight()
        return copy
    }

    public func onTap(
        highlightColor: UIColor? = nil,
        backgroundColor: UIColor? = nil,
        userInfo: [AnyHashable: Any]? = nil,
        _ action: @escaping (BSTextHighlightContext) -> Void
    ) -> BSTextBuilderSpan {
        return highlight(BSTextHighlightStyle(
            color: highlightColor,
            backgroundColor: backgroundColor,
            userInfo: userInfo,
            onTap: action
        ))
    }

    public func onLongPress(
        highlightColor: UIColor? = nil,
        backgroundColor: UIColor? = nil,
        userInfo: [AnyHashable: Any]? = nil,
        _ action: @escaping (BSTextHighlightContext) -> Void
    ) -> BSTextBuilderSpan {
        return highlight(BSTextHighlightStyle(
            color: highlightColor,
            backgroundColor: backgroundColor,
            userInfo: userInfo,
            onLongPress: action
        ))
    }

    public func lineSpacing(_ spacing: CGFloat) -> BSTextBuilderSpan {
        var copy = self
        copy.paragraphMutations.append { $0.lineSpacing = spacing }
        return copy
    }

    public func paragraphSpacing(_ spacing: CGFloat) -> BSTextBuilderSpan {
        var copy = self
        copy.paragraphMutations.append { $0.paragraphSpacing = spacing }
        return copy
    }

    public func alignment(_ alignment: NSTextAlignment) -> BSTextBuilderSpan {
        var copy = self
        copy.paragraphMutations.append { $0.alignment = alignment }
        return copy
    }

    public func lineBreakMode(_ mode: NSLineBreakMode) -> BSTextBuilderSpan {
        var copy = self
        copy.paragraphMutations.append { $0.lineBreakMode = mode }
        return copy
    }

    public func minimumLineHeight(_ height: CGFloat) -> BSTextBuilderSpan {
        var copy = self
        copy.paragraphMutations.append { $0.minimumLineHeight = height }
        return copy
    }

    public func maximumLineHeight(_ height: CGFloat) -> BSTextBuilderSpan {
        var copy = self
        copy.paragraphMutations.append { $0.maximumLineHeight = height }
        return copy
    }

    public func writingDirection(_ direction: NSWritingDirection) -> BSTextBuilderSpan {
        var copy = self
        copy.paragraphMutations.append { $0.baseWritingDirection = direction }
        return copy
    }
}

// MARK: - @resultBuilder & BSAttributedText

@resultBuilder
public enum BSTextBuilder {
    public static func buildBlock(_ components: BSTextComponent...) -> [BSTextComponent] {
        return components
    }

    public static func buildExpression(_ expression: BSTextComponent) -> BSTextComponent {
        return expression
    }

    public static func buildExpression(_ expression: [BSTextComponent]) -> BSTextComponent {
        return BSTextGroup(expression)
    }

    public static func buildOptional(_ component: [BSTextComponent]?) -> BSTextComponent {
        return BSTextGroup(component ?? [])
    }

    public static func buildEither(first component: [BSTextComponent]) -> BSTextComponent {
        return BSTextGroup(component)
    }

    public static func buildEither(second component: [BSTextComponent]) -> BSTextComponent {
        return BSTextGroup(component)
    }

    public static func buildArray(_ components: [[BSTextComponent]]) -> BSTextComponent {
        var flat = [BSTextComponent]()
        for group in components {
            flat.append(contentsOf: group)
        }
        return BSTextGroup(flat)
    }

    public static func buildFinalResult(_ components: [BSTextComponent]) -> [BSTextComponent] {
        return components
    }
}

/// Declarative rich-text builder backed by a single `BSTextBuilderBuffer`.
private func bsMutableParagraphStyle(from existing: Any?) -> NSMutableParagraphStyle {
    if let raw = existing {
        if CFGetTypeID(raw as CFTypeRef) == CTParagraphStyleGetTypeID() {
            return (NSParagraphStyle.bs_styleWith(ctStyle: raw as! CTParagraphStyle).mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        }
        if let nsStyle = raw as? NSParagraphStyle {
            return (nsStyle.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        }
    }
    return NSMutableParagraphStyle()
}

public struct BSAttributedText: BSTextComponent {
    private let components: [BSTextComponent]
    private var defaultAttributes: [NSAttributedString.Key: Any] = [:]
    private var paragraphMutations: [(NSMutableParagraphStyle) -> Void] = []

    public init(@BSTextBuilder _ content: () -> [BSTextComponent]) {
        self.components = content()
    }

    public init(components: [BSTextComponent]) {
        self.components = components
    }

    public func font(_ font: UIFont) -> BSAttributedText {
        var copy = self
        copy.defaultAttributes[.font] = font
        return copy
    }

    public func color(_ color: UIColor) -> BSAttributedText {
        var copy = self
        copy.defaultAttributes[.foregroundColor] = color
        return copy
    }

    public func lineSpacing(_ spacing: CGFloat) -> BSAttributedText {
        var copy = self
        copy.paragraphMutations.append { $0.lineSpacing = spacing }
        return copy
    }

    public func paragraphSpacing(_ spacing: CGFloat) -> BSAttributedText {
        var copy = self
        copy.paragraphMutations.append { $0.paragraphSpacing = spacing }
        return copy
    }

    public func alignment(_ alignment: NSTextAlignment) -> BSAttributedText {
        var copy = self
        copy.paragraphMutations.append { $0.alignment = alignment }
        return copy
    }

    public func write(into buffer: inout BSTextBuilderBuffer) {
        let start = buffer.storage.length
        for component in components {
            component.write(into: &buffer)
        }
        let range = NSRange(location: start, length: buffer.storage.length - start)
        guard range.length > 0 else { return }

        if !defaultAttributes.isEmpty {
            buffer.applyDefaultAttributes(defaultAttributes, in: range)
        }
        if !paragraphMutations.isEmpty {
            buffer.storage.enumerateAttribute(.paragraphStyle, in: range, options: []) { existing, subRange, _ in
                let style = bsMutableParagraphStyle(from: existing)
                for mutate in paragraphMutations { mutate(style) }
                buffer.storage.addAttribute(.paragraphStyle, value: style, range: subRange)
            }
        }
    }

    public func build() -> NSAttributedString {
        var buffer = BSTextBuilderBuffer()
        write(into: &buffer)
        return buffer.build()
    }

    public func buildMutable() -> NSMutableAttributedString {
        var buffer = BSTextBuilderBuffer()
        write(into: &buffer)
        return buffer.buildMutable()
    }
}

// MARK: - String.bs Entry Points (Lazy Deferred Span)

public extension BSTextWrapper where Base == String {
    func font(_ font: UIFont) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).font(font) }
    func color(_ color: UIColor) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).color(color) }
    func backgroundColor(_ color: UIColor) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).backgroundColor(color) }
    func kern(_ kern: CGFloat) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).kern(kern) }
    func baselineOffset(_ offset: CGFloat) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).baselineOffset(offset) }
    func stroke(color: UIColor, width: CGFloat) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).stroke(color: color, width: width) }
    func underline(_ style: BSTextDecorationStyle = .single) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).underline(style) }
    func underline(color: UIColor? = nil, width: CGFloat? = nil, style: BSTextLineStyleOptions = .single) -> BSTextBuilderSpan {
        BSTextBuilderSpan(string: base).underline(color: color, width: width, style: style)
    }
    func strikethrough(_ style: BSTextDecorationStyle = .single) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).strikethrough(style) }
    func strikethrough(color: UIColor? = nil, width: CGFloat? = nil, style: BSTextLineStyleOptions = .single) -> BSTextBuilderSpan {
        BSTextBuilderSpan(string: base).strikethrough(color: color, width: width, style: style)
    }
    func shadow(_ style: BSTextShadowStyle) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).shadow(style) }
    func innerShadow(_ style: BSTextShadowStyle) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).innerShadow(style) }
    func border(_ style: BSTextBorderStyle) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).border(style) }
    func backgroundBorder(_ style: BSTextBorderStyle) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).backgroundBorder(style) }
    func blockBorder(_ style: BSTextBorderStyle) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).blockBorder(style) }
    func binding(deleteConfirm: Bool = false) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).binding(deleteConfirm: deleteConfirm) }
    func highlight(_ style: BSTextHighlightStyle) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).highlight(style) }
    func onTap(highlightColor: UIColor? = nil, backgroundColor: UIColor? = nil, userInfo: [AnyHashable: Any]? = nil, _ action: @escaping (BSTextHighlightContext) -> Void) -> BSTextBuilderSpan {
        BSTextBuilderSpan(string: base).onTap(highlightColor: highlightColor, backgroundColor: backgroundColor, userInfo: userInfo, action)
    }
    func lineSpacing(_ spacing: CGFloat) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).lineSpacing(spacing) }
    func alignment(_ alignment: NSTextAlignment) -> BSTextBuilderSpan { BSTextBuilderSpan(string: base).alignment(alignment) }
    func toAttributedString() -> NSAttributedString { NSAttributedString(string: base) }
}

// MARK: - NSAttributedString.bs Entry Points

public extension BSTextWrapper where Base: NSAttributedString {
    var fullRange: NSRange { NSRange(location: 0, length: base.length) }

    func plainText(for range: NSRange? = nil) -> String? {
        return base.bs_plainText(for: range ?? fullRange)
    }

    func archiveToData() -> Data? {
        return base.bs_archiveToData()
    }

    static func unarchive(from data: Data) -> NSAttributedString? {
        return NSAttributedString.bs_unarchive(from: data)
    }

    func font(_ font: UIFont) -> BSTextBuilderSpan { BSTextBuilderSpan(attributed: base).font(font) }
    func color(_ color: UIColor) -> BSTextBuilderSpan { BSTextBuilderSpan(attributed: base).color(color) }
    func backgroundColor(_ color: UIColor) -> BSTextBuilderSpan { BSTextBuilderSpan(attributed: base).backgroundColor(color) }
    func shadow(_ style: BSTextShadowStyle) -> BSTextBuilderSpan { BSTextBuilderSpan(attributed: base).shadow(style) }
    func underline(_ style: BSTextDecorationStyle = .single) -> BSTextBuilderSpan { BSTextBuilderSpan(attributed: base).underline(style) }
    func strikethrough(_ style: BSTextDecorationStyle = .single) -> BSTextBuilderSpan { BSTextBuilderSpan(attributed: base).strikethrough(style) }
    func border(_ style: BSTextBorderStyle) -> BSTextBuilderSpan { BSTextBuilderSpan(attributed: base).border(style) }
    func backgroundBorder(_ style: BSTextBorderStyle) -> BSTextBuilderSpan { BSTextBuilderSpan(attributed: base).backgroundBorder(style) }
    func highlight(_ style: BSTextHighlightStyle) -> BSTextBuilderSpan { BSTextBuilderSpan(attributed: base).highlight(style) }
    func onTap(highlightColor: UIColor? = nil, backgroundColor: UIColor? = nil, userInfo: [AnyHashable: Any]? = nil, _ action: @escaping (BSTextHighlightContext) -> Void) -> BSTextBuilderSpan {
        BSTextBuilderSpan(attributed: base).onTap(highlightColor: highlightColor, backgroundColor: backgroundColor, userInfo: userInfo, action)
    }
    func lineSpacing(_ spacing: CGFloat) -> BSTextBuilderSpan { BSTextBuilderSpan(attributed: base).lineSpacing(spacing) }
    func alignment(_ alignment: NSTextAlignment) -> BSTextBuilderSpan { BSTextBuilderSpan(attributed: base).alignment(alignment) }
}

// MARK: - NSMutableAttributedString.bs In-Place Fluent Mutators (Zero Extra Copy)

public extension BSTextWrapper where Base: NSMutableAttributedString {
    private func resolvedRange(_ range: NSRange?) -> NSRange {
        guard let r = range else { return NSRange(location: 0, length: base.length) }
        guard r.location != NSNotFound, r.location >= 0, r.location <= base.length else {
            return NSRange(location: 0, length: 0)
        }
        let maxLen = base.length - r.location
        return NSRange(location: r.location, length: max(0, min(r.length, maxLen)))
    }

    // Explicit 1-argument overloads ensure Swift picks the more specific `NSMutableAttributedString`
    // in-place mutator over `NSAttributedString`'s lazy `BSTextBuilderSpan` overload.

    @discardableResult
    func font(_ font: UIFont) -> BSTextWrapper<Base> { self.font(font, range: fullRange) }

    @discardableResult
    func font(_ font: UIFont, range: NSRange) -> BSTextWrapper<Base> {
        let r = resolvedRange(range)
        if r.length > 0 { base.bs_set(font: font, range: r) }
        return self
    }

    @discardableResult
    func font(_ font: UIFont, matching target: String, all: Bool = false) -> BSTextWrapper<Base> {
        let ranges = base.string.bs.ranges(of: target)
        let selected = all ? ranges : Array(ranges.prefix(1))
        for r in selected { base.bs_set(font: font, range: r) }
        return self
    }

    @discardableResult
    func color(_ color: UIColor) -> BSTextWrapper<Base> { self.color(color, range: fullRange) }

    @discardableResult
    func color(_ color: UIColor, range: NSRange) -> BSTextWrapper<Base> {
        let r = resolvedRange(range)
        if r.length > 0 { base.bs_set(color: color, range: r) }
        return self
    }

    @discardableResult
    func color(_ color: UIColor, matching target: String, all: Bool = false) -> BSTextWrapper<Base> {
        let ranges = base.string.bs.ranges(of: target)
        let selected = all ? ranges : Array(ranges.prefix(1))
        for r in selected { base.bs_set(color: color, range: r) }
        return self
    }

    @discardableResult
    func color(_ color: UIColor, range: Range<String.Index>) -> BSTextWrapper<Base> {
        let r = NSRange(range, in: base.string)
        return self.color(color, range: r)
    }

    @discardableResult
    func backgroundColor(_ color: UIColor) -> BSTextWrapper<Base> { self.backgroundColor(color, range: fullRange) }

    @discardableResult
    func backgroundColor(_ color: UIColor, range: NSRange) -> BSTextWrapper<Base> {
        let r = resolvedRange(range)
        if r.length > 0 { base.bs_set(backgroundColor: color, range: r) }
        return self
    }

    @discardableResult
    func kern(_ kern: CGFloat) -> BSTextWrapper<Base> { self.kern(kern, range: fullRange) }

    @discardableResult
    func kern(_ kern: CGFloat, range: NSRange) -> BSTextWrapper<Base> {
        let r = resolvedRange(range)
        if r.length > 0 { base.bs_set(kern: NSNumber(value: Double(kern)), range: r) }
        return self
    }

    @discardableResult
    func shadow(_ style: BSTextShadowStyle) -> BSTextWrapper<Base> { self.shadow(style, range: fullRange) }

    @discardableResult
    func shadow(_ style: BSTextShadowStyle, range: NSRange) -> BSTextWrapper<Base> {
        let r = resolvedRange(range)
        if r.length > 0 { base.bs_set(textShadow: style.toTextShadow(), range: r) }
        return self
    }

    @discardableResult
    func underline(_ style: BSTextDecorationStyle = .single) -> BSTextWrapper<Base> { self.underline(style, range: fullRange) }

    @discardableResult
    func underline(_ style: BSTextDecorationStyle, range: NSRange) -> BSTextWrapper<Base> {
        let r = resolvedRange(range)
        if r.length > 0 { base.bs_set(textUnderline: style.toTextDecoration(), range: r) }
        return self
    }

    @discardableResult
    func strikethrough(_ style: BSTextDecorationStyle = .single) -> BSTextWrapper<Base> { self.strikethrough(style, range: fullRange) }

    @discardableResult
    func strikethrough(_ style: BSTextDecorationStyle, range: NSRange) -> BSTextWrapper<Base> {
        let r = resolvedRange(range)
        if r.length > 0 { base.bs_set(textStrikethrough: style.toTextDecoration(), range: r) }
        return self
    }

    @discardableResult
    func border(_ style: BSTextBorderStyle) -> BSTextWrapper<Base> { self.border(style, range: fullRange) }

    @discardableResult
    func border(_ style: BSTextBorderStyle, range: NSRange) -> BSTextWrapper<Base> {
        let r = resolvedRange(range)
        if r.length > 0 { base.bs_set(textBorder: style.toTextBorder(), range: r) }
        return self
    }

    @discardableResult
    func backgroundBorder(_ style: BSTextBorderStyle) -> BSTextWrapper<Base> { self.backgroundBorder(style, range: fullRange) }

    @discardableResult
    func backgroundBorder(_ style: BSTextBorderStyle, range: NSRange) -> BSTextWrapper<Base> {
        let r = resolvedRange(range)
        if r.length > 0 { base.bs_set(textBackgroundBorder: style.toTextBorder(), range: r) }
        return self
    }

    @discardableResult
    func highlight(_ style: BSTextHighlightStyle) -> BSTextWrapper<Base> { self.highlight(style, range: fullRange) }

    @discardableResult
    func highlight(_ style: BSTextHighlightStyle, range: NSRange) -> BSTextWrapper<Base> {
        let r = resolvedRange(range)
        if r.length > 0 { base.bs_set(textHighlight: style.toTextHighlight(), range: r) }
        return self
    }

    @discardableResult
    func highlight(_ style: BSTextHighlightStyle, matching target: String, all: Bool = false) -> BSTextWrapper<Base> {
        let ranges = base.string.bs.ranges(of: target)
        let selected = all ? ranges : Array(ranges.prefix(1))
        for r in selected { base.bs_set(textHighlight: style.toTextHighlight(), range: r) }
        return self
    }

    @discardableResult
    func highlight(_ style: BSTextHighlightStyle, regex: NSRegularExpression) -> BSTextWrapper<Base> {
        let full = NSRange(location: 0, length: base.length)
        regex.enumerateMatches(in: base.string, options: [], range: full) { match, _, _ in
            guard let r = match?.range, r.location != NSNotFound, r.length > 0 else { return }
            base.bs_set(textHighlight: style.toTextHighlight(), range: r)
        }
        return self
    }

    @discardableResult
    func lineSpacing(_ spacing: CGFloat) -> BSTextWrapper<Base> { self.lineSpacing(spacing, range: fullRange) }

    @discardableResult
    func lineSpacing(_ spacing: CGFloat, range: NSRange) -> BSTextWrapper<Base> {
        let r = resolvedRange(range)
        if r.length > 0 { base.bs_set(lineSpacing: spacing, range: r) }
        return self
    }

    @discardableResult
    func alignment(_ alignment: NSTextAlignment) -> BSTextWrapper<Base> { self.alignment(alignment, range: fullRange) }

    @discardableResult
    func alignment(_ alignment: NSTextAlignment, range: NSRange) -> BSTextWrapper<Base> {
        let r = resolvedRange(range)
        if r.length > 0 { base.bs_set(alignment: alignment, range: r) }
        return self
    }

    @discardableResult
    func append(_ component: BSTextComponent) -> BSTextWrapper<Base> {
        base.append(component.asAttributedString())
        return self
    }
}

// MARK: - BSLabel.bs Kingfisher-Style Shortcuts

@MainActor private var kBSLabelExpandStateKey: UInt8 = 0
@MainActor private var kBSLabelAsyncTokenKey: UInt8 = 0

private final class UncheckedBSLabelBox: @unchecked Sendable {
    weak var label: BSLabel?
    init(_ label: BSLabel) { self.label = label }
}

private final class BSLabelExpandState {
    var isExpanded: Bool
    var fullText: NSAttributedString
    var config: BSTruncationConfig
    var onToggle: ((Bool) -> Void)?

    init(isExpanded: Bool, fullText: NSAttributedString, config: BSTruncationConfig, onToggle: ((Bool) -> Void)?) {
        self.isExpanded = isExpanded
        self.fullText = fullText
        self.config = config
        self.onToggle = onToggle
    }
}

@MainActor
public extension BSTextWrapper where Base: BSLabel {
    @discardableResult
    func setText(@BSTextBuilder _ content: () -> [BSTextComponent]) -> BSTextWrapper<Base> {
        base.attributedText = BSAttributedText(content).build()
        return self
    }

    @discardableResult
    func setText(_ text: NSAttributedString, truncation: BSTruncationConfig? = nil) -> BSTextWrapper<Base> {
        if let truncation = truncation {
            return setExpandable(truncation, text: text)
        }
        base.attributedText = text
        return self
    }

    @discardableResult
    func setExpandable(
        _ config: BSTruncationConfig,
        text: NSAttributedString,
        onToggle: ((Bool) -> Void)? = nil
    ) -> BSTextWrapper<Base> {
        let state = BSLabelExpandState(
            isExpanded: config.isExpanded,
            fullText: text,
            config: config,
            onToggle: onToggle
        )
        objc_setAssociatedObject(base, &kBSLabelExpandStateKey, state, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        applyExpandState(state, to: base)
        return self
    }

    @discardableResult
    func applyParser(_ parser: BSTextParsing) -> BSTextWrapper<Base> {
        let mutable = (base.attributedText?.mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString(string: base.text ?? "")
        var selected: NSRange? = nil
        if parser.parse(mutable, selectedRange: &selected) {
            base.attributedText = mutable
        }
        return self
    }

    /// Computes layout cooperatively off the main thread and commits it only if no newer request superseded it.
    @discardableResult
    func setLayoutAsync(
        text: NSAttributedString,
        container: TextContainer,
        onComplete: (@MainActor @Sendable (TextLayout?) -> Void)? = nil
    ) -> Task<Void, Never> {
        let previous = (objc_getAssociatedObject(base, &kBSLabelAsyncTokenKey) as? UInt64) ?? 0
        let token = previous &+ 1
        objc_setAssociatedObject(base, &kBSLabelAsyncTokenKey, token, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)

        let labelBox = UncheckedBSLabelBox(base)
        let textBox = UncheckedAttributedStringBox((text.copy() as? NSAttributedString) ?? text)
        return Task {
            let computed = await TextLayout.layoutAsync(container: container, textBox: textBox)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let label = labelBox.label else { return }
                let latest = (objc_getAssociatedObject(label, &kBSLabelAsyncTokenKey) as? UInt64) ?? 0
                guard latest == token else { return }
                label.ignoreCommonProperties = true
                label.textLayout = computed
                onComplete?(computed)
            }
        }
    }

    /// Current expansion state when configured via `setExpandable`.
    var isExpanded: Bool {
        (objc_getAssociatedObject(base, &kBSLabelExpandStateKey) as? BSLabelExpandState)?.isExpanded ?? false
    }

    func toggleExpanded() {
        guard let state = objc_getAssociatedObject(base, &kBSLabelExpandStateKey) as? BSLabelExpandState else { return }
        state.isExpanded.toggle()
        applyExpandState(state, to: base)
        state.onToggle?(state.isExpanded)
    }

    private func applyExpandState(_ state: BSLabelExpandState, to label: BSLabel) {
        let baseFont = state.fullText.bs_font ?? label.font ?? UIFont.systemFont(ofSize: 15)
        let baseColor = state.fullText.bs_color ?? label.textColor

        if state.isExpanded {
            label.numberOfLines = 0
            label.truncationToken = nil
            if let lessText = state.config.lessText, !lessText.isEmpty {
                let copy = NSMutableAttributedString(attributedString: state.fullText)
                let lessToken = state.config.makeTokenAttributedString(
                    title: lessText,
                    prefix: " ",
                    baseFont: baseFont,
                    baseColor: baseColor
                ) { [weak label] _ in
                    guard let label = label else { return }
                    label.bs.toggleExpanded()
                }
                copy.append(lessToken)
                label.attributedText = copy
            } else {
                label.attributedText = state.fullText
            }
        } else {
            label.numberOfLines = state.config.collapsedLines
            let moreToken = state.config.makeTokenAttributedString(
                title: state.config.moreText,
                prefix: state.config.ellipsis,
                baseFont: baseFont,
                baseColor: baseColor
            ) { [weak label] _ in
                guard let label = label else { return }
                label.bs.toggleExpanded()
            }
            label.truncationToken = moreToken
            label.attributedText = state.fullText
        }
        label.invalidateIntrinsicContentSize()
    }
}

// MARK: - BSTextView.bs Kingfisher-Style Shortcuts

@MainActor
public extension BSTextWrapper where Base: BSTextView {
    @discardableResult
    func setText(@BSTextBuilder _ content: () -> [BSTextComponent]) -> BSTextWrapper<Base> {
        base.attributedText = BSAttributedText(content).build()
        return self
    }

    @discardableResult
    func setParser(_ parser: BSTextParsing) -> BSTextWrapper<Base> {
        base.textParser = BSTextParserBridge(parser)
        return self
    }

    @discardableResult
    func toggleFontTrait(_ trait: UIFontDescriptor.SymbolicTraits) -> BSTextWrapper<Base> {
        let range = base.selectedRange
        guard let current = base.attributedText,
              range.location != NSNotFound,
              range.length > 0,
              range.location + range.length <= current.length else {
            return self
        }
        let sampleFont = current.bs_font(at: range.location) ?? base.font ?? UIFont.systemFont(ofSize: 15)
        let shouldRemove = sampleFont.fontDescriptor.symbolicTraits.contains(trait)
        var traits = sampleFont.fontDescriptor.symbolicTraits
        if shouldRemove {
            traits.remove(trait)
        } else {
            traits.insert(trait)
        }
        if let descriptor = sampleFont.fontDescriptor.withSymbolicTraits(traits) {
            let newFont = UIFont(descriptor: descriptor, size: sampleFont.pointSize)
            base.performIncrementalEdit(selectedRange: range) { mutable in
                guard range.location + range.length <= mutable.length else { return }
                mutable.bs_set(font: newFont, range: range)
            }
        }
        return self
    }

    @discardableResult
    func toggleUnderline() -> BSTextWrapper<Base> {
        let range = base.selectedRange
        guard let current = base.attributedText,
              range.location != NSNotFound,
              range.length > 0,
              range.location + range.length <= current.length else {
            return self
        }
        let hasUnderline = current.bs_textUnderline(at: range.location) != nil
        base.performIncrementalEdit(selectedRange: range) { mutable in
            guard range.location + range.length <= mutable.length else { return }
            mutable.bs_set(textUnderline: hasUnderline ? nil : TextDecoration.decoration(with: .single), range: range)
        }
        return self
    }

    @discardableResult
    func toggleStrikethrough() -> BSTextWrapper<Base> {
        let range = base.selectedRange
        guard let current = base.attributedText,
              range.location != NSNotFound,
              range.length > 0,
              range.location + range.length <= current.length else {
            return self
        }
        let hasStrike = current.bs_textStrikethrough(at: range.location) != nil
        base.performIncrementalEdit(selectedRange: range) { mutable in
            guard range.location + range.length <= mutable.length else { return }
            mutable.bs_set(textStrikethrough: hasStrike ? nil : TextDecoration.decoration(with: .single), range: range)
        }
        return self
    }

    @discardableResult
    func insertAttachment(_ component: BSTextComponent) -> BSTextWrapper<Base> {
        let attachmentText = component.asAttributedString()
        let range = base.selectedRange
        let currentLength = base.attributedText?.length ?? 0
        let safeLoc = max(0, min(range.location == NSNotFound ? currentLength : range.location, currentLength))
        let safeLen = max(0, min(range.length, currentLength - safeLoc))
        let newSelection = NSRange(location: safeLoc + attachmentText.length, length: 0)
        base.performIncrementalEdit(selectedRange: newSelection) { mutable in
            let clampedLoc = max(0, min(safeLoc, mutable.length))
            let clampedLen = max(0, min(safeLen, mutable.length - clampedLoc))
            mutable.replaceCharacters(in: NSRange(location: clampedLoc, length: clampedLen), with: attachmentText)
        }
        return self
    }

    var canUndo: Bool {
        base._canUndo()
    }

    var canRedo: Bool {
        base._canRedo()
    }

    @discardableResult
    func saveUndoCheckpoint() -> BSTextWrapper<Base> {
        base._saveToUndoStack()
        return self
    }

    @discardableResult
    func undo() -> BSTextWrapper<Base> {
        base._undo()
        return self
    }

    @discardableResult
    func redo() -> BSTextWrapper<Base> {
        base._redo()
        return self
    }
}
