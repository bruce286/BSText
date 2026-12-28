//
//  NSAttributedStringExtension.swift
//  BSTextCompat
//
//  Legacy `@objc public bs_*` API compatibility layer.
//  Forwards directly to `BSTextRender`'s `package _bs_*` helpers with zero duplication.
//

@_exported import BSTextRender
import UIKit

extension NSAttributedString {
    @objc public var bs_attributes: [NSAttributedString.Key : Any]? {
        return self._bs_attributes
    }
    @objc public var bs_font: UIFont? {
        return self._bs_font
    }
    @objc public var bs_kern: NSNumber? {
        return self._bs_kern
    }
    @objc public var bs_color: UIColor? {
        return self._bs_color
    }
    @objc public var bs_backgroundColor: UIColor? {
        return self._bs_backgroundColor
    }
    @objc public var bs_strokeWidth: NSNumber? {
        return self._bs_strokeWidth
    }
    @objc public var bs_strokeColor: UIColor? {
        return self._bs_strokeColor
    }
    @objc public var bs_shadow: NSShadow? {
        return self._bs_shadow
    }
    @objc public var bs_strikethroughStyle: NSUnderlineStyle {
        return self._bs_strikethroughStyle
    }
    @objc public var bs_strikethroughColor: UIColor? {
        return self._bs_strikethroughColor
    }
    @objc public var bs_underlineStyle: NSUnderlineStyle {
        return self._bs_underlineStyle
    }
    @objc public var bs_underlineColor: UIColor? {
        return self._bs_underlineColor
    }
    @objc public var bs_ligature: NSNumber? {
        return self._bs_ligature
    }
    @objc public var bs_textEffect: String? {
        return self._bs_textEffect
    }
    @objc public var bs_obliqueness: NSNumber? {
        return self._bs_obliqueness
    }
    @objc public var bs_expansion: NSNumber? {
        return self._bs_expansion
    }
    @objc public var bs_baselineOffset: NSNumber? {
        return self._bs_baselineOffset
    }
    @objc public var bs_verticalGlyphForm: Bool {
        return self._bs_verticalGlyphForm
    }
    @objc public var bs_language: String? {
        return self._bs_language
    }
    @objc public var bs_writingDirection: [Any]? {
        return self._bs_writingDirection
    }
    @objc public var bs_paragraphStyle: NSParagraphStyle? {
        return self._bs_paragraphStyle
    }
    @objc public var bs_alignment: NSTextAlignment {
        return self._bs_alignment
    }
    @objc public var bs_lineBreakMode: NSLineBreakMode {
        return self._bs_lineBreakMode
    }
    @objc public var bs_lineSpacing: CGFloat {
        return self._bs_lineSpacing
    }
    @objc public var bs_paragraphSpacing: CGFloat {
        return self._bs_paragraphSpacing
    }
    @objc public var bs_paragraphSpacingBefore: CGFloat {
        return self._bs_paragraphSpacingBefore
    }
    @objc public var bs_firstLineHeadIndent: CGFloat {
        return self._bs_firstLineHeadIndent
    }
    @objc public var bs_headIndent: CGFloat {
        return self._bs_headIndent
    }
    @objc public var bs_tailIndent: CGFloat {
        return self._bs_tailIndent
    }
    @objc public var bs_minimumLineHeight: CGFloat {
        return self._bs_minimumLineHeight
    }
    @objc public var bs_maximumLineHeight: CGFloat {
        return self._bs_maximumLineHeight
    }
    @objc public var bs_lineHeightMultiple: CGFloat {
        return self._bs_lineHeightMultiple
    }
    @objc public var bs_baseWritingDirection: NSWritingDirection {
        return self._bs_baseWritingDirection
    }
    @objc public var bs_hyphenationFactor: Float {
        return self._bs_hyphenationFactor
    }
    @objc public var bs_defaultTabInterval: CGFloat {
        return self._bs_defaultTabInterval
    }
    @objc public var bs_tabStops: [NSTextTab]? {
        return self._bs_tabStops
    }
    @objc public class func bs_unarchive(from data: Data?) -> NSAttributedString? {
        return NSAttributedString._bs_unarchive(from: data)
    }
    @objc public func bs_archiveToData() -> Data? {
        return self._bs_archiveToData()
    }
    @objc(bs_attributesAtIndex:)
    public func bs_attributes(at index: Int) -> [NSAttributedString.Key : Any]? {
        return self._bs_attributes(at: index)
    }
    @objc(bs_attribute:atIndex:)
    public func bs_attribute(_ attributeName: NSAttributedString.Key?, at index: Int) -> Any? {
        return self._bs_attribute(attributeName, at: index)
    }
    @objc(bs_fontAtIndex:)
    public func bs_font(at index: Int) -> UIFont? {
        return self._bs_font(at: index)
    }
    @objc(bs_kernAtIndex:)
    public func bs_kern(at index: Int) -> NSNumber? {
        return self._bs_kern(at: index)
    }
    @objc(bs_colorAtIndex:)
    public func bs_color(at index: Int) -> UIColor? {
        return self._bs_color(at: index)
    }
    @objc(bs_backgroundColorAtIndex:)
    public func bs_backgroundColor(at index: Int) -> UIColor? {
        return self._bs_backgroundColor(at: index)
    }
    @objc(bs_strokeWidthAtIndex:)
    public func bs_strokeWidth(at index: Int) -> NSNumber? {
        return self._bs_strokeWidth(at: index)
    }
    @objc(bs_strokeColorAtIndex:)
    public func bs_strokeColor(at index: Int) -> UIColor? {
        return self._bs_strokeColor(at: index)
    }
    @objc(bs_shadowAtIndex:)
    public func bs_shadow(at index: Int) -> NSShadow? {
        return self._bs_shadow(at: index)
    }
    @objc(bs_strikethroughStyleAtIndex:)
    public func bs_strikethroughStyle(at index: Int) -> NSUnderlineStyle {
        return self._bs_strikethroughStyle(at: index)
    }
    @objc(bs_strikethroughColorAtIndex:)
    public func bs_strikethroughColor(at index: Int) -> UIColor? {
        return self._bs_strikethroughColor(at: index)
    }
    @objc(bs_underlineStyleAtIndex:)
    public func bs_underlineStyle(at index: Int) -> NSUnderlineStyle {
        return self._bs_underlineStyle(at: index)
    }
    @objc(bs_underlineColorAtIndex:)
    public func bs_underlineColor(at index: Int) -> UIColor? {
        return self._bs_underlineColor(at: index)
    }
    @objc(bs_ligatureAtIndex:)
    public func bs_ligature(at index: Int) -> NSNumber? {
        return self._bs_ligature(at: index)
    }
    @objc(bs_textEffectAtIndex:)
    public func bs_textEffect(at index: Int) -> String? {
        return self._bs_textEffect(at: index)
    }
    @objc(bs_obliquenessAtIndex:)
    public func bs_obliqueness(at index: Int) -> NSNumber? {
        return self._bs_obliqueness(at: index)
    }
    @objc(bs_expansionAtIndex:)
    public func bs_expansion(at index: Int) -> NSNumber? {
        return self._bs_expansion(at: index)
    }
    @objc(bs_baselineOffsetAtIndex:)
    public func bs_baselineOffset(at index: Int) -> NSNumber? {
        return self._bs_baselineOffset(at: index)
    }
    @objc(bs_verticalGlyphFormAtIndex:)
    public func bs_verticalGlyphForm(at index: Int) -> Bool {
        return self._bs_verticalGlyphForm(at: index)
    }
    @objc(bs_languageAtIndex:)
    public func bs_language(at index: Int) -> String? {
        return self._bs_language(at: index)
    }
    @objc(bs_writingDirectionAtIndex:)
    public func bs_writingDirection(at index: Int) -> [Any]? {
        return self._bs_writingDirection(at: index)
    }
    @objc(bs_paragraphStyleAtIndex:)
    public func bs_paragraphStyle(at index: Int) -> NSParagraphStyle? {
        return self._bs_paragraphStyle(at: index)
    }
    @objc(bs_alignmentAtIndex:)
    public func bs_alignment(at index: Int) -> NSTextAlignment {
        return self._bs_alignment(at: index)
    }
    @objc(bs_lineBreakModeAtIndex:)
    public func bs_lineBreakMode(at index: Int) -> NSLineBreakMode {
        return self._bs_lineBreakMode(at: index)
    }
    @objc(bs_lineSpacingAtIndex:)
    public func bs_lineSpacing(at index: Int) -> CGFloat {
        return self._bs_lineSpacing(at: index)
    }
    @objc(bs_paragraphSpacingAtIndex:)
    public func bs_paragraphSpacing(at index: Int) -> CGFloat {
        return self._bs_paragraphSpacing(at: index)
    }
    @objc(bs_paragraphSpacingBeforeAtIndex:)
    public func bs_paragraphSpacingBefore(at index: Int) -> CGFloat {
        return self._bs_paragraphSpacingBefore(at: index)
    }
    @objc(bs_firstLineHeadIndentAtIndex:)
    public func bs_firstLineHeadIndent(at index: Int) -> CGFloat {
        return self._bs_firstLineHeadIndent(at: index)
    }
    @objc(bs_headIndentAtIndex:)
    public func bs_headIndent(at index: Int) -> CGFloat {
        return self._bs_headIndent(at: index)
    }
    @objc(bs_tailIndentAtIndex:)
    public func bs_tailIndent(at index: Int) -> CGFloat {
        return self._bs_tailIndent(at: index)
    }
    @objc(bs_minimumLineHeightAtIndex:)
    public func bs_minimumLineHeight(at index: Int) -> CGFloat {
        return self._bs_minimumLineHeight(at: index)
    }
    @objc(bs_maximumLineHeightAtIndex:)
    public func bs_maximumLineHeight(at index: Int) -> CGFloat {
        return self._bs_maximumLineHeight(at: index)
    }
    @objc(bs_lineHeightMultipleAtIndex:)
    public func bs_lineHeightMultiple(at index: Int) -> CGFloat {
        return self._bs_lineHeightMultiple(at: index)
    }
    @objc(bs_baseWritingDirectionAtIndex:)
    public func bs_baseWritingDirection(at index: Int) -> NSWritingDirection {
        return self._bs_baseWritingDirection(at: index)
    }
    @objc(bs_hyphenationFactorAtIndex:)
    public func bs_hyphenationFactor(at index: Int) -> Float {
        return self._bs_hyphenationFactor(at: index)
    }
    @objc(bs_defaultTabIntervalAtIndex:)
    public func bs_defaultTabInterval(at index: Int) -> CGFloat {
        return self._bs_defaultTabInterval(at: index)
    }
    @objc(bs_tabStopsAtIndex:)
    public func bs_tabStops(at index: Int) -> [NSTextTab]? {
        return self._bs_tabStops(at: index)
    }
    @objc public var bs_textShadow: TextShadow? {
        return self._bs_textShadow
    }
    @objc(bs_textShadowAtIndex:)
    public func bs_textShadow(at index: Int) -> TextShadow? {
        return self._bs_textShadow(at: index)
    }
    @objc public var bs_textInnerShadow: TextShadow? {
        return self._bs_textInnerShadow
    }
    @objc(bs_textInnerShadowAtIndex:)
    public func bs_textInnerShadow(at index: Int) -> TextShadow? {
        return self._bs_textInnerShadow(at: index)
    }
    @objc public var bs_textUnderline: TextDecoration? {
        return self._bs_textUnderline
    }
    @objc(bs_textUnderlineAtIndex:)
    public func bs_textUnderline(at index: Int) -> TextDecoration? {
        return self._bs_textUnderline(at: index)
    }
    @objc public var bs_textStrikethrough: TextDecoration? {
        return self._bs_textStrikethrough
    }
    @objc(bs_textStrikethroughAtIndex:)
    public func bs_textStrikethrough(at index: Int) -> TextDecoration? {
        return self._bs_textStrikethrough(at: index)
    }
    @objc public var bs_textBorder: TextBorder? {
        return self._bs_textBorder
    }
    @objc(bs_textBorderAtIndex:)
    public func bs_textBorder(at index: Int) -> TextBorder? {
        return self._bs_textBorder(at: index)
    }
    @objc public var bs_textBackgroundBorder: TextBorder? {
        return self._bs_textBackgroundBorder
    }
    @objc(bs_textBackgroundBorderAtIndex:)
    public func bs_textBackgroundBorder(at index: Int) -> TextBorder? {
        return self._bs_textBackgroundBorder(at: index)
    }
    @objc public var bs_textGlyphTransform: CGAffineTransform {
        return self._bs_textGlyphTransform
    }
    @objc(bs_textGlyphTransformAtIndex:)
    public func bs_textGlyphTransform(at index: Int) -> CGAffineTransform {
        return self._bs_textGlyphTransform(at: index)
    }
    @objc(bs_plainTextForRange:)
    public func bs_plainText(for range: NSRange) -> String? {
        return self._bs_plainText(for: range)
    }
    @objc(bs_attachmentStringWithContent:contentMode:width:ascent:descent:)
    public class func bs_attachmentString(with content: Any?, contentMode: UIView.ContentMode, width: CGFloat, ascent: CGFloat, descent: CGFloat) -> NSMutableAttributedString {
        return NSAttributedString._bs_attachmentString(with: content, contentMode: contentMode, width: width, ascent: ascent, descent: descent)
    }
    @objc(bs_attachmentStringWithContent:contentMode:attachmentSize:alignToFont:alignment:)
    public class func bs_attachmentString(with content: Any?, contentMode: UIView.ContentMode, attachmentSize: CGSize, alignTo font: UIFont?, alignment: TextVerticalAlignment) -> NSMutableAttributedString? {
        return NSAttributedString._bs_attachmentString(with: content, contentMode: contentMode, attachmentSize: attachmentSize, alignTo: font, alignment: alignment)
    }
    @MainActor
    @objc(bs_attachmentStringWithEmojiImage:fontSize:)
    public class func bs_attachmentString(with emojiImage: UIImage?, fontSize: CGFloat) -> NSMutableAttributedString? {
        return NSAttributedString._bs_attachmentString(with: emojiImage, fontSize: fontSize)
    }
    @objc public var bs_rangeOfAll: NSRange {
        return self._bs_rangeOfAll
    }
    @objc public func bs_isSharedAttributesInAllRange() -> Bool {
        return self._bs_isSharedAttributesInAllRange()
    }
    @objc public func bs_canDrawWithUIKit() -> Bool {
        return self._bs_canDrawWithUIKit()
    }
}

extension NSMutableAttributedString {
    @objc public func bs_setAttributes(_ attributes: [NSAttributedString.Key : Any]?) {
        self._bs_setAttributes(attributes)
    }
    @objc public override var bs_attributes: [NSAttributedString.Key : Any]? {
        get { return self._bs_attributes }
        set { self._bs_setAllAttributes(newValue) }
    }
    @objc(bs_setAttribute:value:)
    public func bs_set(attribute name: NSAttributedString.Key?, value: Any?) {
        self._bs_set(attribute: name, value: value)
    }
    @objc(bs_setAttribute:value:range:)
    public func bs_set(attribute name: NSAttributedString.Key?, value: Any?, range: NSRange) {
        self._bs_set(attribute: name, value: value, range: range)
    }
    @objc(bs_removeAttributesInRange:)
    public func bs_removeAttributes(in range: NSRange) {
        self._bs_removeAttributes(in: range)
    }
    @objc public override var bs_font: UIFont? {
        get { return self._bs_font }
        set { self._bs_setAllFont(newValue) }
    }
    public override var bs_kern: NSNumber? {
        get { return self._bs_kern }
        set { self._bs_setAllKern(newValue) }
    }
    @objc public override var bs_color: UIColor? {
        get { return self._bs_color }
        set { self._bs_setAllColor(newValue) }
    }
    @objc public override var bs_backgroundColor: UIColor? {
        get { return self._bs_backgroundColor }
        set { self._bs_setAllBackgroundColor(newValue) }
    }
    public override var bs_strokeWidth: NSNumber? {
        get { return self._bs_strokeWidth }
        set { self._bs_setAllStrokeWidth(newValue) }
    }
    public override var bs_strokeColor: UIColor? {
        get { return self._bs_strokeColor }
        set { self._bs_setAllStrokeColor(newValue) }
    }
    public override var bs_shadow: NSShadow? {
        get { return self._bs_shadow }
        set { self._bs_setAllShadow(newValue) }
    }
    public override var bs_strikethroughStyle: NSUnderlineStyle {
        get { return self._bs_strikethroughStyle }
        set { self._bs_setAllStrikethroughStyle(newValue) }
    }
    public override var bs_strikethroughColor: UIColor? {
        get { return self._bs_strikethroughColor }
        set { self._bs_setAllStrikethroughColor(newValue) }
    }
    public override var bs_underlineStyle: NSUnderlineStyle {
        get { return self._bs_underlineStyle }
        set { self._bs_setAllUnderlineStyle(newValue) }
    }
    public override var bs_underlineColor: UIColor? {
        get { return self._bs_underlineColor }
        set { self._bs_setAllUnderlineColor(newValue) }
    }
    public override var bs_ligature: NSNumber? {
        get { return self._bs_ligature }
        set { self._bs_setAllLigature(newValue) }
    }
    public override var bs_textEffect: String? {
        get { return self._bs_textEffect }
        set { self._bs_setAllTextEffect(newValue) }
    }
    public override var bs_obliqueness: NSNumber? {
        get { return self._bs_obliqueness }
        set { self._bs_setAllObliqueness(newValue) }
    }
    public override var bs_expansion: NSNumber? {
        get { return self._bs_expansion }
        set { self._bs_setAllExpansion(newValue) }
    }
    public override var bs_baselineOffset: NSNumber? {
        get { return self._bs_baselineOffset }
        set { self._bs_setAllBaselineOffset(newValue) }
    }
    public override var bs_verticalGlyphForm: Bool {
        get { return self._bs_verticalGlyphForm }
        set { self._bs_setAllVerticalGlyphForm(newValue) }
    }
    public override var bs_language: String? {
        get { return self._bs_language }
        set { self._bs_setAllLanguage(newValue) }
    }
    public override var bs_writingDirection: [Any]? {
        get { return self._bs_writingDirection }
        set { self._bs_setAllWritingDirection(newValue) }
    }
    public override var bs_paragraphStyle: NSParagraphStyle? {
        get { return self._bs_paragraphStyle }
        set { self._bs_setAllParagraphStyle(newValue) }
    }
    public override var bs_alignment: NSTextAlignment {
        get { return self._bs_alignment }
        set { self._bs_setAllAlignment(newValue) }
    }
    public override var bs_baseWritingDirection: NSWritingDirection {
        get { return self._bs_baseWritingDirection }
        set { self._bs_setAllBaseWritingDirection(newValue) }
    }
    public override var bs_lineSpacing: CGFloat {
        get { return self._bs_lineSpacing }
        set { self._bs_setAllLineSpacing(newValue) }
    }
    public override var bs_paragraphSpacing: CGFloat {
        get { return self._bs_paragraphSpacing }
        set { self._bs_setAllParagraphSpacing(newValue) }
    }
    public override var bs_paragraphSpacingBefore: CGFloat {
        get { return self._bs_paragraphSpacingBefore }
        set { self._bs_setAllParagraphSpacingBefore(newValue) }
    }
    public override var bs_firstLineHeadIndent: CGFloat {
        get { return self._bs_firstLineHeadIndent }
        set { self._bs_setAllFirstLineHeadIndent(newValue) }
    }
    public override var bs_headIndent: CGFloat {
        get { return self._bs_headIndent }
        set { self._bs_setAllHeadIndent(newValue) }
    }
    public override var bs_tailIndent: CGFloat {
        get { return self._bs_tailIndent }
        set { self._bs_setAllTailIndent(newValue) }
    }
    public override var bs_lineBreakMode: NSLineBreakMode {
        get { return self._bs_lineBreakMode }
        set { self._bs_setAllLineBreakMode(newValue) }
    }
    public override var bs_minimumLineHeight: CGFloat {
        get { return self._bs_minimumLineHeight }
        set { self._bs_setAllMinimumLineHeight(newValue) }
    }
    public override var bs_maximumLineHeight: CGFloat {
        get { return self._bs_maximumLineHeight }
        set { self._bs_setAllMaximumLineHeight(newValue) }
    }
    public override var bs_lineHeightMultiple: CGFloat {
        get { return self._bs_lineHeightMultiple }
        set { self._bs_setAllLineHeightMultiple(newValue) }
    }
    public override var bs_hyphenationFactor: Float {
        get { return self._bs_hyphenationFactor }
        set { self._bs_setAllHyphenationFactor(newValue) }
    }
    public override var bs_defaultTabInterval: CGFloat {
        get { return self._bs_defaultTabInterval }
        set { self._bs_setAllDefaultTabInterval(newValue) }
    }
    public override var bs_tabStops: [NSTextTab]? {
        get { return self._bs_tabStops }
        set { self._bs_setAllTabStops(newValue) }
    }
    public override var bs_textShadow: TextShadow? {
        get { return self._bs_textShadow }
        set { self._bs_setAllTextShadow(newValue) }
    }
    public override var bs_textInnerShadow: TextShadow? {
        get { return self._bs_textInnerShadow }
        set { self._bs_setAllTextInnerShadow(newValue) }
    }
    public override var bs_textUnderline: TextDecoration? {
        get { return self._bs_textUnderline }
        set { self._bs_setAllTextUnderline(newValue) }
    }
    public override var bs_textStrikethrough: TextDecoration? {
        get { return self._bs_textStrikethrough }
        set { self._bs_setAllTextStrikethrough(newValue) }
    }
    public override var bs_textBorder: TextBorder? {
        get { return self._bs_textBorder }
        set { self._bs_setAllTextBorder(newValue) }
    }
    public override var bs_textBackgroundBorder: TextBorder? {
        get { return self._bs_textBackgroundBorder }
        set { self._bs_setAllTextBackgroundBorder(newValue) }
    }
    public override var bs_textGlyphTransform: CGAffineTransform {
        get { return self._bs_textGlyphTransform }
        set { self._bs_setAllTextGlyphTransform(newValue) }
    }
    @objc(bs_setFont:range:)
    public func bs_set(font: UIFont?, range: NSRange) {
        self._bs_set(font: font, range: range)
    }
    @objc(bs_setKern:range:)
    public func bs_set(kern: NSNumber?, range: NSRange) {
        self._bs_set(kern: kern, range: range)
    }
    @objc(bs_setColor:range:)
    public func bs_set(color: UIColor?, range: NSRange) {
        self._bs_set(color: color, range: range)
    }
    @objc(bs_setBackgroundColor:range:)
    public func bs_set(backgroundColor: UIColor?, range: NSRange) {
        self._bs_set(backgroundColor: backgroundColor, range: range)
    }
    @objc(bs_setStrokeWidth:range:)
    public func bs_set(strokeWidth: NSNumber?, range: NSRange) {
        self._bs_set(strokeWidth: strokeWidth, range: range)
    }
    @objc(bs_setStrokeColor:range:)
    public func bs_set(strokeColor: UIColor?, range: NSRange) {
        self._bs_set(strokeColor: strokeColor, range: range)
    }
    @objc(bs_setShadow:range:)
    public func bs_set(shadow: NSShadow?, range: NSRange) {
        self._bs_set(shadow: shadow, range: range)
    }
    @objc(bs_setStrikethroughStyle:range:)
    public func bs_set(strikethroughStyle: NSUnderlineStyle, range: NSRange) {
        self._bs_set(strikethroughStyle: strikethroughStyle, range: range)
    }
    @objc(bs_setStrikethroughColor:range:)
    public func bs_set(strikethroughColor: UIColor?, range: NSRange) {
        self._bs_set(strikethroughColor: strikethroughColor, range: range)
    }
    @objc(bs_setUnderlineStyle:range:)
    public func bs_set(underlineStyle: NSUnderlineStyle, range: NSRange) {
        self._bs_set(underlineStyle: underlineStyle, range: range)
    }
    @objc(bs_setUnderlineColor:range:)
    public func bs_set(underlineColor: UIColor?, range: NSRange) {
        self._bs_set(underlineColor: underlineColor, range: range)
    }
    @objc(bs_setLigature:range:)
    public func bs_set(ligature: NSNumber?, range: NSRange) {
        self._bs_set(ligature: ligature, range: range)
    }
    @objc(bs_setTextEffect:range:)
    public func bs_set(textEffect: String?, range: NSRange) {
        self._bs_set(textEffect: textEffect, range: range)
    }
    @objc(bs_setObliqueness:range:)
    public func bs_set(obliqueness: NSNumber?, range: NSRange) {
        self._bs_set(obliqueness: obliqueness, range: range)
    }
    @objc(bs_setExpansion:range:)
    public func bs_set(expansion: NSNumber?, range: NSRange) {
        self._bs_set(expansion: expansion, range: range)
    }
    @objc(bs_setBaselineOffset:range:)
    public func bs_set(baselineOffset: NSNumber?, range: NSRange) {
        self._bs_set(baselineOffset: baselineOffset, range: range)
    }
    @objc(bs_setVerticalGlyphForm:range:)
    public func bs_set(verticalGlyphForm: Bool, range: NSRange) {
        self._bs_set(verticalGlyphForm: verticalGlyphForm, range: range)
    }
    @objc(bs_setLanguage:range:)
    public func bs_set(language: String?, range: NSRange) {
        self._bs_set(language: language, range: range)
    }
    @objc(bs_setWritingDirection:range:)
    public func bs_set(writingDirection: [Any]?, range: NSRange) {
        self._bs_set(writingDirection: writingDirection, range: range)
    }
    @objc(bs_setParagraphStyle:range:)
    public func bs_set(paragraphStyle: NSParagraphStyle?, range: NSRange) {
        self._bs_set(paragraphStyle: paragraphStyle, range: range)
    }
    @objc(bs_setAlignment:range:)
    public func bs_set(alignment: NSTextAlignment, range: NSRange) {
        self._bs_set(alignment: alignment, range: range)
    }
    @objc(bs_setBaseWritingDirection:range:)
    public func bs_set(baseWritingDirection: NSWritingDirection, range: NSRange) {
        self._bs_set(baseWritingDirection: baseWritingDirection, range: range)
    }
    @objc(bs_setLineSpacing:range:)
    public func bs_set(lineSpacing: CGFloat, range: NSRange) {
        self._bs_set(lineSpacing: lineSpacing, range: range)
    }
    @objc(bs_setParagraphSpacing:range:)
    public func bs_set(paragraphSpacing: CGFloat, range: NSRange) {
        self._bs_set(paragraphSpacing: paragraphSpacing, range: range)
    }
    @objc(bs_setParagraphSpacingBefore:range:)
    public func bs_set(paragraphSpacingBefore: CGFloat, range: NSRange) {
        self._bs_set(paragraphSpacingBefore: paragraphSpacingBefore, range: range)
    }
    @objc(bs_setFirstLineHeadIndent:range:)
    public func bs_set(firstLineHeadIndent: CGFloat, range: NSRange) {
        self._bs_set(firstLineHeadIndent: firstLineHeadIndent, range: range)
    }
    @objc(bs_setHeadIndent:range:)
    public func bs_set(headIndent: CGFloat, range: NSRange) {
        self._bs_set(headIndent: headIndent, range: range)
    }
    @objc(bs_setTailIndent:range:)
    public func bs_set(tailIndent: CGFloat, range: NSRange) {
        self._bs_set(tailIndent: tailIndent, range: range)
    }
    @objc(bs_setLineBreakMode:range:)
    public func bs_set(lineBreakMode: NSLineBreakMode, range: NSRange) {
        self._bs_set(lineBreakMode: lineBreakMode, range: range)
    }
    @objc(bs_setMinimumLineHeight:range:)
    public func bs_set(minimumLineHeight: CGFloat, range: NSRange) {
        self._bs_set(minimumLineHeight: minimumLineHeight, range: range)
    }
    @objc(bs_setMaximumLineHeight:range:)
    public func bs_set(maximumLineHeight: CGFloat, range: NSRange) {
        self._bs_set(maximumLineHeight: maximumLineHeight, range: range)
    }
    @objc(bs_setLineHeightMultiple:range:)
    public func bs_set(lineHeightMultiple: CGFloat, range: NSRange) {
        self._bs_set(lineHeightMultiple: lineHeightMultiple, range: range)
    }
    @objc(bs_setHyphenationFactor:range:)
    public func bs_set(hyphenationFactor: Float, range: NSRange) {
        self._bs_set(hyphenationFactor: hyphenationFactor, range: range)
    }
    @objc(bs_setDefaultTabInterval:range:)
    public func bs_set(defaultTabInterval: CGFloat, range: NSRange) {
        self._bs_set(defaultTabInterval: defaultTabInterval, range: range)
    }
    @objc(bs_setTabStops:range:)
    public func bs_set(tabStops: [NSTextTab]?, range: NSRange) {
        self._bs_set(tabStops: tabStops, range: range)
    }
    @objc(bs_setSuperscript:range:)
    public func bs_set(superscript: NSNumber?, range: NSRange) {
        self._bs_set(superscript: superscript, range: range)
    }
    @objc(bs_setGlyphInfo:range:)
    public func bs_set(glyphInfo: CTGlyphInfo?, range: NSRange) {
        self._bs_set(glyphInfo: glyphInfo, range: range)
    }
    @objc(bs_setCharacterShape:range:)
    public func bs_set(characterShape: NSNumber?, range: NSRange) {
        self._bs_set(characterShape: characterShape, range: range)
    }
    @objc(bs_setRunDelegate:range:)
    public func bs_set(runDelegate: CTRunDelegate?, range: NSRange) {
        self._bs_set(runDelegate: runDelegate, range: range)
    }
    @objc(bs_setBaselineClass:range:)
    public func bs_set(baselineClass: CFString?, range: NSRange) {
        self._bs_set(baselineClass: baselineClass, range: range)
    }
    @objc(bs_setBaselineInfo:range:)
    public func bs_set(baselineInfo: CFDictionary?, range: NSRange) {
        self._bs_set(baselineInfo: baselineInfo, range: range)
    }
    @objc(bs_setBaselineReferenceInfo:range:)
    public func bs_set(referenceInfo: CFDictionary?, range: NSRange) {
        self._bs_set(referenceInfo: referenceInfo, range: range)
    }
    @objc(bs_setRubyAnnotation:range:)
    public func bs_set(rubyAnnotation ruby: CTRubyAnnotation?, range: NSRange) {
        self._bs_set(rubyAnnotation: ruby, range: range)
    }
    @objc(bs_setAttachment:range:)
    public func bs_set(attachment: NSTextAttachment?, range: NSRange) {
        self._bs_set(attachment: attachment, range: range)
    }
    @objc(bs_setLink:range:)
    public func bs_set(link: Any?, range: NSRange) {
        self._bs_set(link: link, range: range)
    }
    @objc(bs_setTextBackedString:range:)
    public func bs_set(textBackedString: TextBackedString?, range: NSRange) {
        self._bs_set(textBackedString: textBackedString, range: range)
    }
    @objc(bs_setTextBinding:range:)
    public func bs_set(textBinding: TextBinding?, range: NSRange) {
        self._bs_set(textBinding: textBinding, range: range)
    }
    @objc(bs_setTextShadow:range:)
    public func bs_set(textShadow: TextShadow?, range: NSRange) {
        self._bs_set(textShadow: textShadow, range: range)
    }
    @objc(bs_setTextInnerShadow:range:)
    public func bs_set(textInnerShadow: TextShadow?, range: NSRange) {
        self._bs_set(textInnerShadow: textInnerShadow, range: range)
    }
    @objc(bs_setTextUnderline:range:)
    public func bs_set(textUnderline: TextDecoration?, range: NSRange) {
        self._bs_set(textUnderline: textUnderline, range: range)
    }
    @objc(bs_setTextStrikethrough:range:)
    public func bs_set(textStrikethrough: TextDecoration?, range: NSRange) {
        self._bs_set(textStrikethrough: textStrikethrough, range: range)
    }
    @objc(bs_setTextBorder:range:)
    public func bs_set(textBorder: TextBorder?, range: NSRange) {
        self._bs_set(textBorder: textBorder, range: range)
    }
    @objc(bs_setTextBackgroundBorder:range:)
    public func bs_set(textBackgroundBorder: TextBorder?, range: NSRange) {
        self._bs_set(textBackgroundBorder: textBackgroundBorder, range: range)
    }
    @objc(bs_setTextAttachment:range:)
    public func bs_set(textAttachment: TextAttachment?, range: NSRange) {
        self._bs_set(textAttachment: textAttachment, range: range)
    }
    @objc(bs_setTextHighlight:range:)
    public func bs_set(textHighlight: TextHighlight?, range: NSRange) {
        self._bs_set(textHighlight: textHighlight, range: range)
    }
    @objc(bs_setTextBlockBorder:range:)
    public func bs_set(textBlockBorder: TextBorder?, range: NSRange) {
        self._bs_set(textBlockBorder: textBlockBorder, range: range)
    }
    @objc(bs_setTextRubyAnnotation:range:)
    public func bs_set(textRubyAnnotation ruby: TextRubyAnnotation?, range: NSRange) {
        self._bs_set(textRubyAnnotation: ruby, range: range)
    }
    @objc(bs_setTextGlyphTransform:range:)
    public func bs_set(textGlyphTransform: CGAffineTransform, range: NSRange) {
        self._bs_set(textGlyphTransform: textGlyphTransform, range: range)
    }
    @objc(bs_setTextHighlightRange:color:backgroundColor:userInfo:tapAction:longPress:)
    public func bs_set(textHighlightRange range: NSRange, color: UIColor?, backgroundColor: UIColor?, userInfo: [AnyHashable : Any]?, tapAction action: TextAction?, longPress longPressAction: TextAction?) {
        self._bs_set(textHighlightRange: range, color: color, backgroundColor: backgroundColor, userInfo: userInfo, tapAction: action, longPress: longPressAction)
    }
    @objc(bs_setTextHighlightRange:color:backgroundColor:tapAction:)
    public func bs_set(textHighlightRange range: NSRange, color: UIColor?, backgroundColor: UIColor?, tapAction action: TextAction?) {
        self._bs_set(textHighlightRange: range, color: color, backgroundColor: backgroundColor, tapAction: action)
    }
    @objc(bs_setTextHighlightRange:color:backgroundColor:userInfo:)
    public func bs_set(textHighlightRange range: NSRange, color: UIColor?, backgroundColor: UIColor?, userInfo: [AnyHashable : Any]?) {
        self._bs_set(textHighlightRange: range, color: color, backgroundColor: backgroundColor, userInfo: userInfo)
    }
    @objc(bs_insertString:atIndex:)
    public func bs_insert(string: String?, at location: Int) {
        self._bs_insert(string: string, at: location)
    }
    @objc(bs_appendString:)
    public func bs_append(string: String?) {
        self._bs_append(string: string)
    }
    @objc public func bs_setClearColorToJoinedEmoji() {
        self._bs_setClearColorToJoinedEmoji()
    }
    @objc public class func bs_allDiscontinuousAttributeKeys() -> [NSAttributedString.Key] {
        return NSMutableAttributedString._bs_allDiscontinuousAttributeKeys()
    }
    @objc(bs_removeDiscontinuousAttributesInRange:)
    public func bs_removeDiscontinuousAttributes(in range: NSRange) {
        self._bs_removeDiscontinuousAttributes(in: range)
    }
}
