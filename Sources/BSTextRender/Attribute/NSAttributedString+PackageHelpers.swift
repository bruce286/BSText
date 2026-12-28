//
//  NSAttributedStringExtension.swift
//  BSText
//
//  Created by BlueSky on 2018/11/5.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import BSTextCore
import UIKit

/**
 Get pre-defined attributes from attributed string.
 All properties defined in UIKit, CoreText and BSText are included.
 */
extension NSAttributedString {
    
    /**
     Returns the attributes at first charactor.
     */
    package var _bs_attributes: [NSAttributedString.Key : Any]? {
        get {
            return _bs_attributes(at: 0)
        }
    }
    
    /**
     The font of the text. (read-only)
     
     @discussion Default is Helvetica (Neue) 12.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:3.2  UIKit:6.0
     */
    package var _bs_font: UIFont? {
        get {
            return _bs_font(at: 0)
        }
    }
    
    /**
     A kerning adjustment. (read-only)
     
     @discussion Default is standard kerning. The kerning attribute indicate how many
     points the following character should be shifted from its default offset as
     defined by the current character's font in points; a positive kern indicates a
     shift farther along and a negative kern indicates a shift closer to the current
     character. If this attribute is not present, standard kerning will be used.
     If this attribute is set to 0, no kerning will be done at all.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:3.2  UIKit:6.0
     */
    package var _bs_kern: NSNumber? {
        get {
            return _bs_kern(at: 0)
        }
    }
    
    /**
     The foreground color. (read-only)
     
     @discussion Default is Black.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:3.2  UIKit:6.0
     */
    package var _bs_color: UIColor? {
        get {
            return _bs_color(at: 0)
        }
    }
    
    /**
     The background color. (read-only)
     
     @discussion Default is nil (or no background).
     @discussion Get this property returns the first character's attribute.
     @since UIKit:6.0
     */
    package var _bs_backgroundColor: UIColor? {
        get {
            return _bs_backgroundColor(at: 0)
        }
    }
    
    /**
     The stroke width. (read-only)
     
     @discussion Default value is 0 (no stroke). This attribute, interpreted as
     a percentage of font point size, controls the text drawing mode: positive
     values effect drawing with stroke only; negative values are for stroke and fill.
     A typical value for outlined text is 3.0.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:3.2  UIKit:6.0
     */
    package var _bs_strokeWidth: NSNumber? {
        get {
            return _bs_strokeWidth(at: 0)
        }
    }
    
    /**
     The stroke color. (read-only)
     
     @discussion Default value is nil (same as foreground color).
     @discussion Get this property returns the first character's attribute.
     @since CoreText:3.2  UIKit:6.0
     */
    package var _bs_strokeColor: UIColor? {
        get {
            return _bs_strokeColor(at: 0)
        }
    }
    
    /**
     The text shadow. (read-only)
     
     @discussion Default value is nil (no shadow).
     @discussion Get this property returns the first character's attribute.
     @since UIKit:6.0
     */
    package var _bs_shadow: NSShadow? {
        get {
            return _bs_shadow(at: 0)
        }
    }
    
    /**
     The strikethrough style. (read-only)
     
     @discussion Default value is NSUnderlineStyleNone (no strikethrough).
     @discussion Get this property returns the first character's attribute.
     @since UIKit:6.0
     */
    package var _bs_strikethroughStyle: NSUnderlineStyle {
        get {
            return _bs_strikethroughStyle(at: 0)
        }
    }
    
    /**
     The strikethrough color. (read-only)
     
     @discussion Default value is nil (same as foreground color).
     @discussion Get this property returns the first character's attribute.
     @since UIKit:7.0
     */
    package var _bs_strikethroughColor: UIColor? {
        get {
            return _bs_strikethroughColor(at: 0)
        }
    }
    
    /**
     The underline style. (read-only)
     
     @discussion Default value is NSUnderlineStyleNone (no underline).
     @discussion Get this property returns the first character's attribute.
     @since CoreText:3.2  UIKit:6.0
     */
    package var _bs_underlineStyle: NSUnderlineStyle {
        get {
            return _bs_underlineStyle(at: 0)
        }
    }
    
    /**
     The underline color. (read-only)
     
     @discussion Default value is nil (same as foreground color).
     @discussion Get this property returns the first character's attribute.
     @since CoreText:3.2  UIKit:7.0
     */
    package var _bs_underlineColor: UIColor? {
        get {
            return _bs_underlineColor(at: 0)
        }
    }
    
    /**
     Ligature formation control. (read-only)
     
     @discussion Default is int value 1. The ligature attribute determines what kinds
     of ligatures should be used when displaying the string. A value of 0 indicates
     that only ligatures essential for proper rendering of text should be used,
     1 indicates that standard ligatures should be used, and 2 indicates that all
     available ligatures should be used. Which ligatures are standard depends on the
     script and possibly the font.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:3.2  UIKit:6.0
     */
    package var _bs_ligature: NSNumber? {
        get {
            return _bs_ligature(at: 0)
        }
    }
    
    /**
     The text effect. (read-only)
     
     @discussion Default is nil (no effect). The only currently supported value
     is NSTextEffectLetterpressStyle.
     @discussion Get this property returns the first character's attribute.
     @since UIKit:7.0
     */
    package var _bs_textEffect: String? {
        get {
            return _bs_textEffect(at: 0)
        }
    }
    
    /**
     The skew to be applied to glyphs. (read-only)
     
     @discussion Default is 0 (no skew).
     @discussion Get this property returns the first character's attribute.
     @since UIKit:7.0
     */
    package var _bs_obliqueness: NSNumber? {
        get {
            return _bs_obliqueness(at: 0)
        }
    }
    
    /**
     The log of the expansion factor to be applied to glyphs. (read-only)
     
     @discussion Default is 0 (no expansion).
     @discussion Get this property returns the first character's attribute.
     @since UIKit:7.0
     */
    package var _bs_expansion: NSNumber? {
        get {
            return _bs_expansion(at: 0)
        }
    }
    
    /**
     The character's offset from the baseline, in points. (read-only)
     
     @discussion Default is 0.
     @discussion Get this property returns the first character's attribute.
     @since UIKit:7.0
     */
    package var _bs_baselineOffset: NSNumber? {
        get {
            return _bs_baselineOffset(at: 0)
        }
    }
    
    /**
     Glyph orientation control. (read-only)
     
     @discussion Default is NO. A value of NO indicates that horizontal glyph forms
     are to be used, YES indicates that vertical glyph forms are to be used.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:4.3
     */
    package var _bs_verticalGlyphForm: Bool {
        get {
            return _bs_verticalGlyphForm(at: 0)
        }
    }
    
    /**
     Specifies text language. (read-only)
     
     @discussion Value must be a NSString containing a locale identifier. Default is
     unset. When this attribute is set to a valid identifier, it will be used to select
     localized glyphs (if supported by the font) and locale-specific line breaking rules.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:7.0
     */
    package var _bs_language: String? {
        get {
            return _bs_language(at: 0)
        }
    }
    
    /**
     Specifies a bidirectional override or embedding. (read-only)
     
     @discussion See alse NSWritingDirection and NSWritingDirectionAttributeName.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:7.0
     */
    package var _bs_writingDirection: [Any]? {
        get {
            return _bs_writingDirection(at: 0)
        }
    }
    
    /**
     An NSParagraphStyle object which is used to specify things like
     line alignment, tab rulers, writing direction, etc. (read-only)
     
     @discussion Default is nil ([NSParagraphStyle defaultParagraphStyle]).
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:6.0
     */
    package var _bs_paragraphStyle: NSParagraphStyle? {
        get {
            return _bs_paragraphStyle(at: 0)
        }
    }
    
    // MARK: - Get paragraph attribute as property
    
    /**
     The text alignment (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion Natural text alignment is realized as left or right alignment
     depending on the line sweep direction of the first script contained in the paragraph.
     @discussion Default is NSTextAlignmentNatural.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:6.0
     */
    package var _bs_alignment: NSTextAlignment {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.alignment
        }
    }
    
    /**
     The mode that should be used to break lines (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion This property contains the line break mode to be used laying out the paragraph's text.
     @discussion Default is NSLineBreakByWordWrapping.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:6.0
     */
    package var _bs_lineBreakMode: NSLineBreakMode {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.lineBreakMode
        }
    }
    
    /**
     The distance in points between the bottom of one line fragment and the top of the next.
     (A wrapper for NSParagraphStyle) (read-only)
     
     @discussion This value is always nonnegative. This value is included in the line
     fragment heights in the layout manager.
     @discussion Default is 0.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:6.0
     */
    package var _bs_lineSpacing: CGFloat {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.lineSpacing
        }
    }
    
    /**
     The space after the end of the paragraph (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion This property contains the space (measured in points) added at the
     end of the paragraph to separate it from the following paragraph. This value must
     be nonnegative. The space between paragraphs is determined by adding the previous
     paragraph's paragraphSpacing and the current paragraph's paragraphSpacingBefore.
     @discussion Default is 0.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:6.0
     */
    package var _bs_paragraphSpacing: CGFloat {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.paragraphSpacing
        }
    }
    
    /**
     The distance between the paragraph's top and the beginning of its text content.
     (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion This property contains the space (measured in points) between the
     paragraph's top and the beginning of its text content.
     @discussion Default is 0.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:6.0
     */
    package var _bs_paragraphSpacingBefore: CGFloat {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.paragraphSpacingBefore
        }
    }
    
    /**
     The indentation of the first line (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion This property contains the distance (in points) from the leading margin
     of a text container to the beginning of the paragraph's first line. This value
     is always nonnegative.
     @discussion Default is 0.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:6.0
     */
    package var _bs_firstLineHeadIndent: CGFloat {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.firstLineHeadIndent
        }
    }
    
    /**
     The indentation of the receiver's lines other than the first. (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion This property contains the distance (in points) from the leading margin
     of a text container to the beginning of lines other than the first. This value is
     always nonnegative.
     @discussion Default is 0.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:6.0
     */
    package var _bs_headIndent: CGFloat {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.headIndent
        }
    }
    
    /**
     The trailing indentation (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion If positive, this value is the distance from the leading margin
     (for example, the left margin in left-to-right text). If 0 or negative, it's the
     distance from the trailing margin.
     @discussion Default is 0.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:6.0
     */
    package var _bs_tailIndent: CGFloat {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.tailIndent
        }
    }
    
    /**
     The receiver's minimum height (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion This property contains the minimum height in points that any line in
     the receiver will occupy, regardless of the font size or size of any attached graphic.
     This value must be nonnegative.
     @discussion Default is 0.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:6.0
     */
    package var _bs_minimumLineHeight: CGFloat {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.minimumLineHeight
        }
    }
    
    /**
     The receiver's maximum line height (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion This property contains the maximum height in points that any line in
     the receiver will occupy, regardless of the font size or size of any attached graphic.
     This value is always nonnegative. Glyphs and graphics exceeding this height will
     overlap neighboring lines; however, a maximum height of 0 implies no line height limit.
     Although this limit applies to the line itself, line spacing adds extra space between adjacent lines.
     @discussion Default is 0 (no limit).
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:6.0
     */
    package var _bs_maximumLineHeight: CGFloat {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.maximumLineHeight
        }
    }
    
    /**
     The line height multiple (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion This property contains the line break mode to be used laying out the paragraph's text.
     @discussion Default is 0 (no multiple).
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:6.0
     */
    package var _bs_lineHeightMultiple: CGFloat {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.lineHeightMultiple
        }
    }
    
    /**
     The base writing direction (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion If you specify NSWritingDirectionNaturalDirection, the receiver resolves
     the writing direction to either NSWritingDirectionLeftToRight or NSWritingDirectionRightToLeft,
     depending on the direction for the user's `language` preference setting.
     @discussion Default is NSWritingDirectionNatural.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:6.0  UIKit:6.0
     */
    package var _bs_baseWritingDirection: NSWritingDirection {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.baseWritingDirection
        }
    }
    
    /**
     The paragraph's threshold for hyphenation. (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion Valid values lie between 0 and 1.0 inclusive. Hyphenation is attempted
     when the ratio of the text width (as broken without hyphenation) to the width of the
     line fragment is less than the hyphenation factor. When the paragraph's hyphenation
     factor is 0, the layout manager's hyphenation factor is used instead. When both
     are 0, hyphenation is disabled.
     @discussion Default is 0.
     @discussion Get this property returns the first character's attribute.
     @since UIKit:6.0
     */
    package var _bs_hyphenationFactor: Float {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.hyphenationFactor
        }
    }
    
    /**
     The document-wide default tab interval (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion This property represents the default tab interval in points. Tabs after the
     last specified in tabStops are placed at integer multiples of this distance (if positive).
     @discussion Default is 0.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:7.0  UIKit:7.0
     */
    package var _bs_defaultTabInterval: CGFloat {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.defaultTabInterval
        }
    }
    
    /**
     An array of NSTextTab objects representing the receiver's tab stops.
     (A wrapper for NSParagraphStyle). (read-only)
     
     @discussion The NSTextTab objects, sorted by location, define the tab stops for
     the paragraph style.
     @discussion Default is 12 TabStops with 28.0 tab interval.
     @discussion Get this property returns the first character's attribute.
     @since CoreText:7.0  UIKit:7.0
     */
    package var _bs_tabStops: [NSTextTab]? {
        get {
            let style = _bs_paragraphStyle ?? NSParagraphStyle.default
            return style.tabStops
        }
    }
    
    // MARK: - Get BSText attribute as property
    
    /**
     Unarchive string from data.
     @param data  The archived attributed string data.
     @return Returns nil if an error occurs.
     */
    package class func _bs_unarchive(from data: Data?) -> NSAttributedString? {
        
        guard let aData = data else {
            return nil
        }
        
        return TextUnarchiver.unarchiveObject(with: aData) as? NSAttributedString
    }
    
    /**
     Archive the string to data.
     @return Returns nil if an error occurs.
     */
    package func _bs_archiveToData() -> Data? {
        
        return TextArchiver.archivedData(withRootObject: self)
    }
    
    // MARK: - Retrieving character attribute information
    
    ///=============================================================================
    /// @name Retrieving character attribute information
    ///=============================================================================

    /**
     Returns the attributes for the character at a given index.
     
     @discussion Raises an `NSRangeException` if index lies beyond the end of the
     receiver's characters.
     
     @param index  The index for which to return attributes.
     This value must lie within the bounds of the receiver.
     
     @return The attributes for the character at index.
     */
    package func _bs_attributes(at index: Int) -> [NSAttributedString.Key : Any]? {
        
        if index < 0 || index > self.length || self.length == 0 {
            return nil
        }
        var idx = index
        if self.length > 0 && index == self.length {
            idx -= 1
        }
        return self.attributes(at: idx, effectiveRange: nil)
    }
    
    /**
     Returns the value for an attribute with a given name of the character at a given index.
     
     @discussion Raises an `NSRangeException` if index lies beyond the end of the
     receiver's characters.
     
     @param attributeName  The name of an attribute.
     @param index          The index for which to return attributes.
     This value must not exceed the bounds of the receiver.
     
     @return The value for the attribute named `attributeName` of the character at
     index `index`, or nil if there is no such attribute.
     */
    package func _bs_attribute(_ attributeName: NSAttributedString.Key?, at index: Int) -> Any? {
        if attributeName == nil {
            return nil
        }
        if index < 0 || index > length || length == 0 {
            return nil
        }
        var idx = index
        if self.length > 0 && index == self.length {
            idx -= 1
        }
        return self.attribute(attributeName!, at: idx, effectiveRange: nil)
    }
    package func _bs_font(at index: Int) -> UIFont? {
        /*
         In iOS7 and later, UIFont is toll-free bridged to CTFontRef,
         although Apple does not mention it in documentation.
         
         In iOS6, UIFont is a wrapper for CTFontRef, so CoreText can alse use UIfont,
         but UILabel/UITextView cannot use CTFontRef.
         
         We use UIFont for both CoreText and UIKit.
         */
        let font: UIFont? = _bs_attribute(NSAttributedString.Key.font, at: index) as? UIFont
        return font
    }
    package func _bs_kern(at index: Int) -> NSNumber? {
        return _bs_attribute(NSAttributedString.Key.kern, at: index) as? NSNumber
    }
    package func _bs_color(at index: Int) -> UIColor? {
        var color = _bs_attribute(NSAttributedString.Key.foregroundColor, at: index) as? UIColor
        if color == nil {
            if let aRef = _bs_attribute(NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String), at: index),
               CFGetTypeID(aRef as CFTypeRef) == CGColor.typeID {
                color = UIColor(cgColor: aRef as! CGColor)
            }
        }
//        if let aColor = color, !(aColor is UIColor) {
//            if CFGetTypeID(color as CFTypeRef) == CGColor.typeID {
//                color = UIColor(cgColor: aColor as! CGColor)
//            } else {
//                color = nil
//            }
//        }
        return color
    }
    package func _bs_backgroundColor(at index: Int) -> UIColor? {
        return _bs_attribute(NSAttributedString.Key.backgroundColor, at: index) as? UIColor
    }
    package func _bs_strokeWidth(at index: Int) -> NSNumber? {
        return _bs_attribute(NSAttributedString.Key.strokeWidth, at: index) as? NSNumber
    }
    package func _bs_strokeColor(at index: Int) -> UIColor? {
        var color = _bs_attribute(NSAttributedString.Key.strokeColor, at: index)
        if color == nil {
            if let aRef = _bs_attribute(NSAttributedString.Key(rawValue: kCTStrokeColorAttributeName as String), at: index),
               CFGetTypeID(aRef as CFTypeRef) == CGColor.typeID {
                color = UIColor(cgColor: aRef as! CGColor)
            }
        }
        return color as? UIColor
    }
    package func _bs_shadow(at index: Int) -> NSShadow? {
        return _bs_attribute(NSAttributedString.Key.shadow, at: index) as? NSShadow
    }
    package func _bs_strikethroughStyle(at index: Int) -> NSUnderlineStyle {
        guard let raw = _bs_attribute(NSAttributedString.Key.strikethroughStyle, at: index) as? Int else {
            return []
        }
        return NSUnderlineStyle(rawValue: raw)
    }
    package func _bs_strikethroughColor(at index: Int) -> UIColor? {
        return _bs_attribute(NSAttributedString.Key.strikethroughColor, at: index) as? UIColor
    }
    package func _bs_underlineStyle(at index: Int) -> NSUnderlineStyle {
        guard let raw = _bs_attribute(NSAttributedString.Key.underlineStyle, at: index) as? Int else {
            return []
        }
        return NSUnderlineStyle(rawValue: raw)
    }
    package func _bs_underlineColor(at index: Int) -> UIColor? {
        var color: UIColor? = nil
        color = _bs_attribute(NSAttributedString.Key.underlineColor, at: index) as? UIColor
        if color == nil {
            if let aRef = _bs_attribute(NSAttributedString.Key(rawValue: kCTUnderlineColorAttributeName as String), at: index),
               CFGetTypeID(aRef as CFTypeRef) == CGColor.typeID {
                color = UIColor(cgColor: aRef as! CGColor)
            }
        }
        return color
    }
    package func _bs_ligature(at index: Int) -> NSNumber? {
        return _bs_attribute(NSAttributedString.Key.ligature, at: index) as? NSNumber
    }
    package func _bs_textEffect(at index: Int) -> String? {
        return _bs_attribute(NSAttributedString.Key.textEffect, at: index) as? String
    }
    package func _bs_obliqueness(at index: Int) -> NSNumber? {
        return _bs_attribute(NSAttributedString.Key.obliqueness, at: index) as? NSNumber
    }
    package func _bs_expansion(at index: Int) -> NSNumber? {
        return _bs_attribute(NSAttributedString.Key.expansion, at: index) as? NSNumber
    }
    package func _bs_baselineOffset(at index: Int) -> NSNumber? {
        return _bs_attribute(NSAttributedString.Key.baselineOffset, at: index) as? NSNumber
    }
    package func _bs_verticalGlyphForm(at index: Int) -> Bool {
        let num = _bs_attribute(NSAttributedString.Key.verticalGlyphForm, at: index) as? NSNumber
        return (num?.intValue ?? 0) != 0
    }
    package func _bs_language(at index: Int) -> String? {
        return _bs_attribute(NSAttributedString.Key(rawValue: kCTLanguageAttributeName as String), at: index) as? String
    }
    package func _bs_writingDirection(at index: Int) -> [Any]? {
        return _bs_attribute(NSAttributedString.Key(rawValue: kCTWritingDirectionAttributeName as String), at: index) as? [Any]
    }
    package func _bs_paragraphStyle(at index: Int) -> NSParagraphStyle? {
        /*
         NSParagraphStyle is NOT toll-free bridged to CTParagraphStyleRef.
         
         CoreText can use both NSParagraphStyle and CTParagraphStyleRef,
         but UILabel/UITextView can only use NSParagraphStyle.
         
         We use NSParagraphStyle in both CoreText and UIKit.
         */
        var style = _bs_attribute(NSAttributedString.Key.paragraphStyle, at: index) as? NSParagraphStyle
        if let s = style {
            if CFGetTypeID(s) == CTParagraphStyleGetTypeID() {
                style = NSParagraphStyle.bs_styleWith(ctStyle: style as! CTParagraphStyle)
            }
        }
        return style
    }
    package func _bs_alignment(at index: Int) -> NSTextAlignment {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.alignment
    }
    package func _bs_lineBreakMode(at index: Int) -> NSLineBreakMode {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.lineBreakMode
    }
    package func _bs_lineSpacing(at index: Int) -> CGFloat {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.lineSpacing
    }
    package func _bs_paragraphSpacing(at index: Int) -> CGFloat {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.paragraphSpacing
    }
    package func _bs_paragraphSpacingBefore(at index: Int) -> CGFloat {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.paragraphSpacingBefore
    }
    package func _bs_firstLineHeadIndent(at index: Int) -> CGFloat {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.firstLineHeadIndent
    }
    package func _bs_headIndent(at index: Int) -> CGFloat {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.headIndent
    }
    package func _bs_tailIndent(at index: Int) -> CGFloat {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.tailIndent
    }
    package func _bs_minimumLineHeight(at index: Int) -> CGFloat {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.minimumLineHeight
    }
    package func _bs_maximumLineHeight(at index: Int) -> CGFloat {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.maximumLineHeight
    }
    package func _bs_lineHeightMultiple(at index: Int) -> CGFloat {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.lineHeightMultiple
    }
    package func _bs_baseWritingDirection(at index: Int) -> NSWritingDirection {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.baseWritingDirection
    }
    package func _bs_hyphenationFactor(at index: Int) -> Float {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.hyphenationFactor
    }
    package func _bs_defaultTabInterval(at index: Int) -> CGFloat {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.defaultTabInterval
    }
    package func _bs_tabStops(at index: Int) -> [NSTextTab]? {
        
        let style = _bs_paragraphStyle(at: index) ?? NSParagraphStyle.default
        return style.tabStops
    }
    
    /**
     The text shadow. (read-only)
     
     @discussion Default value is nil (no shadow).
     @discussion Get this property returns the first character's attribute.
     */
    package var _bs_textShadow: TextShadow? {
        get {
            return _bs_textShadow(at: 0)
        }
    }
    package func _bs_textShadow(at index: Int) -> TextShadow? {
        return _bs_attribute(NSAttributedString.Key(rawValue: TextAttribute.textShadowAttributeName), at: index) as? TextShadow
    }
    
    /**
     The text inner shadow. (read-only)
     
     @discussion Default value is nil (no shadow).
     @discussion Get this property returns the first character's attribute.
     */
    package var _bs_textInnerShadow: TextShadow? {
        get {
            return _bs_textInnerShadow(at: 0)
        }
    }
    package func _bs_textInnerShadow(at index: Int) -> TextShadow? {
        return _bs_attribute(NSAttributedString.Key(rawValue: TextAttribute.textInnerShadowAttributeName), at: index) as? TextShadow
    }
    
    /**
     The text underline. (read-only)
     
     @discussion Default value is nil (no underline).
     @discussion Get this property returns the first character's attribute.
     */
    package var _bs_textUnderline: TextDecoration? {
        get {
            return _bs_textUnderline(at: 0)
        }
    }
    package func _bs_textUnderline(at index: Int) -> TextDecoration? {
        return _bs_attribute(NSAttributedString.Key(rawValue: TextAttribute.textUnderlineAttributeName), at: index) as? TextDecoration
    }
    
    /**
     The text strikethrough. (read-only)
     
     @discussion Default value is nil (no strikethrough).
     @discussion Get this property returns the first character's attribute.
     */
    package var _bs_textStrikethrough: TextDecoration? {
        get {
            return _bs_textStrikethrough(at: 0)
        }
    }
    package func _bs_textStrikethrough(at index: Int) -> TextDecoration? {
        return _bs_attribute(NSAttributedString.Key(rawValue: TextAttribute.textStrikethroughAttributeName), at: index) as? TextDecoration
    }
    
    /**
     The text border. (read-only)
     
     @discussion Default value is nil (no border).
     @discussion Get this property returns the first character's attribute.
     */
    package var _bs_textBorder: TextBorder? {
        get {
            return _bs_textBorder(at: 0)
        }
    }
    package func _bs_textBorder(at index: Int) -> TextBorder? {
        return _bs_attribute(NSAttributedString.Key(rawValue: TextAttribute.textBorderAttributeName), at: index) as? TextBorder
    }
    
    /**
     The text background border. (read-only)
     
     @discussion Default value is nil (no background border).
     @discussion Get this property returns the first character's attribute.
     */
    package var _bs_textBackgroundBorder: TextBorder? {
        get {
            return _bs_textBackgroundBorder(at: 0)
        }
    }
    package func _bs_textBackgroundBorder(at index: Int) -> TextBorder? {
        return _bs_attribute(NSAttributedString.Key(rawValue: TextAttribute.textBackgroundBorderAttributeName), at: index) as? TextBorder
    }
    
    /**
     The glyph transform. (read-only)
     
     @discussion Default value is CGAffineTransformIdentity (no transform).
     @discussion Get this property returns the first character's attribute.
     */
    package var _bs_textGlyphTransform: CGAffineTransform {
        get {
            return _bs_textGlyphTransform(at: 0)
        }
    }
    package func _bs_textGlyphTransform(at index: Int) -> CGAffineTransform {
        guard let value = _bs_attribute(NSAttributedString.Key(rawValue: TextAttribute.textGlyphTransformAttributeName), at: index) as? NSValue else {
            return .identity
        }
        return value.cgAffineTransformValue
    }
    
    
    // MARK: - Query for BSText
    
    /**
     Returns the plain text from a range.
     If there's `TextBackedStringAttributeName` attribute, the backed string will
     replace the attributed string range.
     
     @param range A range in receiver.
     @return The plain text.
     */
    package func _bs_plainText(for range: NSRange) -> String? {
        guard range.location != NSNotFound,
              range.length != NSNotFound,
              range.location >= 0,
              range.length >= 0,
              range.location <= self.length,
              range.length <= self.length - range.location else {
            return nil
        }
        var result = ""
        if range.length == 0 {
            return result
        }
        let string = self.string
        enumerateAttribute(NSAttributedString.Key(rawValue: TextAttribute.textBackedStringAttributeName), in: range, options: [], using: { value, range, stop in
            let backed = value as? TextBackedString
            if backed != nil && backed?.string != nil {
                result += backed?.string ?? ""
            } else {
                result += (string as NSString).substring(with: range)
            }
        })
        return result
    }
    
    /**
     Creates and returns an attachment.
     
     @param content      The attachment (UIImage/UIView/CALayer).
     @param contentMode  The attachment's content mode.
     @param width        The attachment's container width in layout.
     @param ascent       The attachment's container ascent in layout.
     @param descent      The attachment's container descent in layout.
     
     @return An attributed string, or nil if an error occurs.
     */
    package class func _bs_attachmentString(with content: Any?, contentMode: UIView.ContentMode, width: CGFloat, ascent: CGFloat, descent: CGFloat) -> NSMutableAttributedString {
        
        let atr = NSMutableAttributedString(string: TextAttribute.textAttachmentToken)
        let attach = TextAttachment()
        attach.content = content
        attach.contentMode = contentMode
        atr._bs_set(textAttachment: attach, range: NSRange(location: 0, length: atr.length))
        let delegate = TextRunDelegate()
        delegate.width = width
        delegate.ascent = ascent
        delegate.descent = descent
        let delegateRef = delegate.ctRunDelegate
        atr._bs_set(runDelegate: delegateRef, range: NSRange(location: 0, length: atr.length))
        return atr
    }
    
    /**
     Creates and returns an attachment.
     
     
     Example: ContentMode:bottom Alignment:Top.
     
     The text      The attachment holder
     ↓                ↓
     ─────────┌──────────────────────┐───────
     / \   │                      │ / ___|
     / _ \  │                      │| |
     / ___ \ │                      │| |___     ←── The text line
     /_/   \_\│    ██████████████    │ \____|
     ─────────│    ██████████████    │───────
     │    ██████████████    │
     │    ██████████████ ←───────────────── The attachment content
     │    ██████████████    │
     └──────────────────────┘
     
     @param content        The attachment (UIImage/UIView/CALayer).
     @param contentMode    The attachment's content mode in attachment holder
     @param attachmentSize The attachment holder's size in text layout.
     @param font           The attachment will align to this font.
     @param alignment      The attachment holder's alignment to text line.
     
     @return An attributed string, or nil if an error occurs.
     */
    package class func _bs_attachmentString(with content: Any?, contentMode: UIView.ContentMode, attachmentSize: CGSize, alignTo font: UIFont?, alignment: TextVerticalAlignment) -> NSMutableAttributedString? {
        
        let atr = NSMutableAttributedString(string: TextAttribute.textAttachmentToken)
        let attach = TextAttachment()
        attach.content = content
        attach.contentMode = contentMode
        atr._bs_set(textAttachment: attach, range: NSRange(location: 0, length: atr.length))
        let delegate = TextRunDelegate()
        delegate.width = attachmentSize.width
        switch alignment {
        case .top:
            delegate.ascent = font?.ascender ?? 0
            delegate.descent = attachmentSize.height - (font?.ascender ?? 0)
            if delegate.descent < 0 {
                delegate.descent = 0
                delegate.ascent = attachmentSize.height
            }
        case .center:
            let fontHeight: CGFloat = (font?.ascender ?? 0) - (font?.descender ?? 0)
            let yOffset: CGFloat = (font?.ascender ?? 0) - fontHeight * 0.5
            delegate.ascent = attachmentSize.height * 0.5 + yOffset
            delegate.descent = attachmentSize.height - delegate.ascent
            if delegate.descent < 0 {
                delegate.descent = 0
                delegate.ascent = attachmentSize.height
            }
        case .bottom:
            delegate.ascent = attachmentSize.height + (font?.descender ?? 0)
            delegate.descent = -(font?.descender ?? 0)
            if delegate.ascent < 0 {
                delegate.ascent = 0
                delegate.descent = attachmentSize.height
            }
        default:
            delegate.ascent = attachmentSize.height
            delegate.descent = 0
        }
        // Swift 中 CoreFoundation 对象 进行了自动内存管理，不需要手动释放
        let delegateRef = delegate.ctRunDelegate
        atr._bs_set(runDelegate: delegateRef, range: NSRange(location: 0, length: atr.length))
        
        return atr
    }
    
    /**
     Creates and returns an attahment from a fourquare image as if it was an emoji.
     
     @param emojiImage  A fourquare image.
     @param fontSize    The font size.
     
     @return An attributed string, or nil if an error occurs.
     */
    @MainActor
    package class func _bs_attachmentString(with emojiImage: UIImage?, fontSize: CGFloat) -> NSMutableAttributedString? {
        guard let image = emojiImage, fontSize > 0 else {
            return nil
        }
        let hasAnim = BSTextImagePipeline.shared.loader.isAnimatedImage(image)
        let ascent = TextUtilities.textEmojiGetAscent(with: fontSize)
        let descent = TextUtilities.textEmojiGetDescent(with: fontSize)
        let bounding: CGRect = TextUtilities.textEmojiGetGlyphBoundingRect(with: fontSize)
        let delegate = TextRunDelegate()
        delegate.ascent = ascent
        delegate.descent = descent
        delegate.width = bounding.size.width + 2 * bounding.origin.x
        let attachment = TextAttachment()
        attachment.contentMode = UIView.ContentMode.scaleAspectFit
        attachment.contentInsets = UIEdgeInsets(top: ascent - (bounding.size.height + bounding.origin.y), left: bounding.origin.x, bottom: descent + bounding.origin.y, right: bounding.origin.x)

        if hasAnim {
            let view = BSTextImagePipeline.shared.loader.makeImageView(for: image)
            view.frame = bounding
            view.contentMode = .scaleAspectFit
            attachment.content = view
        } else {
            attachment.content = image
        }
        let atr = NSMutableAttributedString(string: TextAttribute.textAttachmentToken)
        atr._bs_set(textAttachment: attachment, range: NSRange(location: 0, length: atr.length))
        let ctDelegate = delegate.ctRunDelegate
        atr._bs_set(runDelegate: ctDelegate, range: NSRange(location: 0, length: atr.length))
        
        return atr
    }
    
    // MARK: - Utility
    
    /**
     Returns NSMakeRange(0, self.length).
     */
    package var _bs_rangeOfAll: NSRange {
        get {
            return NSRange(location: 0, length: length)
        }
    }
    
    /**
     If YES, it share the same attribute in entire text range.
     */
    package func _bs_isSharedAttributesInAllRange() -> Bool {
        
        var shared = true
        var firstAttrs: [NSAttributedString.Key : Any]? = nil
        enumerateAttributes(in: _bs_rangeOfAll, options: .longestEffectiveRangeNotRequired, using: { attrs, range, stop in
            if range.location == 0 {
                firstAttrs = attrs
            } else {
                if firstAttrs?.count != attrs.count {
                    shared = false
                    stop.pointee = true
                } else if let tmp = firstAttrs {
                    if !(tmp as NSDictionary).isEqual(to: attrs) {
                        shared = false
                        stop.pointee = true
                    }
                }
            }
        })
        return shared
    }
    
    private static let uiKitUnsupportedAttributeKeys: Set<String> = [
        kCTGlyphInfoAttributeName as String,
        "CTCharacterShape",
        kCTLanguageAttributeName as String,
        kCTRunDelegateAttributeName as String,
        kCTBaselineClassAttributeName as String,
        kCTBaselineInfoAttributeName as String,
        kCTBaselineReferenceInfoAttributeName as String,
        kCTRubyAnnotationAttributeName as String,
        TextAttribute.textShadowAttributeName,
        TextAttribute.textInnerShadowAttributeName,
        TextAttribute.textUnderlineAttributeName,
        TextAttribute.textStrikethroughAttributeName,
        TextAttribute.textBorderAttributeName,
        TextAttribute.textBackgroundBorderAttributeName,
        TextAttribute.textBlockBorderAttributeName,
        TextAttribute.textAttachmentAttributeName,
        TextAttribute.textHighlightAttributeName,
        TextAttribute.textGlyphTransformAttributeName
    ]
    
    /**
     If YES, it can be drawn with the [drawWithRect:options:context:] method or displayed with UIKit.
     If NO, it should be drawn with CoreText or BSText.
     
     @discussion If the method returns NO, it means that there's at least one attribute
     which is not supported by UIKit (such as CTParagraphStyleRef). If display this string
     in UIKit, it may lose some attribute, or even crash the app.
     */
    package func _bs_canDrawWithUIKit() -> Bool {
        let failSet = NSAttributedString.uiKitUnsupportedAttributeKeys
        var result = true
        enumerateAttributes(in: _bs_rangeOfAll, options: .longestEffectiveRangeNotRequired, using: { (attrs, range, stop) in
            if attrs.count == 0 {
                return
            }
            for str: NSAttributedString.Key in attrs.keys {
                if failSet.contains(str.rawValue) {
                    result = false
                    stop.pointee = true
                    return
                }
            }

            if attrs[NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String)] != nil && attrs[NSAttributedString.Key.foregroundColor] == nil {
                result = false
                stop.pointee = true
                return
            }

            if attrs[NSAttributedString.Key(rawValue: kCTStrokeColorAttributeName as String)] != nil && attrs[NSAttributedString.Key.strokeColor] == nil {
                result = false
                stop.pointee = true
                return
            }

            if attrs[NSAttributedString.Key(rawValue: kCTUnderlineColorAttributeName as String)] != nil && attrs[NSAttributedString.Key.underlineColor] == nil {
                result = false
                stop.pointee = true
                return
            }

            let style = attrs[NSAttributedString.Key.paragraphStyle] as? NSParagraphStyle
            if style != nil && CFGetTypeID(style!) == CTParagraphStyleGetTypeID() {
                result = false
                stop.pointee = true
                return
            }
        })
        return result
    }
    
}

/**
 Set pre-defined attributes to attributed string.
 All properties defined in UIKit, CoreText and BSText are included.
 */
extension NSMutableAttributedString {
    
    // MARK: - Set character attribute
    
    /**
     Sets the attributes to the entire text string.
     
     @discussion The old attributes will be removed.
     
     @param attributes  A dictionary containing the attributes to set, or nil to remove all attributes.
     */
    package func _bs_setAttributes(_ attributes: [NSAttributedString.Key : Any]?) {
        self._bs_setAllAttributes(attributes)     // setter
    }
    
    /**
     Returns the attributes at first charactor.
     */
    package func _bs_setAllAttributes(_ newValue: [NSAttributedString.Key : Any]?) {
        setAttributes([:], range: NSRange(location: 0, length: length))
        
        guard let attr = newValue else {
        return
        }
        
        for (_, ele) in attr.enumerated() {
        self._bs_set(attribute: ele.key, value: ele.value)
        }
    }
    
    
    /**
     Sets an attribute with the given name and value to the entire text string.
     
     @param name   A string specifying the attribute name.
     @param value  The attribute value associated with name. Pass `nil` or `NSNull` to
     remove the attribute.
     */
    package func _bs_set(attribute name: NSAttributedString.Key?, value: Any?) {
        _bs_set(attribute: name, value: value, range: NSRange(location: 0, length: length))
    }
    
    /**
     Sets an attribute with the given name and value to the characters in the specified range.
     
     @param name   A string specifying the attribute name.
     @param value  The attribute value associated with name. Pass `nil` or `NSNull` to
     remove the attribute.
     @param range  The range of characters to which the specified attribute/value pair applies.
     */
    package func _bs_set(attribute name: NSAttributedString.Key?, value: Any?, range: NSRange) {
        guard let n = name else {
            return
        }
        if let aValue = value, !(aValue is NSNull) {
            addAttribute(n, value: aValue, range: range)
        } else {
            removeAttribute(n, range: range)
        }
    }
    
    /**
     Removes all attributes in the specified range.
     
     @param range  The range of characters.
     */
    package func _bs_removeAttributes(in range: NSRange) {
        setAttributes(nil, range: range)
    }
    
    // MARK: - Set character attribute as property
    
    package func _bs_setAllFont(_ newValue: UIFont?) {
        /*
        In iOS7 and later, UIFont is toll-free bridged to CTFontRef,
        although Apple does not mention it in documentation.
        
        In iOS6, UIFont is a wrapper for CTFontRef, so CoreText can alse use UIfont,
        but UILabel/UITextView cannot use CTFontRef.
        
        We use UIFont for both CoreText and UIKit.
        */
        _bs_set(font: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllKern(_ newValue: NSNumber?) {
        _bs_set(kern: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllColor(_ newValue: UIColor?) {
        _bs_set(color: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllBackgroundColor(_ newValue: UIColor?) {
        _bs_set(backgroundColor: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllStrokeWidth(_ newValue: NSNumber?) {
        _bs_set(strokeWidth: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllStrokeColor(_ newValue: UIColor?) {
        _bs_set(strokeColor: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllShadow(_ newValue: NSShadow?) {
        _bs_set(shadow: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllStrikethroughStyle(_ newValue: NSUnderlineStyle) {
        _bs_set(strikethroughStyle: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllStrikethroughColor(_ newValue: UIColor?) {
        _bs_set(strikethroughColor: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllUnderlineStyle(_ newValue: NSUnderlineStyle) {
        _bs_set(underlineStyle: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllUnderlineColor(_ newValue: UIColor?) {
        _bs_set(underlineColor: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllLigature(_ newValue: NSNumber?) {
        _bs_set(ligature: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllTextEffect(_ newValue: String?) {
        _bs_set(textEffect: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllObliqueness(_ newValue: NSNumber?) {
        _bs_set(obliqueness: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllExpansion(_ newValue: NSNumber?) {
        _bs_set(expansion: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllBaselineOffset(_ newValue: NSNumber?) {
        _bs_set(baselineOffset: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllVerticalGlyphForm(_ newValue: Bool) {
        _bs_set(verticalGlyphForm: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllLanguage(_ newValue: String?) {
        _bs_set(language: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllWritingDirection(_ newValue: [Any]?) {
        _bs_set(writingDirection: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllParagraphStyle(_ newValue: NSParagraphStyle?) {
        /*
        NSParagraphStyle is NOT toll-free bridged to CTParagraphStyleRef.
        
        CoreText can use both NSParagraphStyle and CTParagraphStyleRef,
        but UILabel/UITextView can only use NSParagraphStyle.
        
        We use NSParagraphStyle in both CoreText and UIKit.
        */
        _bs_set(paragraphStyle: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllAlignment(_ newValue: NSTextAlignment) {
        _bs_set(alignment: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllBaseWritingDirection(_ newValue: NSWritingDirection) {
        _bs_set(baseWritingDirection: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllLineSpacing(_ newValue: CGFloat) {
        _bs_set(lineSpacing: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllParagraphSpacing(_ newValue: CGFloat) {
        _bs_set(paragraphSpacing: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllParagraphSpacingBefore(_ newValue: CGFloat) {
        _bs_set(paragraphSpacingBefore: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllFirstLineHeadIndent(_ newValue: CGFloat) {
        _bs_set(firstLineHeadIndent: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllHeadIndent(_ newValue: CGFloat) {
        _bs_set(headIndent: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllTailIndent(_ newValue: CGFloat) {
        _bs_set(tailIndent: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllLineBreakMode(_ newValue: NSLineBreakMode) {
        _bs_set(lineBreakMode: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllMinimumLineHeight(_ newValue: CGFloat) {
        _bs_set(minimumLineHeight: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllMaximumLineHeight(_ newValue: CGFloat) {
        _bs_set(maximumLineHeight: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllLineHeightMultiple(_ newValue: CGFloat) {
        _bs_set(lineHeightMultiple: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllHyphenationFactor(_ newValue: Float) {
        _bs_set(hyphenationFactor: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllDefaultTabInterval(_ newValue: CGFloat) {
        _bs_set(defaultTabInterval: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllTabStops(_ newValue: [NSTextTab]?) {
        _bs_set(tabStops: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllTextShadow(_ newValue: TextShadow?) {
        _bs_set(textShadow: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllTextInnerShadow(_ newValue: TextShadow?) {
        _bs_set(textInnerShadow: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllTextUnderline(_ newValue: TextDecoration?) {
        _bs_set(textUnderline: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllTextStrikethrough(_ newValue: TextDecoration?) {
        _bs_set(textStrikethrough: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllTextBorder(_ newValue: TextBorder?) {
        _bs_set(textBorder: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllTextBackgroundBorder(_ newValue: TextBorder?) {
        _bs_set(textBackgroundBorder: newValue, range: NSRange(location: 0, length: length))
    }
    
    package func _bs_setAllTextGlyphTransform(_ newValue: CGAffineTransform) {
        _bs_set(textGlyphTransform: newValue, range: NSRange(location: 0, length: length))
    }
    
    // MARK: - Range Setter
    package func _bs_set(font: UIFont?, range: NSRange) {
        /*
         In iOS7 and later, UIFont is toll-free bridged to CTFontRef,
         although Apple does not mention it in documentation.
         
         In iOS6, UIFont is a wrapper for CTFontRef, so CoreText can alse use UIfont,
         but UILabel/UITextView cannot use CTFontRef.
         
         We use UIFont for both CoreText and UIKit.
         */
        _bs_set(attribute: NSAttributedString.Key.font, value: font, range: range)
    }
    package func _bs_set(kern: NSNumber?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key.kern, value: kern, range: range)
    }
    package func _bs_set(color: UIColor?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String), value: color?.cgColor, range: range)
        _bs_set(attribute: NSAttributedString.Key.foregroundColor, value: color, range: range)
    }
    package func _bs_set(backgroundColor: UIColor?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key.backgroundColor, value: backgroundColor, range: range)
    }
    package func _bs_set(strokeWidth: NSNumber?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key.strokeWidth, value: strokeWidth, range: range)
    }
    package func _bs_set(strokeColor: UIColor?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: kCTStrokeColorAttributeName as String), value: strokeColor?.cgColor, range: range)
        _bs_set(attribute: NSAttributedString.Key.strokeColor, value: strokeColor, range: range)
    }
    package func _bs_set(shadow: NSShadow?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key.shadow, value: shadow, range: range)
    }
    package func _bs_set(strikethroughStyle: NSUnderlineStyle, range: NSRange) {
        let style = strikethroughStyle.rawValue == 0 ? nil : strikethroughStyle.rawValue
        _bs_set(attribute: NSAttributedString.Key.strikethroughStyle, value: style, range: range)
    }
    package func _bs_set(strikethroughColor: UIColor?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key.strikethroughColor, value: strikethroughColor, range: range)
    }
    package func _bs_set(underlineStyle: NSUnderlineStyle, range: NSRange) {
        let style = underlineStyle.rawValue == 0 ? nil : underlineStyle.rawValue
        _bs_set(attribute: NSAttributedString.Key.underlineStyle, value: style, range: range)
    }
    package func _bs_set(underlineColor: UIColor?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: kCTUnderlineColorAttributeName as String), value: underlineColor?.cgColor, range: range)
        _bs_set(attribute: NSAttributedString.Key.underlineColor, value: underlineColor, range: range)
    }
    package func _bs_set(ligature: NSNumber?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key.ligature, value: ligature, range: range)
    }
    package func _bs_set(textEffect: String?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key.textEffect, value: textEffect, range: range)
    }
    package func _bs_set(obliqueness: NSNumber?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key.obliqueness, value: obliqueness, range: range)
    }
    package func _bs_set(expansion: NSNumber?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key.expansion, value: expansion, range: range)
    }
    package func _bs_set(baselineOffset: NSNumber?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key.baselineOffset, value: baselineOffset, range: range)
    }
    package func _bs_set(verticalGlyphForm: Bool, range: NSRange) {
        let v = verticalGlyphForm ? true : nil
        _bs_set(attribute: NSAttributedString.Key.verticalGlyphForm, value: v, range: range)
    }
    package func _bs_set(language: String?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: kCTLanguageAttributeName as String), value: language, range: range)
    }
    package func _bs_set(writingDirection: [Any]?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: kCTWritingDirectionAttributeName as String), value: writingDirection, range: range)
    }
    package func _bs_set(paragraphStyle: NSParagraphStyle?, range: NSRange) {
        /*
         NSParagraphStyle is NOT toll-free bridged to CTParagraphStyleRef.
         
         CoreText can use both NSParagraphStyle and CTParagraphStyleRef,
         but UILabel/UITextView can only use NSParagraphStyle.
         
         We use NSParagraphStyle in both CoreText and UIKit.
         */
        _bs_set(attribute: NSAttributedString.Key.paragraphStyle, value: paragraphStyle, range: range)
    }
    
    private func _bs_mutateParagraphStyle(in range: NSRange, _ mutate: (NSMutableParagraphStyle) -> Bool) {
        enumerateAttribute(.paragraphStyle, in: range, options: []) { valuein, subRange, _ in
            let base: NSParagraphStyle
            if let rawStyle = valuein {
                if CFGetTypeID(rawStyle as CFTypeRef) == CTParagraphStyleGetTypeID() {
                    base = NSParagraphStyle.bs_styleWith(ctStyle: rawStyle as! CTParagraphStyle)
                } else if let nsStyle = rawStyle as? NSParagraphStyle {
                    base = nsStyle
                } else {
                    base = NSParagraphStyle.default
                }
            } else {
                base = NSParagraphStyle.default
            }
            guard let style = base.mutableCopy() as? NSMutableParagraphStyle else { return }
            if mutate(style) {
                self._bs_set(paragraphStyle: style, range: subRange)
            }
        }
    }
    package func _bs_set(alignment: NSTextAlignment, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.alignment == alignment { return false }
            style.alignment = alignment
            return true
        }
    }
    package func _bs_set(baseWritingDirection: NSWritingDirection, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.baseWritingDirection == baseWritingDirection { return false }
            style.baseWritingDirection = baseWritingDirection
            return true
        }
    }
    package func _bs_set(lineSpacing: CGFloat, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.lineSpacing == lineSpacing { return false }
            style.lineSpacing = lineSpacing
            return true
        }
    }
    package func _bs_set(paragraphSpacing: CGFloat, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.paragraphSpacing == paragraphSpacing { return false }
            style.paragraphSpacing = paragraphSpacing
            return true
        }
    }
    package func _bs_set(paragraphSpacingBefore: CGFloat, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.paragraphSpacingBefore == paragraphSpacingBefore { return false }
            style.paragraphSpacingBefore = paragraphSpacingBefore
            return true
        }
    }
    package func _bs_set(firstLineHeadIndent: CGFloat, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.firstLineHeadIndent == firstLineHeadIndent { return false }
            style.firstLineHeadIndent = firstLineHeadIndent
            return true
        }
    }
    package func _bs_set(headIndent: CGFloat, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.headIndent == headIndent { return false }
            style.headIndent = headIndent
            return true
        }
    }
    package func _bs_set(tailIndent: CGFloat, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.tailIndent == tailIndent { return false }
            style.tailIndent = tailIndent
            return true
        }
    }
    package func _bs_set(lineBreakMode: NSLineBreakMode, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.lineBreakMode == lineBreakMode { return false }
            style.lineBreakMode = lineBreakMode
            return true
        }
    }
    package func _bs_set(minimumLineHeight: CGFloat, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.minimumLineHeight == minimumLineHeight { return false }
            style.minimumLineHeight = minimumLineHeight
            return true
        }
    }
    package func _bs_set(maximumLineHeight: CGFloat, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.maximumLineHeight == maximumLineHeight { return false }
            style.maximumLineHeight = maximumLineHeight
            return true
        }
    }
    package func _bs_set(lineHeightMultiple: CGFloat, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.lineHeightMultiple == lineHeightMultiple { return false }
            style.lineHeightMultiple = lineHeightMultiple
            return true
        }
    }
    package func _bs_set(hyphenationFactor: Float, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.hyphenationFactor == hyphenationFactor { return false }
            style.hyphenationFactor = hyphenationFactor
            return true
        }
    }
    package func _bs_set(defaultTabInterval: CGFloat, range: NSRange) {
        _bs_mutateParagraphStyle(in: range) { style in
            if style.defaultTabInterval == defaultTabInterval { return false }
            style.defaultTabInterval = defaultTabInterval
            return true
        }
    }
    package func _bs_set(tabStops: [NSTextTab]?, range: NSRange) {
        let target = tabStops ?? []
        _bs_mutateParagraphStyle(in: range) { style in
            if style.tabStops == target { return false }
            style.tabStops = target
            return true
        }
    }
    package func _bs_set(superscript: NSNumber?, range: NSRange) {
        var s = superscript
        if (s == 0) {
            s = nil
        }
        _bs_set(attribute: NSAttributedString.Key(rawValue: kCTSuperscriptAttributeName as String), value: s, range: range)
    }
    package func _bs_set(glyphInfo: CTGlyphInfo?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: kCTGlyphInfoAttributeName as String), value: glyphInfo, range: range)
    }
    package func _bs_set(characterShape: NSNumber?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: "CTCharacterShape"), value: characterShape, range: range)
    }
    package func _bs_set(runDelegate: CTRunDelegate?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: kCTRunDelegateAttributeName as String), value: runDelegate, range: range)
    }
    package func _bs_set(baselineClass: CFString?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: kCTBaselineClassAttributeName as String), value: baselineClass, range: range)
    }
    package func _bs_set(baselineInfo: CFDictionary?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: kCTBaselineInfoAttributeName as String), value: baselineInfo, range: range)
    }
    package func _bs_set(referenceInfo: CFDictionary?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: kCTBaselineReferenceInfoAttributeName as String), value: referenceInfo, range: range)
    }
    package func _bs_set(rubyAnnotation ruby: CTRubyAnnotation?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: kCTRubyAnnotationAttributeName as String), value: ruby, range: range)
    }
    package func _bs_set(attachment: NSTextAttachment?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key.attachment, value: attachment, range: range)
    }
    package func _bs_set(link: Any?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key.link, value: link, range: range)
    }
    package func _bs_set(textBackedString: TextBackedString?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: TextAttribute.textBackedStringAttributeName), value: textBackedString, range: range)
    }
    package func _bs_set(textBinding: TextBinding?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: TextAttribute.textBindingAttributeName), value: textBinding, range: range)
    }
    package func _bs_set(textShadow: TextShadow?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: TextAttribute.textShadowAttributeName), value: textShadow, range: range)
    }
    package func _bs_set(textInnerShadow: TextShadow?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: TextAttribute.textInnerShadowAttributeName), value: textInnerShadow, range: range)
    }
    package func _bs_set(textUnderline: TextDecoration?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: TextAttribute.textUnderlineAttributeName), value: textUnderline, range: range)
    }
    package func _bs_set(textStrikethrough: TextDecoration?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: TextAttribute.textStrikethroughAttributeName), value: textStrikethrough, range: range)
    }
    package func _bs_set(textBorder: TextBorder?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: TextAttribute.textBorderAttributeName), value: textBorder, range: range)
    }
    package func _bs_set(textBackgroundBorder: TextBorder?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: TextAttribute.textBackgroundBorderAttributeName), value: textBackgroundBorder, range: range)
    }
    package func _bs_set(textAttachment: TextAttachment?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: TextAttribute.textAttachmentAttributeName), value: textAttachment, range: range)
    }
    package func _bs_set(textHighlight: TextHighlight?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: TextAttribute.textHighlightAttributeName), value: textHighlight, range: range)
    }
    package func _bs_set(textBlockBorder: TextBorder?, range: NSRange) {
        _bs_set(attribute: NSAttributedString.Key(rawValue: TextAttribute.textBlockBorderAttributeName), value: textBlockBorder, range: range)
    }
    package func _bs_set(textRubyAnnotation ruby: TextRubyAnnotation?, range: NSRange) {
        let rubyRef = ruby?.ctRubyAnnotation()
        _bs_set(rubyAnnotation: rubyRef, range: range)
    }
    package func _bs_set(textGlyphTransform: CGAffineTransform, range: NSRange) {
        let value = textGlyphTransform.isIdentity ? nil : NSValue(cgAffineTransform: textGlyphTransform)
        _bs_set(attribute: NSAttributedString.Key(rawValue: TextAttribute.textGlyphTransformAttributeName), value: value, range: range)
    }
    
    // Convenience methods for text highlight
    
    /**
     Convenience method to set text highlight
     
     @param range           text range
     @param color           text color (pass nil to ignore)
     @param backgroundColor text background color when highlight
     @param userInfo        user information dictionary (pass nil to ignore)
     @param action          tap action when user tap the highlight (pass nil to ignore)
     @param longPressAction long press action when user long press the highlight (pass nil to ignore)
     */
    package func _bs_set(textHighlightRange range: NSRange, color: UIColor?, backgroundColor: UIColor?, userInfo: [AnyHashable : Any]?, tapAction action: TextAction?, longPress longPressAction: TextAction?) {
        
        let highlight = TextHighlight.highlight(with: backgroundColor)
        highlight.userInfo = userInfo as NSDictionary?
        highlight.tapAction = action
        highlight.longPressAction = longPressAction
        if color != nil {
            _bs_set(color: color, range: range)
        }
        _bs_set(textHighlight: highlight, range: range)
    }
    
    /**
     Convenience method to set text highlight
     
     @param range           text range
     @param color           text color (pass nil to ignore)
     @param backgroundColor text background color when highlight
     @param action          tap action when user tap the highlight (pass nil to ignore)
     */
    package func _bs_set(textHighlightRange range: NSRange, color: UIColor?, backgroundColor: UIColor?, tapAction action: TextAction?) {
        _bs_set(textHighlightRange: range, color: color, backgroundColor: backgroundColor, userInfo: nil, tapAction: action, longPress: nil)
    }
    
    /**
     Convenience method to set text highlight
     
     @param range           text range
     @param color           text color (pass nil to ignore)
     @param backgroundColor text background color when highlight
     @param userInfo        tap action when user tap the highlight (pass nil to ignore)
     */
    package func _bs_set(textHighlightRange range: NSRange, color: UIColor?, backgroundColor: UIColor?, userInfo: [AnyHashable : Any]?) {
        _bs_set(textHighlightRange: range, color: color, backgroundColor: backgroundColor, userInfo: userInfo, tapAction: nil, longPress: nil)
    }
    
    // MARK: - Utilities
    
    /**
     Inserts into the receiver the characters of a given string at a given location.
     The new string inherit the attributes of the first replaced character from location.
     
     @param string  The string to insert into the receiver, must not be nil.
     @param location The location at which string is inserted. The location must not
     exceed the bounds of the receiver.
     @throw Raises an NSRangeException if the location out of bounds.
     */
    package func _bs_insert(string: String?, at location: Int) {
        guard let s = string else {
            return
        }
        replaceCharacters(in: NSRange(location: location, length: 0), with: s)
        _bs_removeDiscontinuousAttributes(in: NSRange(location: location, length: s.utf16.count))
    }
    
    /**
     Adds to the end of the receiver the characters of a given string.
     The new string inherit the attributes of the receiver's tail.
     
     @param string  The string to append to the receiver, must not be nil.
     */
    package func _bs_append(string: String?) {
        guard let s = string else {
            return
        }
        let length = self.length
        replaceCharacters(in: NSRange(location: length, length: 0), with: s)
        _bs_removeDiscontinuousAttributes(in: NSRange(location: length, length: s.utf16.count))
    }
    
    private static let clearColorToJoinedEmojiRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: "((👨‍👩‍👧‍👦|👨‍👩‍👦‍👦|👨‍👩‍👧‍👧|👩‍👩‍👧‍👦|👩‍👩‍👦‍👦|👩‍👩‍👧‍👧|👨‍👨‍👧‍👦|👨‍👨‍👦‍👦|👨‍👨‍👧‍👧)+|(👨‍👩‍👧|👩‍👩‍👦|👩‍👩‍👧|👨‍👨‍👦|👨‍👨‍👧))",
        options: []
    )
    
    /**
     Set foreground color with [UIColor clearColor] in joined-emoji range.
     Emoji drawing will not be affected by the foreground color.
     
     @discussion In iOS 8.3, Apple releases some new diversified emojis.
     There's some single emoji which can be assembled to a new 'joined-emoji'.
     The joiner is unicode character 'ZERO WIDTH JOINER' (U+200D).
     For example: 👨👩👧👧 -> 👨‍👩‍👧‍👧.
     
     When there are more than 5 'joined-emoji' in a same CTLine, CoreText may render some
     extra glyphs above the emoji. It's a bug in CoreText, try this method to avoid.
     This bug is fixed in iOS 9.
     */
    package func _bs_setClearColorToJoinedEmoji() {
        let str = string
        if str.utf16.count < 8 {
            return
        }
        // Most string do not contains the joined-emoji, test the joiner first.
        var containsJoiner = false
        let nsStr = str as NSString
        
        for i in 0..<nsStr.length {
            let char: UniChar = nsStr.character(at: i)
            if char == 0x200d {
                // 'ZERO WIDTH JOINER' (U+200D)
                containsJoiner = true
                break
            }
        }
        if !containsJoiner {
            return
        }
        
        let regex = NSMutableAttributedString.clearColorToJoinedEmojiRegex
        
        let clear = UIColor.clear
        regex?.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            guard let r = result?.range else { return }
            self._bs_set(color: clear, range: r)
        })
    }
    
    private static let allDiscontinuousAttributeKeys: [NSAttributedString.Key] = [
        NSAttributedString.Key(kCTSuperscriptAttributeName as String),
        NSAttributedString.Key(kCTRunDelegateAttributeName as String),
        NSAttributedString.Key(TextAttribute.textBackedStringAttributeName),
        NSAttributedString.Key(TextAttribute.textBindingAttributeName),
        NSAttributedString.Key(TextAttribute.textAttachmentAttributeName),
        NSAttributedString.Key(kCTRubyAnnotationAttributeName as String),
        NSAttributedString.Key.attachment
    ]
    
    /**
     Returns all discontinuous attribute keys, such as RunDelegate/Attachment/Ruby.
     
     @discussion These attributes can only set to a specified range of text, and
     should not extend to other range when editing text.
     */
    package class func _bs_allDiscontinuousAttributeKeys() -> [NSAttributedString.Key] {
        return allDiscontinuousAttributeKeys
    }
    
    /**
     Removes all discontinuous attributes in a specified range.
     See `allDiscontinuousAttributeKeys`.
     
     @param range A text range.
     */
    package func _bs_removeDiscontinuousAttributes(in range: NSRange) {
        
        for key in NSMutableAttributedString._bs_allDiscontinuousAttributeKeys() {
            removeAttribute(key, range: range)
        }
    }
}
