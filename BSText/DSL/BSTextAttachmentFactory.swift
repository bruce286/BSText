//
//  BSTextAttachmentFactory.swift
//  BSText
//
//  Unified attachment factory under `BSTextAttachment.*` returning `BSTextComponent`.
//

import UIKit

/// Unified entry point for creating rich-text attachments for both `@BSTextBuilder` and imperative APIs.
public enum BSTextAttachment {
    /// Embeds a static or animated `UIImage` aligned to a font baseline.
    public static func image(
        _ image: UIImage,
        size: CGSize? = nil,
        contentMode: UIView.ContentMode = .scaleAspectFit,
        alignTo font: UIFont? = nil,
        alignment: TextVerticalAlignment = .center
    ) -> BSTextComponent {
        let targetFont = font ?? UIFont.systemFont(ofSize: 15)
        let targetSize = size ?? image.size
        let attr = NSAttributedString.bs_attachmentString(
            with: image,
            contentMode: contentMode,
            attachmentSize: targetSize,
            alignTo: targetFont,
            alignment: alignment
        )
        return attr ?? NSAttributedString()
    }

    /// Embeds an SF Symbol tinted and sized consistently with the surrounding font.
    public static func symbol(
        _ name: String,
        font: UIFont = .systemFont(ofSize: 15),
        color: UIColor? = nil,
        configuration: UIImage.SymbolConfiguration? = nil,
        alignment: TextVerticalAlignment = .center
    ) -> BSTextComponent {
        let config = configuration ?? UIImage.SymbolConfiguration(font: font)
        guard var symbolImage = UIImage(systemName: name, withConfiguration: config) else {
            return NSAttributedString()
        }
        if let color = color {
            symbolImage = symbolImage.withTintColor(color, renderingMode: .alwaysOriginal)
        }
        return image(
            symbolImage,
            size: symbolImage.size,
            contentMode: .scaleAspectFit,
            alignTo: font,
            alignment: alignment
        )
    }

    /// Renders a crisp rounded pill/badge inline attachment without manual UILabel boilerplate.
    public static func badge(
        _ text: String,
        fill: UIColor,
        stroke: UIColor? = nil,
        strokeWidth: CGFloat = 0,
        cornerRadius: CGFloat? = nil,
        padding: UIEdgeInsets = UIEdgeInsets(top: 2, left: 6, bottom: 2, right: 6),
        font: UIFont = .systemFont(ofSize: 11, weight: .semibold),
        textColor: UIColor = .white,
        alignTo surroundingFont: UIFont? = nil,
        alignment: TextVerticalAlignment = .center,
        deleteConfirm: Bool = false
    ) -> BSTextComponent {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor
        ]
        let measured = (text as NSString).size(withAttributes: attrs)
        let width = ceil(measured.width + padding.left + padding.right)
        let height = ceil(measured.height + padding.top + padding.bottom)
        let size = CGSize(width: max(width, 1), height: max(height, 1))
        let radius = cornerRadius ?? (height * 0.5)

        let format = UIGraphicsImageRendererFormat()
        format.scale = TextUtilities.textScreenScale
        format.opaque = false
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            let inset = stroke != nil && strokeWidth > 0 ? strokeWidth * 0.5 : 0
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: radius)
            fill.setFill()
            path.fill()
            if let stroke = stroke, strokeWidth > 0 {
                stroke.setStroke()
                path.lineWidth = strokeWidth
                path.stroke()
            }
            let textOrigin = CGPoint(
                x: padding.left + (size.width - padding.left - padding.right - measured.width) * 0.5,
                y: padding.top + (size.height - padding.top - padding.bottom - measured.height) * 0.5
            )
            cg.saveGState()
            (text as NSString).draw(at: textOrigin, withAttributes: attrs)
            cg.restoreGState()
        }

        guard let attr = NSAttributedString.bs_attachmentString(
            with: rendered,
            contentMode: .scaleAspectFit,
            attachmentSize: size,
            alignTo: surroundingFont ?? font,
            alignment: alignment
        ) else {
            return NSAttributedString()
        }
        attr.bs_set(textBackedString: TextBackedString.stringWithString(text), range: NSRange(location: 0, length: attr.length))
        if deleteConfirm {
            attr.bs_set(textBinding: TextBinding.binding(with: true), range: NSRange(location: 0, length: attr.length))
        }
        return attr
    }

    /// Embeds an arbitrary `UIView` or `CALayer` attachment.
    @MainActor
    public static func view(
        _ content: UIView,
        size: CGSize? = nil,
        contentMode: UIView.ContentMode = .center,
        alignTo font: UIFont = .systemFont(ofSize: 15),
        alignment: TextVerticalAlignment = .center
    ) -> BSTextComponent {
        let targetSize = size ?? (content.bounds.size == .zero ? content.sizeThatFits(.zero) : content.bounds.size)
        return NSAttributedString.bs_attachmentString(
            with: content,
            contentMode: contentMode,
            attachmentSize: targetSize,
            alignTo: font,
            alignment: alignment
        ) ?? NSAttributedString()
    }

    /// Embeds a remote image with a **fixed placeholder size** so loading completion never
    /// triggers table/collection relayout or cell height jitter. In-flight loads are guarded
    /// by a token on the host `UIImageView` to prevent stale image overwrites on reuse.
    @MainActor
    public static func asyncImage(
        url: URL,
        size: CGSize,
        placeholder: UIImage? = nil,
        contentMode: UIView.ContentMode = .scaleAspectFill,
        cornerRadius: CGFloat = 0,
        alignTo font: UIFont = .systemFont(ofSize: 15),
        alignment: TextVerticalAlignment = .center,
        loader: BSTextImageLoader? = nil
    ) -> BSTextComponent {
        let hostView = BSTextAsyncImageView(frame: CGRect(origin: .zero, size: size))
        hostView.contentMode = contentMode
        hostView.clipsToBounds = true
        hostView.layer.cornerRadius = cornerRadius
        hostView.image = placeholder
        hostView.load(url: url, loader: loader ?? BSTextImagePipeline.shared.loader)

        return NSAttributedString.bs_attachmentString(
            with: hostView,
            contentMode: contentMode,
            attachmentSize: size,
            alignTo: font,
            alignment: alignment
        ) ?? NSAttributedString()
    }
}

private final class UncheckedAsyncImageViewBox: @unchecked Sendable {
    weak var view: BSTextAsyncImageView?
    init(_ view: BSTextAsyncImageView) { self.view = view }
}

/// Lightweight host image view with generation token cancellation for async attachments.
public final class BSTextAsyncImageView: UIImageView {
    private var loadGeneration: UInt64 = 0
    private var currentTask: BSTextImageLoadCancellable?
    public private(set) var currentURL: URL?

    public func load(url: URL, loader: BSTextImageLoader = BSTextImagePipeline.shared.loader) {
        currentTask?.cancel()
        currentTask = nil
        loadGeneration &+= 1
        let generation = loadGeneration
        currentURL = url

        let scale = TextUtilities.textScreenScale
        let hostBox = UncheckedAsyncImageViewBox(self)
        currentTask = loader.loadImage(from: url, scale: scale) { result in
            let apply: @Sendable () -> Void = {
                DispatchQueue.main.async {
                    guard let host = hostBox.view, host.loadGeneration == generation else { return }
                    host.currentTask = nil
                    if case .success(let loaded) = result {
                        host.image = loaded.image
                        if loaded.isAnimated {
                            host.startAnimating()
                        }
                    }
                }
            }
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    guard let host = hostBox.view, host.loadGeneration == generation else { return }
                    host.currentTask = nil
                    if case .success(let loaded) = result {
                        host.image = loaded.image
                        if loaded.isAnimated {
                            host.startAnimating()
                        }
                    }
                }
            } else {
                apply()
            }
        }
    }

    public func cancelLoading() {
        loadGeneration &+= 1
        currentTask?.cancel()
        currentTask = nil
    }

    deinit {
        currentTask?.cancel()
    }
}
