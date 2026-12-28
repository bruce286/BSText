//
//  BSTextUIKitBridge.swift
//  BSTextRender
//
//  UIKit <-> BSTextCore token bridges and idempotent archive class registration bootstrap.
//

@_exported import BSTextCore
import UIKit

public extension UIColor {
    /// Converts this `UIColor` into a platform-neutral `BSTextColorToken` capturing light and dark variants.
    var bs_colorToken: BSTextColorToken {
        var lightRGBA = (r: CGFloat(0), g: CGFloat(0), b: CGFloat(0), a: CGFloat(1))
        var darkRGBA = (r: CGFloat(0), g: CGFloat(0), b: CGFloat(0), a: CGFloat(1))
        let lightTraits = UITraitCollection(userInterfaceStyle: .light)
        let darkTraits = UITraitCollection(userInterfaceStyle: .dark)
        let lightColor = resolvedColor(with: lightTraits)
        let darkColor = resolvedColor(with: darkTraits)
        lightColor.getRed(&lightRGBA.r, green: &lightRGBA.g, blue: &lightRGBA.b, alpha: &lightRGBA.a)
        darkColor.getRed(&darkRGBA.r, green: &darkRGBA.g, blue: &darkRGBA.b, alpha: &darkRGBA.a)

        let isDynamic = lightRGBA.r != darkRGBA.r ||
            lightRGBA.g != darkRGBA.g ||
            lightRGBA.b != darkRGBA.b ||
            lightRGBA.a != darkRGBA.a
        if isDynamic {
            let light = BSTextColorToken.rgba(r: lightRGBA.r, g: lightRGBA.g, b: lightRGBA.b, a: lightRGBA.a)
            let dark = BSTextColorToken.rgba(r: darkRGBA.r, g: darkRGBA.g, b: darkRGBA.b, a: darkRGBA.a)
            let id = "uicolor:\(lightRGBA.r),\(lightRGBA.g),\(lightRGBA.b),\(lightRGBA.a)|\(darkRGBA.r),\(darkRGBA.g),\(darkRGBA.b),\(darkRGBA.a)"
            return .dynamic(id: id) { context in
                let target = context.colorScheme == .dark ? dark : light
                return target.resolveCGColor(in: context)
            }
        }
        return .rgba(r: lightRGBA.r, g: lightRGBA.g, b: lightRGBA.b, a: lightRGBA.a)
    }

    /// Creates a `UIColor` backed by a `BSTextColorToken`.
    convenience init(bsToken token: BSTextColorToken) {
        self.init { traits in
            let context = traits.bs_renderContext
            return UIColor(cgColor: token.resolveCGColor(in: context))
        }
    }
}

public extension UIFont {
    /// Converts this `UIFont` into a platform-neutral `BSTextFontDescriptor`.
    var bs_fontDescriptor: BSTextFontDescriptor {
        let symbolic = fontDescriptor.symbolicTraits
        var traits: BSTextFontDescriptor.Traits = []
        if symbolic.contains(.traitBold) { traits.insert(.bold) }
        if symbolic.contains(.traitItalic) { traits.insert(.italic) }
        if symbolic.contains(.traitMonoSpace) { traits.insert(.monospace) }
        return BSTextFontDescriptor(
            postScriptName: fontName,
            size: pointSize,
            traits: traits
        )
    }

    /// Creates a `UIFont` from a `BSTextFontDescriptor`.
    convenience init(bsDescriptor descriptor: BSTextFontDescriptor) {
        let ctFont = descriptor.makeCTFont()
        self.init(descriptor: CTFontCopyFontDescriptor(ctFont) as UIFontDescriptor, size: descriptor.size)
    }
}

public extension UITraitCollection {
    /// Builds a `BSTextRenderContext` snapshot matching this trait collection.
    var bs_renderContext: BSTextRenderContext {
        let scheme: BSTextRenderContext.ColorScheme = userInterfaceStyle == .dark ? .dark : .light
        let contrast: BSTextRenderContext.Contrast = accessibilityContrast == .high ? .high : .standard
        let direction: BSTextRenderContext.LayoutDirection = layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        let scale = displayScale > 0 ? displayScale : 1
        return BSTextRenderContext(
            displayScale: scale,
            colorScheme: scheme,
            contrast: contrast,
            layoutDirection: direction,
            contentSizeCategory: preferredContentSizeCategory.rawValue,
            pixelSnapPolicy: .nearestPixel
        )
    }
}

public extension UIEdgeInsets {
    /// Converts `UIEdgeInsets` into platform-neutral `BSTextEdgeInsets`.
    var bs_edgeInsets: BSTextEdgeInsets {
        BSTextEdgeInsets(top: top, left: left, bottom: bottom, right: right)
    }

    /// Creates `UIEdgeInsets` from `BSTextEdgeInsets`.
    init(bsEdgeInsets insets: BSTextEdgeInsets) {
        self.init(top: insets.top, left: insets.left, bottom: insets.bottom, right: insets.right)
    }
}

public extension UIView.ContentMode {
    /// Converts `UIView.ContentMode` into platform-neutral `BSTextContentFitMode`.
    var bs_contentFitMode: BSTextContentFitMode {
        BSTextContentFitMode(rawValue: rawValue) ?? .scaleToFill
    }
}

/// Idempotent one-time registration of UIKit & `BSTextRender` archive classes into `BSTextCoreArchiverRegistry`.
package enum BSTextRenderArchiveBootstrap {
    private static let _once: Void = {
        BSTextCoreArchiverRegistry.registerAllowedClasses([
            UIColor.self,
            UIFont.self,
            UIFontDescriptor.self,
            UIImage.self,
            UIBezierPath.self,
            NSParagraphStyle.self,
            NSMutableParagraphStyle.self,
            NSTextTab.self,
            NSShadow.self,
            NSTextAttachment.self,
            BSCGColor.self,
            BSCGImage.self,
            TextShadow.self,
            TextDecoration.self,
            TextBorder.self,
            TextAttachment.self,
            TextHighlight.self,
            TextContainer.self,
            TextLinePositionSimpleModifier.self,
            TextLayout.self,
            BSLabel.self
        ])
    }()

    package static func ensureRegistered() {
        _ = _once
    }
}
