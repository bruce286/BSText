//
//  BSTextInlineAttachment.swift
//  BSTextSwiftUI
//
//  Value-type inline SwiftUI attachment descriptors and `@BSTextSwiftUIBuilder` result builder.
//  Never embeds UIView or UIHostingController inside NSAttributedString; writes only U+FFFC,
//  BSAttachmentSpec metadata, and CTRunDelegate metrics for Overlay rendering.
//

import SwiftUI
import CoreText
import BSTextCore
import BSTextRender

/// Describes a SwiftUI view rendered in an overlay anchored to a layout `BSAttachmentPlacement`.
@available(iOS 16.0, *)
public struct BSTextInlineAttachmentEntry: Identifiable {
    public let id: BSAttachmentID
    public let fixedSize: CGSize?
    public let baselineOffset: CGFloat
    public let accessibilityLabel: String?
    private let contentBuilder: @MainActor () -> AnyView

    public init<Content: View>(
        id: BSAttachmentID,
        fixedSize: CGSize? = nil,
        baselineOffset: CGFloat = 0,
        accessibilityLabel: String? = nil,
        @ViewBuilder content: @escaping @MainActor () -> Content
    ) {
        self.id = id
        self.fixedSize = fixedSize
        self.baselineOffset = baselineOffset
        self.accessibilityLabel = accessibilityLabel
        self.contentBuilder = { AnyView(content()) }
    }

    @MainActor
    func makeView() -> AnyView {
        contentBuilder()
    }
}

@available(iOS 16.0, *)
private func bsSanitizedAttachmentSize(_ raw: CGSize) -> CGSize {
    CGSize(
        width: raw.width.isFinite ? max(0, raw.width) : 0,
        height: raw.height.isFinite ? max(0, raw.height) : 0
    )
}

/// Inline SwiftUI view placeholder that emits only `U+FFFC`, `BSAttachmentSpec`, and
/// `TextRunDelegate` / `kCTRunDelegateAttributeName` into the attributed string buffer.
@available(iOS 16.0, *)
public struct BSTextInlineAttachment<Content: View>: BSTextComponent {
    public static var defaultPlaceholderSize: CGSize {
        CGSize(width: 24, height: 18)
    }

    public let id: BSAttachmentID
    public let size: CGSize?
    public let baselineOffset: CGFloat
    public let accessibilityLabel: String?
    private let content: @MainActor () -> Content

    public init(
        id: BSAttachmentID = BSAttachmentID(rawValue: UUID().uuidString),
        size: CGSize? = nil,
        baselineOffset: CGFloat = 0,
        accessibilityLabel: String? = nil,
        @ViewBuilder content: @escaping @MainActor () -> Content
    ) {
        self.id = id
        self.size = size
        self.baselineOffset = baselineOffset
        self.accessibilityLabel = accessibilityLabel
        self.content = content
    }

    public func write(into buffer: inout BSTextBuilderBuffer) {
        append(to: &buffer)
    }

    public func append(to buffer: inout BSTextBuilderBuffer) {
        let effectiveSize = bsSanitizedAttachmentSize(size ?? Self.defaultPlaceholderSize)
        var payload: [String: BSJSONValue] = [:]
        if let label = accessibilityLabel {
            payload["accessibilityLabel"] = .string(label)
        }
        let spec = BSAttachmentSpec(
            id: id,
            kind: .customView,
            size: BSSize(effectiveSize),
            alignment: .center,
            contentMode: .center,
            insets: .zero,
            backedText: nil,
            deleteConfirm: false,
            payload: payload
        )
        let delegate = TextRunDelegate()
        delegate.width = effectiveSize.width
        delegate.ascent = max(0, effectiveSize.height + baselineOffset)
        delegate.descent = max(0, -baselineOffset)

        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key("BSTextAttachmentSpec"): spec,
            NSAttributedString.Key(rawValue: kCTRunDelegateAttributeName as String): delegate.ctRunDelegate
        ]
        buffer.append("\u{FFFC}", attributes: attrs)
    }

    func makeEntry() -> BSTextInlineAttachmentEntry {
        let contentBuilder = content
        let resolvedSize = size.map(bsSanitizedAttachmentSize)
        return BSTextInlineAttachmentEntry(
            id: id,
            fixedSize: resolvedSize,
            baselineOffset: baselineOffset,
            accessibilityLabel: accessibilityLabel,
            content: contentBuilder
        )
    }
}

/// Result produced by `@BSTextSwiftUIBuilder` combining attributed text and overlay entries.
@available(iOS 16.0, *)
public struct BSTextSwiftUIBuiltContent {
    public let attributedText: NSAttributedString
    public let attachments: [BSTextInlineAttachmentEntry]

    public init(
        attributedText: NSAttributedString,
        attachments: [BSTextInlineAttachmentEntry] = []
    ) {
        self.attributedText = attributedText
        self.attachments = attachments
    }
}

/// Result builder supporting plain strings, attributed strings, DSL spans, inline SwiftUI
/// attachments, and standard control flow.
@available(iOS 16.0, *)
@resultBuilder
public struct BSTextSwiftUIBuilder {
    public static func buildExpression(_ expression: BSTextSwiftUIBuiltContent) -> BSTextSwiftUIBuiltContent {
        expression
    }

    public static func buildExpression(_ expression: String) -> BSTextSwiftUIBuiltContent {
        BSTextSwiftUIBuiltContent(attributedText: NSAttributedString(string: expression))
    }

    public static func buildExpression(_ expression: NSAttributedString) -> BSTextSwiftUIBuiltContent {
        let copy = (expression.copy() as? NSAttributedString) ?? expression
        return BSTextSwiftUIBuiltContent(attributedText: copy)
    }

    public static func buildExpression(_ expression: AttributedString) -> BSTextSwiftUIBuiltContent {
        BSTextSwiftUIBuiltContent(attributedText: expression.bs.toNSAttributedString())
    }

    public static func buildExpression(_ expression: BSTextBuilderSpan) -> BSTextSwiftUIBuiltContent {
        BSTextSwiftUIBuiltContent(attributedText: expression.build())
    }

    public static func buildExpression<Content: View>(
        _ expression: BSTextInlineAttachment<Content>
    ) -> BSTextSwiftUIBuiltContent {
        var buffer = BSTextBuilderBuffer()
        expression.append(to: &buffer)
        return BSTextSwiftUIBuiltContent(
            attributedText: buffer.build(),
            attachments: [expression.makeEntry()]
        )
    }

    public static func buildExpression<Component: BSTextComponent>(
        _ expression: Component
    ) -> BSTextSwiftUIBuiltContent {
        BSTextSwiftUIBuiltContent(attributedText: expression.asAttributedString())
    }

    public static func buildBlock(_ components: BSTextSwiftUIBuiltContent...) -> BSTextSwiftUIBuiltContent {
        combine(components)
    }

    public static func buildOptional(_ component: BSTextSwiftUIBuiltContent?) -> BSTextSwiftUIBuiltContent {
        component ?? BSTextSwiftUIBuiltContent(attributedText: NSAttributedString())
    }

    public static func buildEither(first component: BSTextSwiftUIBuiltContent) -> BSTextSwiftUIBuiltContent {
        component
    }

    public static func buildEither(second component: BSTextSwiftUIBuiltContent) -> BSTextSwiftUIBuiltContent {
        component
    }

    public static func buildArray(_ components: [BSTextSwiftUIBuiltContent]) -> BSTextSwiftUIBuiltContent {
        combine(components)
    }

    public static func buildLimitedAvailability(_ component: BSTextSwiftUIBuiltContent) -> BSTextSwiftUIBuiltContent {
        component
    }

    public static func buildFinalResult(_ component: BSTextSwiftUIBuiltContent) -> BSTextSwiftUIBuiltContent {
        component
    }

    private static func combine(_ components: [BSTextSwiftUIBuiltContent]) -> BSTextSwiftUIBuiltContent {
        let storage = NSMutableAttributedString()
        var entries: [BSTextInlineAttachmentEntry] = []
        for component in components {
            if component.attributedText.length > 0 {
                storage.append(component.attributedText)
            }
            if !component.attachments.isEmpty {
                entries.append(contentsOf: component.attachments)
            }
        }
        let immutable = (storage.copy() as? NSAttributedString) ?? storage
        return BSTextSwiftUIBuiltContent(attributedText: immutable, attachments: entries)
    }
}
