//
//  BSAccessibilityContainer.swift
//  BSTextRender
//
//  Semantic VoiceOver virtual element tree and custom rotors for links and attachments.
//

import BSTextCore
import UIKit

/// Controls how `BSLabel` and editable text views expose VoiceOver accessibility trees.
public enum BSAccessibilityMode: Int, Sendable, Hashable {
    case automatic = 0
    case singleElement = 1
    case segmented = 2
}

/// Immutable VoiceOver configuration shared across `BSLabel`, editable views, and SwiftUI wrappers.
public struct BSTextAccessibilityConfiguration: Sendable, Hashable {
    public var mode: BSAccessibilityMode
    public var enableLinkCustomRotor: Bool
    public var attachmentRotorTitle: String

    public init(
        mode: BSAccessibilityMode = .automatic,
        enableLinkCustomRotor: Bool = true,
        attachmentRotorTitle: String = "Attachments"
    ) {
        self.mode = mode
        self.enableLinkCustomRotor = enableLinkCustomRotor
        self.attachmentRotorTitle = attachmentRotorTitle
    }
}

/// Semantic virtual element representing a plain-text segment, link highlight, or inline attachment.
@MainActor
public final class BSTextVirtualAccessibilityElement: UIAccessibilityElement {
    public enum Kind: Sendable, Hashable {
        case staticText
        case link
        case attachment
    }

    public let kind: Kind
    public let characterRange: NSRange
    public let layoutRect: CGRect
    private let activateHandler: (() -> Bool)?

    public init(
        accessibilityContainer container: Any,
        kind: Kind,
        characterRange: NSRange,
        layoutRect: CGRect,
        frameInContainerSpace: CGRect,
        label: String?,
        traits: UIAccessibilityTraits,
        onActivate: (() -> Bool)? = nil
    ) {
        self.kind = kind
        self.characterRange = characterRange
        self.layoutRect = layoutRect
        self.activateHandler = onActivate
        super.init(accessibilityContainer: container)
        self.accessibilityLabel = label
        self.accessibilityTraits = traits
        self.accessibilityFrameInContainerSpace = frameInContainerSpace
    }

    public override func accessibilityActivate() -> Bool {
        return activateHandler?() ?? false
    }
}

/// Stateless builder producing semantic accessibility trees and custom rotors.
@MainActor
public enum BSAccessibilityContainer {

    public static func shouldUseSegmentedTree(
        mode: BSAccessibilityMode,
        isEditableInput: Bool,
        hasInteractiveHighlights: Bool,
        hasAccessibleAttachments: Bool
    ) -> Bool {
        switch mode {
        case .singleElement:
            return false
        case .segmented:
            return true
        case .automatic:
            return !isEditableInput && (hasInteractiveHighlights || hasAccessibleAttachments)
        }
    }

    public static func buildElements(
        container: UIView,
        sourceText: NSAttributedString,
        snapshot: BSLayoutSnapshot?,
        layoutDirection: UIUserInterfaceLayoutDirection,
        convertRectFromLayout: (CGRect) -> CGRect,
        activateHighlight: @escaping (NSRange, CGRect) -> Bool
    ) -> [BSTextVirtualAccessibilityElement] {
        let fullLength = sourceText.length
        guard fullLength > 0 else { return [] }
        let fullRange = NSRange(location: 0, length: fullLength)
        let nsString = sourceText.string as NSString
        let plainForSnapshot = sourceText.string

        struct RawSegment {
            let kind: BSTextVirtualAccessibilityElement.Kind
            let range: NSRange
            let label: String
            let traits: UIAccessibilityTraits
            let isActivatable: Bool
        }

        // Collect interactive highlights and standalone attachments as non-overlapping spans.
        var spans: [RawSegment] = []

        var highlightRanges: [NSRange] = []
        sourceText.enumerateAttributes(in: fullRange, options: []) { attrs, range, _ in
            let spec = attrs[.bsHighlightSpec] as? BSHighlightSpec
            let legacyHighlight = attrs[.bsHighlight] as? TextHighlight
            if spec != nil || legacyHighlight != nil {
                highlightRanges.append(range)
                let label = resolveHighlightLabel(
                    spec: spec,
                    highlight: legacyHighlight,
                    sourceText: sourceText,
                    range: range
                )
                guard !label.isEmpty else { return }
                let traits: UIAccessibilityTraits = .link
                spans.append(RawSegment(
                    kind: .link,
                    range: range,
                    label: label,
                    traits: traits,
                    isActivatable: true
                ))
            }
        }

        sourceText.enumerateAttributes(in: fullRange, options: []) { attrs, range, _ in
            // Skip attachments that are already contained inside a highlight link range.
            if highlightRanges.contains(where: { NSIntersectionRange($0, range).length > 0 }) {
                return
            }
            let spec = attrs[.bsAttachmentSpec] as? BSAttachmentSpec
            let legacyAttachment = attrs[.bsAttachment] as? TextAttachment
            guard spec != nil || legacyAttachment != nil else { return }
            let label = resolveAttachmentLabel(
                spec: spec,
                attachment: legacyAttachment,
                sourceText: sourceText,
                range: range
            )
            guard !label.isEmpty else { return }
            spans.append(RawSegment(
                kind: .attachment,
                range: range,
                label: label,
                traits: .image,
                isActivatable: false
            ))
        }

        spans.sort { lhs, rhs in
            if lhs.range.location != rhs.range.location {
                return lhs.range.location < rhs.range.location
            }
            return lhs.range.length < rhs.range.length
        }

        // Fill gaps between special spans with plain-text `.staticText` segments.
        var allSegments: [RawSegment] = []
        var cursor = 0
        for span in spans {
            if span.range.location > cursor {
                let gapRange = NSRange(location: cursor, length: span.range.location - cursor)
                let text = nsString.substring(with: gapRange)
                    .replacingOccurrences(of: "\u{FFFC}", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    allSegments.append(RawSegment(
                        kind: .staticText,
                        range: gapRange,
                        label: text,
                        traits: .staticText,
                        isActivatable: false
                    ))
                }
            }
            if span.range.location >= cursor {
                allSegments.append(span)
                cursor = span.range.location + span.range.length
            }
        }
        if cursor < fullLength {
            let tailRange = NSRange(location: cursor, length: fullLength - cursor)
            let text = nsString.substring(with: tailRange)
                .replacingOccurrences(of: "\u{FFFC}", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                allSegments.append(RawSegment(
                    kind: .staticText,
                    range: tailRange,
                    label: text,
                    traits: .staticText,
                    isActivatable: false
                ))
            }
        }

        func layoutRect(for range: NSRange, kind: BSTextVirtualAccessibilityElement.Kind) -> CGRect {
            if let snapshot = snapshot {
                if kind == .attachment,
                   let placement = snapshot.attachments.first(where: {
                       NSIntersectionRange($0.stringRange.nsRange, range).length > 0
                   }) {
                    return placement.rect
                }
                let rects = snapshot.selectionRects(for: range, inPlainText: plainForSnapshot)
                if let first = rects.first {
                    return rects.dropFirst().reduce(first) { $0.union($1) }
                }
            }
            return container.bounds
        }

        var elements: [BSTextVirtualAccessibilityElement] = []
        elements.reserveCapacity(allSegments.count)
        for segment in allSegments {
            let rawRect = layoutRect(for: segment.range, kind: segment.kind)
            let converted = convertRectFromLayout(rawRect)
            let finalFrame = converted.isNull || converted.isEmpty ? container.bounds : converted
            let rangeCopy = segment.range
            let onActivate: (() -> Bool)? = segment.isActivatable ? {
                activateHighlight(rangeCopy, finalFrame)
            } : nil
            elements.append(BSTextVirtualAccessibilityElement(
                accessibilityContainer: container,
                kind: segment.kind,
                characterRange: segment.range,
                layoutRect: rawRect,
                frameInContainerSpace: finalFrame,
                label: segment.label,
                traits: segment.traits,
                onActivate: onActivate
            ))
        }

        if layoutDirection == .rightToLeft {
            elements.sort { lhs, rhs in
                let tolerance = max(4, min(lhs.layoutRect.height, rhs.layoutRect.height) * 0.5)
                if abs(lhs.layoutRect.midY - rhs.layoutRect.midY) <= tolerance {
                    return lhs.layoutRect.minX > rhs.layoutRect.minX
                }
                return lhs.layoutRect.minY < rhs.layoutRect.minY
            }
        }

        return elements
    }

    public static func buildCustomRotors(
        elements: [BSTextVirtualAccessibilityElement],
        enableLinkRotor: Bool,
        attachmentRotorTitle: String,
        onNavigate: ((BSTextVirtualAccessibilityElement) -> Void)? = nil
    ) -> [UIAccessibilityCustomRotor] {
        var rotors: [UIAccessibilityCustomRotor] = []

        if enableLinkRotor {
            let links = elements.filter { $0.kind == .link }
            if !links.isEmpty {
                let linkRotor = UIAccessibilityCustomRotor(systemType: .link) { predicate in
                    guard let target = findRotorTarget(in: links, predicate: predicate) else {
                        return nil
                    }
                    onNavigate?(target)
                    return UIAccessibilityCustomRotorItemResult(targetElement: target, targetRange: nil)
                }
                rotors.append(linkRotor)
            }
        }

        let attachments = elements.filter { $0.kind == .attachment }
        if !attachments.isEmpty {
            let attachmentRotor = UIAccessibilityCustomRotor(name: attachmentRotorTitle) { predicate in
                guard let target = findRotorTarget(in: attachments, predicate: predicate) else {
                    return nil
                }
                onNavigate?(target)
                return UIAccessibilityCustomRotorItemResult(targetElement: target, targetRange: nil)
            }
            rotors.append(attachmentRotor)
        }

        return rotors
    }

    private static func findRotorTarget(
        in items: [BSTextVirtualAccessibilityElement],
        predicate: UIAccessibilityCustomRotorSearchPredicate
    ) -> BSTextVirtualAccessibilityElement? {
        guard !items.isEmpty else { return nil }
        let currentElement = predicate.currentItem.targetElement as? BSTextVirtualAccessibilityElement
        let currentIndex = currentElement.flatMap { current in
            items.firstIndex(where: { $0 === current })
        }

        switch predicate.searchDirection {
        case .next:
            if let idx = currentIndex {
                let nextIdx = idx + 1
                return nextIdx < items.count ? items[nextIdx] : nil
            }
            return items.first
        case .previous:
            if let idx = currentIndex {
                let prevIdx = idx - 1
                return prevIdx >= 0 ? items[prevIdx] : nil
            }
            return items.last
        @unknown default:
            return nil
        }
    }

    private static func resolveHighlightLabel(
        spec: BSHighlightSpec?,
        highlight: TextHighlight?,
        sourceText: NSAttributedString,
        range: NSRange
    ) -> String {
        if let explicit = spec?.accessibilityLabel?.trimmingCharacters(in: .whitespacesAndNewlines), !explicit.isEmpty {
            return explicit
        }
        if let userLabel = (highlight?.userInfo?["accessibilityLabel"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !userLabel.isEmpty {
            return userLabel
        }
        var attachmentLabel: String?
        sourceText.enumerateAttributes(in: range, options: []) { attrs, attRange, stop in
            let label = resolveAttachmentLabel(
                spec: attrs[.bsAttachmentSpec] as? BSAttachmentSpec,
                attachment: attrs[.bsAttachment] as? TextAttachment,
                sourceText: sourceText,
                range: attRange
            )
            if !label.isEmpty {
                attachmentLabel = label
                stop.pointee = true
            }
        }
        if let attachmentLabel = attachmentLabel, !attachmentLabel.isEmpty {
            return attachmentLabel
        }
        let raw = (sourceText.string as NSString).substring(with: range)
            .replacingOccurrences(of: "\u{FFFC}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !raw.isEmpty {
            return raw
        }
        if let plain = sourceText._bs_plainText(for: range)?
            .replacingOccurrences(of: "\u{FFFC}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines), !plain.isEmpty {
            return plain
        }
        return ""
    }

    private static func resolveAttachmentLabel(
        spec: BSAttachmentSpec?,
        attachment: TextAttachment?,
        sourceText: NSAttributedString,
        range: NSRange
    ) -> String {
        if let backed = spec?.backedText?.trimmingCharacters(in: .whitespacesAndNewlines), !backed.isEmpty {
            return backed
        }
        if case .string(let payloadLabel)? = spec?.payload["accessibilityLabel"] {
            let trimmed = payloadLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        if let content = attachment?.content {
            if let view = content as? UIView, let label = view.accessibilityLabel?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty {
                return label
            }
            if let obj = content as? NSObject, let label = obj.accessibilityLabel?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty {
                return label
            }
        }
        if let userLabel = (attachment?.userInfo?["accessibilityLabel"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !userLabel.isEmpty {
            return userLabel
        }
        if let plain = sourceText._bs_plainText(for: range)?
            .replacingOccurrences(of: "\u{FFFC}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines), !plain.isEmpty {
            return plain
        }
        return ""
    }
}
