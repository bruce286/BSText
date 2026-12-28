//
//  BSAttachmentViewProvider.swift
//  BSTextRender
//
//  Value-type highlight callback context and main-actor UIView attachment provider protocol.
//

import BSTextCore
import UIKit

/// Context passed to `onAction` when a user taps or long-presses a `.bsHighlightSpec` range.
public struct BSHighlightContext: Hashable, Sendable {
    public enum Trigger: String, Codable, Hashable, Sendable {
        case tap
        case longPress
    }

    public let documentRange: BSTextUTF16Range
    public let rect: CGRect
    public let substring: String
    public let trigger: Trigger
    public let userInfo: [String: BSJSONValue]?

    public init(
        documentRange: BSTextUTF16Range,
        rect: CGRect,
        substring: String,
        trigger: Trigger = .tap,
        userInfo: [String: BSJSONValue]? = nil
    ) {
        self.documentRange = documentRange
        self.rect = rect
        self.substring = substring
        self.trigger = trigger
        self.userInfo = userInfo
    }
}

/// Main-actor lifecycle provider for custom `UIView` attachments driven by pure-value `BSAttachmentSpec`.
/// Keeps `UIView` instances strictly out of `BSTextDocument`, `NSAttributedString`, and CoreText caches.
@MainActor
public protocol BSAttachmentViewProvider: AnyObject {
    func makeView(for spec: BSAttachmentSpec) -> UIView
    func updateView(_ view: UIView, for spec: BSAttachmentSpec)
    func recycleView(_ view: UIView, for id: BSAttachmentID)
}

public extension BSAttachmentViewProvider {
    func updateView(_ view: UIView, for spec: BSAttachmentSpec) {}
    func recycleView(_ view: UIView, for id: BSAttachmentID) {}
}
