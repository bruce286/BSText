//
//  UIPasteboardExtension.swift
//  BSTextEditor
//
//  Extends UIPasteboard with image and versioned `BSTextDocument` / legacy attributed string support.
//

import UIKit
import BSTextCore
import BSTextRender
#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif

private enum PasteboardUTType {
    static var png: String { UTType.png.identifier }
    static var jpeg: String { UTType.jpeg.identifier }
    static var gif: String { UTType.gif.identifier }
    static var webP: String { UTType.webP.identifier }
    static var image: String { UTType.image.identifier }
    static var plainText: String { UTType.utf8PlainText.identifier }
}

extension UIPasteboard {

    @objc public static let UTTypeBSTextDocument = "com.BlueSky.BSTextDocument"
    @objc public static let UTTypeAttributedString = "com.BlueSky.PasteboardAttributedString"
    @objc public static let UTTypeWEBP = "public.webp"
    private static let legacyWEBPIdentifier = "com.google.webp"

    /// PNG file data.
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

    /// JPEG file data.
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

    /// GIF file data.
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

    /// WebP file data.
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

    /// Image file data.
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

    /// Versioned JSON `BSTextDocument` payload stored under `UTTypeBSTextDocument`.
    public var bs_Document: BSTextDocument? {
        set {
            guard let doc = newValue else {
                string = nil
                return
            }
            var primaryItem: [String: Any] = [PasteboardUTType.plainText: doc.plainText]
            if let jsonData = try? doc.encodeToJSONData() {
                primaryItem[UIPasteboard.UTTypeBSTextDocument] = jsonData
            }
            if let legacyData = doc.toNSAttributedString()._bs_archiveToData() {
                primaryItem[UIPasteboard.UTTypeAttributedString] = legacyData
            }
            self.items = [primaryItem]
        }
        get {
            for item in items {
                if let jsonData = item[UIPasteboard.UTTypeBSTextDocument] as? Data,
                   let doc = try? BSTextDocument.decode(from: jsonData, rangePolicy: .dropInvalid) {
                    return doc
                }
            }
            return nil
        }
    }

    /// Attributed string serialized as both `UTTypeBSTextDocument` (JSON) and legacy `UTTypeAttributedString`.
    /// On read, prefers `UTTypeBSTextDocument` and falls back to `UTTypeAttributedString`.
    @objc public var bs_AttributedString: NSAttributedString? {
        set {
            guard let attrValue = newValue else {
                string = nil
                return
            }
            var newItems: [[String: Any]] = []
            let fullRange = NSRange(location: 0, length: attrValue.length)
            var primaryItem: [String: Any] = [:]
            if let plainText = attrValue._bs_plainText(for: fullRange) {
                primaryItem[PasteboardUTType.plainText] = plainText
            }
            let doc = BSTextDocument(nsAttributedString: attrValue)
            if let jsonData = try? doc.encodeToJSONData() {
                primaryItem[UIPasteboard.UTTypeBSTextDocument] = jsonData
            }
            if let data = attrValue._bs_archiveToData() {
                primaryItem[UIPasteboard.UTTypeAttributedString] = data
            }
            if !primaryItem.isEmpty {
                newItems.append(primaryItem)
            }

            attrValue.enumerateAttribute(NSAttributedString.Key(rawValue: TextAttribute.textAttachmentAttributeName), in: fullRange, options: .longestEffectiveRangeNotRequired) { atta, _, _ in
                guard let attachment = atta as? TextAttachment else {
                    return
                }

                var simpleImage: UIImage?
                if let img = attachment.content as? UIImage {
                    simpleImage = img
                } else if let imgView = attachment.content as? UIImageView {
                    simpleImage = Thread.isMainThread ? MainActor.assumeIsolated { imgView.image } : nil
                }

                if let anImage = simpleImage {
                    newItems.append(["com.apple.uikit.image": anImage])
                    if let entry = BSTextImagePipeline.shared.loader.animatedImagePasteboardData(for: anImage) {
                        newItems.append([entry.pasteboardType: entry.data])
                    }
                }
            }
            self.items = newItems
        }
        get {
            for item in items {
                if let jsonData = item[UIPasteboard.UTTypeBSTextDocument] as? Data,
                   let doc = try? BSTextDocument.decode(from: jsonData, rangePolicy: .dropInvalid) {
                    return doc.toNSAttributedString()
                }
                if let data = item[UIPasteboard.UTTypeAttributedString] as? Data {
                    return NSAttributedString._bs_unarchive(from: data)
                }
            }
            return nil
        }
    }
}
