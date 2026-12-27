//
//  UIPasteboardExtension.swift
//  BSText
//
//  Created by BlueSky on 2018/11/8.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import UIKit
#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif

#if canImport(YYImage)
import YYImage
#endif

private enum PasteboardUTType {
    static var png: String {
        if #available(iOS 14.0, *) { return UTType.png.identifier }
        return "public.png"
    }
    static var jpeg: String {
        if #available(iOS 14.0, *) { return UTType.jpeg.identifier }
        return "public.jpeg"
    }
    static var gif: String {
        if #available(iOS 14.0, *) { return UTType.gif.identifier }
        return "com.compuserve.gif"
    }
    static var webP: String {
        if #available(iOS 14.0, *) { return UTType.webP.identifier }
        return "public.webp"
    }
    static var image: String {
        if #available(iOS 14.0, *) { return UTType.image.identifier }
        return "public.image"
    }
    static var plainText: String {
        if #available(iOS 14.0, *) { return UTType.utf8PlainText.identifier }
        return "public.utf8-plain-text"
    }
}

/**
 Extend UIPasteboard to support image and attributed string.
 */
extension UIPasteboard {
    
    @objc public static let UTTypeAttributedString = "com.BlueSky.PasteboardAttributedString"
    @objc public static let UTTypeWEBP = "public.webp"
    private static let legacyWEBPIdentifier = "com.google.webp"
    
    /*/< PNG file data */
    @objc public var bs_PNGData: Data? {
        set {
            if let aData = newValue {
                setData(aData, forPasteboardType: PasteboardUTType.png)
            }
        }
        get {
            return data(forPasteboardType: PasteboardUTType.png)
        }
    }
    
    /*/< JPEG file data */
    @objc public var bs_JPEGData: Data? {
        set {
            if let aData = newValue {
                setData(aData, forPasteboardType: PasteboardUTType.jpeg)
            }
        }
        get {
            return data(forPasteboardType: PasteboardUTType.jpeg)
        }
    }
    
    /*/< GIF file data */
    @objc public var bs_GIFData: Data? {
        set {
            if let aData = newValue {
                setData(aData, forPasteboardType: PasteboardUTType.gif)
            }
        }
        get {
            return data(forPasteboardType: PasteboardUTType.gif)
        }
    }
    
    /*/< WebP file data */
    @objc public var bs_WEBPData: Data? {
        set {
            if let aData = newValue {
                setData(aData, forPasteboardType: PasteboardUTType.webP)
            }
        }
        get {
            return data(forPasteboardType: PasteboardUTType.webP) ?? data(forPasteboardType: UIPasteboard.legacyWEBPIdentifier)
        }
    }
    
    /*/< image file data */
    @objc public var bs_ImageData: Data? {
        set {
            if let aData = newValue {
                setData(aData, forPasteboardType: PasteboardUTType.image)
            }
        }
        get {
            return data(forPasteboardType: PasteboardUTType.image)
        }
    }
    
    /// Attributed string,
    /// Set this attributed will also set the string property which is copy from the attributed string.
    /// If the attributed string contains one or more image, it will also set the `images` property.
    @objc public var bs_AttributedString: NSAttributedString? {
        
        set {
            guard let attrValue = newValue else {
                string = nil
                return
            }
            var newItems: [[String: Any]] = []
            let fullRange = NSRange(location: 0, length: attrValue.length)
            var primaryItem: [String: Any] = [:]
            if let plainText = attrValue.bs_plainText(for: fullRange) {
                primaryItem[PasteboardUTType.plainText] = plainText
            }
            if let data = attrValue.bs_archiveToData() {
                primaryItem[UIPasteboard.UTTypeAttributedString] = data
            }
            if !primaryItem.isEmpty {
                newItems.append(primaryItem)
            }
            
            attrValue.enumerateAttribute(NSAttributedString.Key(rawValue: TextAttribute.textAttachmentAttributeName), in: fullRange, options: .longestEffectiveRangeNotRequired, using: { atta, range, stop in
                
                guard let attachment = atta as? TextAttachment else {
                    return
                }
                
                // save image
                var simpleImage: UIImage? = nil
                if let img = attachment.content as? UIImage {
                    simpleImage = img
                } else if let imgView = attachment.content as? UIImageView {
                    simpleImage = Thread.isMainThread ? MainActor.assumeIsolated { imgView.image } : nil
                }

                if let anImage = simpleImage {
                    newItems.append(["com.apple.uikit.image": anImage])
                }
                
                #if canImport(YYImage)
                // save animated image
                if let imageView = attachment.content as? UIImageView,
                   let image = Thread.isMainThread ? MainActor.assumeIsolated { imageView.image } : nil,
                   image is YYImage,
                   let data = image.value(forKey: "animatedImageData") as? Data {
                    let type = image.value(forKey: "animatedImageType") as? UInt ?? 0
                    switch type {
                    case YYImageType.GIF.rawValue:
                        newItems.append([PasteboardUTType.gif: data])
                    case YYImageType.PNG.rawValue:
                        // APNG
                        newItems.append([PasteboardUTType.png: data])
                    case YYImageType.webP.rawValue:
                        newItems.append([PasteboardUTType.webP: data])
                    default:
                        break
                    }
                }
                #endif
            })
            self.items = newItems
        }
        get {
            for item in items {
                if let data = item[UIPasteboard.UTTypeAttributedString] as? Data {
                    return NSAttributedString.bs_unarchive(from: data)
                }
            }
            return nil
        }
    }
}
