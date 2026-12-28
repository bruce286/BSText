//
//  ParagraphStyleExtension.swift
//  BSText
//
//  Created by BlueSky on 2018/10/23.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import BSTextCore
import UIKit

/**
 Provides extensions for `NSParagraphStyle` to work with CoreText.
 */
public extension NSParagraphStyle {
    /**
     Creates a new NSParagraphStyle object from the CoreText Style.
     
     @param ctStyle CoreText Paragraph Style.
     
     @return a new NSParagraphStyle
     */
    @objc(bs_styleWithCTStyle:)
    class func bs_styleWith(ctStyle: CTParagraphStyle) -> NSParagraphStyle {
        
        let style = NSMutableParagraphStyle()
        
        var lineSpacing: CGFloat = 0
        
        // MARK: - YYText 中用的是 kCTParagraphStyleSpecifierLineSpacing
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.lineSpacingAdjustment, MemoryLayout<CGFloat>.size, &lineSpacing) {
            style.lineSpacing = lineSpacing
        }
        
        var paragraphSpacing: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.paragraphSpacing, MemoryLayout<CGFloat>.size, &paragraphSpacing) {
            style.paragraphSpacing = paragraphSpacing
        }
        var alignment: CTTextAlignment = .natural
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.alignment, MemoryLayout<CTTextAlignment>.size, &alignment) {
            style.alignment = NSTextAlignment(alignment)
        }
        var firstLineHeadIndent: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.firstLineHeadIndent, MemoryLayout<CGFloat>.size, &firstLineHeadIndent) {
            style.firstLineHeadIndent = firstLineHeadIndent
        }
        var headIndent: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.headIndent, MemoryLayout<CGFloat>.size, &headIndent) {
            style.headIndent = headIndent
        }
        var tailIndent: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.tailIndent, MemoryLayout<CGFloat>.size, &tailIndent) {
            style.tailIndent = tailIndent
        }
        var lineBreakMode: CTLineBreakMode = .byWordWrapping
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.lineBreakMode, MemoryLayout<CTLineBreakMode>.size, &lineBreakMode) {
            if let aMode = NSLineBreakMode(rawValue: Int(lineBreakMode.rawValue)) {
                style.lineBreakMode = aMode
            }
        }
        var minimumLineHeight: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.minimumLineHeight, MemoryLayout<CGFloat>.size, &minimumLineHeight) {
            style.minimumLineHeight = minimumLineHeight
        }
        var maximumLineHeight: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.maximumLineHeight, MemoryLayout<CGFloat>.size, &maximumLineHeight) {
            style.maximumLineHeight = maximumLineHeight
        }
        var baseWritingDirection: CTWritingDirection = .natural
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.baseWritingDirection, MemoryLayout<CTWritingDirection>.size, &baseWritingDirection) {
            if let aDirection = NSWritingDirection(rawValue: Int(baseWritingDirection.rawValue)) {
                style.baseWritingDirection = aDirection
            }
        }
        var lineHeightMultiple: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.lineHeightMultiple, MemoryLayout<CGFloat>.size, &lineHeightMultiple) {
            style.lineHeightMultiple = lineHeightMultiple
        }
        var paragraphSpacingBefore: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.paragraphSpacingBefore, MemoryLayout<CGFloat>.size, &paragraphSpacingBefore) {
            style.paragraphSpacingBefore = paragraphSpacingBefore
        }
        
        var rawTabStops: Unmanaged<CFArray>?
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.tabStops, MemoryLayout<Unmanaged<CFArray>?>.size, &rawTabStops),
           let rawTabs = rawTabStops?.takeUnretainedValue() as? [Any] {
            var tabs = [NSTextTab]()
            for obj in rawTabs {
                let cfObj = obj as CFTypeRef
                guard CFGetTypeID(cfObj) == CTTextTabGetTypeID() else { continue }
                let ctTab = cfObj as! CTTextTab
                let options = (CTTextTabGetOptions(ctTab) as? [NSTextTab.OptionKey : Any]) ?? [:]
                let tab = NSTextTab(
                    textAlignment: NSTextAlignment(CTTextTabGetAlignment(ctTab)),
                    location: CGFloat(CTTextTabGetLocation(ctTab)),
                    options: options
                )
                tabs.append(tab)
            }
            if !tabs.isEmpty {
                style.tabStops = tabs
            }
        }
        
        // Note: CoreText's CTParagraphStyleSpecifier does not natively support `hyphenationFactor`.
        var defaultTabInterval: CGFloat = 0
        if CTParagraphStyleGetValueForSpecifier(ctStyle, CTParagraphStyleSpecifier.defaultTabInterval, MemoryLayout<CGFloat>.size, &defaultTabInterval) {
            
            style.defaultTabInterval = defaultTabInterval
        }
        
        return (style.copy() as? NSParagraphStyle) ?? style
    }
    /**
     Creates and returns a CoreText Paragraph Style. (need call CFRelease() after used)
     */
    @objc func bs_CTStyle() -> CTParagraphStyle {
        var lineSpacing = self.lineSpacing
        var paragraphSpacing = self.paragraphSpacing
        var alignment = CTTextAlignment(self.alignment)
        var firstLineHeadIndent = self.firstLineHeadIndent
        var headIndent = self.headIndent
        var tailIndent = self.tailIndent
        var paraLineBreak = CTLineBreakMode(rawValue: UInt8(self.lineBreakMode.rawValue)) ?? .byWordWrapping
        var minimumLineHeight = self.minimumLineHeight
        var maximumLineHeight = self.maximumLineHeight
        var paraWritingDirection = CTWritingDirection(rawValue: Int8(self.baseWritingDirection.rawValue)) ?? .natural
        var lineHeightMultiple = self.lineHeightMultiple
        var paragraphSpacingBefore = self.paragraphSpacingBefore
        var defaultTabInterval = self.defaultTabInterval

        let hasTabStops = self.responds(to: #selector(getter: self.tabStops)) && !self.tabStops.isEmpty
        let hasDefaultTab = self.responds(to: #selector(getter: self.tabStops)) && self.responds(to: #selector(getter: self.defaultTabInterval))
        let ctTabs: [CTTextTab] = hasTabStops ? self.tabStops.map { tab_ in
            CTTextTabCreate(CTTextAlignment(tab_.alignment), Double(tab_.location), tab_.options as CFDictionary)
        } : []
        var cfTabs: CFArray = ctTabs as CFArray

        return withUnsafePointer(to: &lineSpacing) { pLineSpacing in
        withUnsafePointer(to: &paragraphSpacing) { pParagraphSpacing in
        withUnsafePointer(to: &alignment) { pAlignment in
        withUnsafePointer(to: &firstLineHeadIndent) { pFirstLineHeadIndent in
        withUnsafePointer(to: &headIndent) { pHeadIndent in
        withUnsafePointer(to: &tailIndent) { pTailIndent in
        withUnsafePointer(to: &paraLineBreak) { pLineBreak in
        withUnsafePointer(to: &minimumLineHeight) { pMinLineHeight in
        withUnsafePointer(to: &maximumLineHeight) { pMaxLineHeight in
        withUnsafePointer(to: &paraWritingDirection) { pWritingDirection in
        withUnsafePointer(to: &lineHeightMultiple) { pLineHeightMultiple in
        withUnsafePointer(to: &paragraphSpacingBefore) { pParagraphSpacingBefore in
        withUnsafePointer(to: &defaultTabInterval) { pDefaultTabInterval in
        withUnsafePointer(to: &cfTabs) { pTabStops in
            var settings: [CTParagraphStyleSetting] = [
                CTParagraphStyleSetting(spec: .lineSpacingAdjustment, valueSize: MemoryLayout<CGFloat>.size, value: pLineSpacing),
                CTParagraphStyleSetting(spec: .paragraphSpacing, valueSize: MemoryLayout<CGFloat>.size, value: pParagraphSpacing),
                CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: pAlignment),
                CTParagraphStyleSetting(spec: .firstLineHeadIndent, valueSize: MemoryLayout<CGFloat>.size, value: pFirstLineHeadIndent),
                CTParagraphStyleSetting(spec: .headIndent, valueSize: MemoryLayout<CGFloat>.size, value: pHeadIndent),
                CTParagraphStyleSetting(spec: .tailIndent, valueSize: MemoryLayout<CGFloat>.size, value: pTailIndent),
                CTParagraphStyleSetting(spec: .lineBreakMode, valueSize: MemoryLayout<CTLineBreakMode>.size, value: pLineBreak),
                CTParagraphStyleSetting(spec: .minimumLineHeight, valueSize: MemoryLayout<CGFloat>.size, value: pMinLineHeight),
                CTParagraphStyleSetting(spec: .maximumLineHeight, valueSize: MemoryLayout<CGFloat>.size, value: pMaxLineHeight),
                CTParagraphStyleSetting(spec: .baseWritingDirection, valueSize: MemoryLayout<CTWritingDirection>.size, value: pWritingDirection),
                CTParagraphStyleSetting(spec: .lineHeightMultiple, valueSize: MemoryLayout<CGFloat>.size, value: pLineHeightMultiple),
                CTParagraphStyleSetting(spec: .paragraphSpacingBefore, valueSize: MemoryLayout<CGFloat>.size, value: pParagraphSpacingBefore),
            ]
            if hasTabStops {
                settings.append(CTParagraphStyleSetting(spec: .tabStops, valueSize: MemoryLayout<CFArray>.size, value: pTabStops))
            }
            if hasDefaultTab {
                settings.append(CTParagraphStyleSetting(spec: .defaultTabInterval, valueSize: MemoryLayout<CGFloat>.size, value: pDefaultTabInterval))
            }
            return CTParagraphStyleCreate(settings, settings.count)
        }}}}}}}}}}}}}}
    }
}


extension NSParagraphStyle: BSTextCompatible {}

public extension BSTextWrapper where Base: NSParagraphStyle {
    static func from(ctStyle: CTParagraphStyle) -> NSParagraphStyle {
        return NSParagraphStyle.bs_styleWith(ctStyle: ctStyle)
    }

    func ctStyle() -> CTParagraphStyle {
        return base.bs_CTStyle()
    }
}
