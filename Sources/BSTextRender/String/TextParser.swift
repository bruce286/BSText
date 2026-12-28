//
//  TextParser.swift
//  BSText
//
//  Created by BlueSky on 2018/10/23.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import BSTextCore
import UIKit

private final class UncheckedMutableAttributedStringBox: @unchecked Sendable {
    let value: NSMutableAttributedString?
    init(_ value: NSMutableAttributedString?) { self.value = value }
}

/**
 The TextParser protocol declares the required method for text editor views and BSLabel
 to modify the text during editing.
 
 You can implement this protocol to add code highlighting or emoticon replacement for
 text editor views and BSLabel. See `TextSimpleMarkdownParser` and `TextSimpleEmoticonParser` for example.
 */
@objc public protocol TextParser: NSObjectProtocol {
    /**
     When text is changed in text editor views or BSLabel, this method will be called.
     
     @param text  The original attributed string. This method may parse the text and
     change the text attributes or content.
     
     @param selectedRange  Current selected range in `text`.
     This method should correct the range if the text content is changed. If there's
     no selected range (such as BSLabel), this value is NULL.
     
     @return If the 'text' is modified in this method, returns `YES`, otherwise returns `NO`.
     */
    @discardableResult
    func parseText(_ text: NSMutableAttributedString?, selectedRange: NSRangePointer?) -> Bool
}


/**
 A simple markdown parser.
 
 It'a very simple markdown parser, you can use this parser to highlight some
 small piece of markdown text.
 
 This markdown parser use regular expression to parse text, slow and weak.
 If you want to write a better parser, try these projests:
 https://github.com/NimbusKit/markdown
 https://github.com/dreamwieber/AttributedMarkdown
 https://github.com/indragiek/CocoaMarkdown
 
 Or you can use lex/yacc to generate your custom parser.
 */
public class TextSimpleMarkdownParser: NSObject, TextParser {
    
    private var font: UIFont?
    ///< h1~h6
    private var headerFonts: [UIFont] = []
    private var boldFont: UIFont?
    private var italicFont: UIFont?
    private var boldItalicFont: UIFont?
    private var monospaceFont: UIFont?
    private var border = TextBorder()
    ///< escape
    private var regexEscape = try! NSRegularExpression(pattern: "(\\\\\\\\|\\\\\\`|\\\\\\*|\\\\\\_|\\\\\\(|\\\\\\)|\\\\\\[|\\\\\\]|\\\\#|\\\\\\+|\\\\\\-|\\\\\\!)", options: [])
    ///< #header
    private var regexHeader = try! NSRegularExpression(pattern: "^((\\#{1,6}[^#].*)|(\\#{6}.+))$", options: .anchorsMatchLines)
    ///< header\n====
    private var regexH1 = try! NSRegularExpression(pattern: "^[^=\\n][^\\n]*\\n=+$", options: .anchorsMatchLines)
    ///< header\n----
    private var regexH2 = try! NSRegularExpression(pattern: "^[^-\\n][^\\n]*\\n-+$", options: .anchorsMatchLines)
    ///< ******
    private var regexBreakline = try! NSRegularExpression(pattern: "^[ \\t]*([*-])[ \\t]*((\\1)[ \\t]*){2,}[ \\t]*$", options: .anchorsMatchLines)
    ///< *text*  _text_
    private var regexEmphasis = try! NSRegularExpression(pattern: "((?<!\\*)\\*(?=[^ \\t*])(.+?)(?<=[^ \\t*])\\*(?!\\*)|(?<!_)_(?=[^ \\t_])(.+?)(?<=[^ \\t_])_(?!_))", options: [])
    ///< **text**
    private var regexStrong = try! NSRegularExpression(pattern: "(?<!\\*)\\*{2}(?=[^ \\t*])(.+?)(?<=[^ \\t*])\\*{2}(?!\\*)", options: [])
    ///< ***text*** ___text___
    private var regexStrongEmphasis = try! NSRegularExpression(pattern: "((?<!\\*)\\*{3}(?=[^ \\t*])(.+?)(?<=[^ \\t*])\\*{3}(?!\\*)|(?<!_)_{3}(?=[^ \\t_])(.+?)(?<=[^ \\t_])_{3}(?!_))", options: [])
    ///< __text__
    private var regexUnderline = try! NSRegularExpression(pattern: "(?<!_)__(?=[^ \\t_])(.+?)(?<=[^ \\t_])\\__(?!_)", options: [])
    ///< ~~text~~
    private var regexStrikethrough = try! NSRegularExpression(pattern: "(?<!~)~~(?=[^ \\t~])(.+?)(?<=[^ \\t~])\\~~(?!~)", options: [])
    ///< `text`
    private var regexInlineCode = try! NSRegularExpression(pattern: "(?<!`)(`{1,3})([^`\n]+?)\\1(?!`)", options: [])
    ///< [name](link)
    private var regexLink = try! NSRegularExpression(pattern: "!?\\[([^\\[\\]]+)\\](\\(([^\\(\\)]+)\\)|\\[([^\\[\\]]+)\\])", options: [])
    ///< [ref]:
    private var regexLinkRefer = try! NSRegularExpression(pattern: "^[ \\t]*\\[[^\\[\\]]\\]:", options: .anchorsMatchLines)
    ///< 1.text 2.text 3.text
    private var regexList = try! NSRegularExpression(pattern: "^[ \\t]*([*+-]|\\d+[.])[ \\t]+", options: .anchorsMatchLines)
    ///< > quote
    private var regexBlockQuote = try! NSRegularExpression(pattern: "^[ \\t]*>[ \\t>]*", options: .anchorsMatchLines)
    ///< \tcode \tcode
    private var regexCodeBlock = try! NSRegularExpression(pattern: "^[ \\t]*\\n(?:(?: {4}|\\t)[^\\n]*(?:\\n|\\z)(?:(?!(?: {4}|\\t))[ \\t]*\\n)*)+", options: .anchorsMatchLines)
    private var regexNotEmptyLine = try! NSRegularExpression(pattern: "^[ \\t]*[^ \\t]+[ \\t]*$", options: .anchorsMatchLines)
    
    private var _fontSize: CGFloat = 14
    
    /*/< default is 14 */
    public var fontSize: CGFloat {
        set {
            if newValue < 1 {
                _fontSize = 12
            } else {
                _fontSize = newValue
            }
            _updateFonts()
        }
        get {
            return _fontSize
        }
    }
    
    private var _headerFontSize: CGFloat = 20
    
    /*/< default is 20 */
    public var headerFontSize: CGFloat {
        set {
            if newValue < 1 {
                _headerFontSize = 20
            } else {
                _headerFontSize = newValue
            }
            _updateFonts()
        }
        get {
            return _headerFontSize
        }
    }
    
    public var textColor = UIColor.white
    public var controlTextColor: UIColor?
    public var headerTextColor: UIColor?
    public var inlineTextColor: UIColor?
    public var codeTextColor: UIColor?
    public var linkTextColor: UIColor?
    
    ///< reset the color properties to pre-defined value.
    @objc public func setColorWithBrightTheme() {
        textColor = UIColor.black
        controlTextColor = UIColor(white: 0.749, alpha: 1.000)
        headerTextColor = UIColor(red: 1.000, green: 0.502, blue: 0.000, alpha: 1.000)
        inlineTextColor = UIColor(white: 0.150, alpha: 1.000)
        codeTextColor = UIColor(white: 0.150, alpha: 1.000)
        linkTextColor = UIColor(red: 0.000, green: 0.478, blue: 0.962, alpha: 1.000)
        border = TextBorder()
        border.lineStyle = TextLineStyle.single
        border.fillColor = UIColor(white: 0.184, alpha: 0.090)
        border.strokeColor = UIColor(white: 0.546, alpha: 0.650)
        border.insets = UIEdgeInsets(top: -1, left: 0, bottom: -1, right: 0)
        border.cornerRadius = 2
        border.strokeWidth = TextUtilities.textCGFloat(fromPixel: 1)
    }
    
    ///< reset the color properties to pre-defined value.
    @objc public func setColorWithDarkTheme() {
        textColor = UIColor.white
        controlTextColor = UIColor(white: 0.604, alpha: 1.000)
        headerTextColor = UIColor(red: 0.558, green: 1.000, blue: 0.502, alpha: 1.000)
        inlineTextColor = UIColor(red: 1.000, green: 0.862, blue: 0.387, alpha: 1.000)
        codeTextColor = UIColor(white: 0.906, alpha: 1.000)
        linkTextColor = UIColor(red: 0.000, green: 0.646, blue: 1.000, alpha: 1.000)
        border = TextBorder()
        border.lineStyle = TextLineStyle.single
        border.fillColor = UIColor(white: 0.820, alpha: 0.130)
        border.strokeColor = UIColor(white: 1.000, alpha: 0.280)
        border.insets = UIEdgeInsets(top: -1, left: 0, bottom: -1, right: 0)
        border.cornerRadius = 2
        border.strokeWidth = TextUtilities.textCGFloat(fromPixel: 1)
    }
    
    @objc public override init() {
        super.init()
        
        _updateFonts()
        setColorWithBrightTheme()
    }
    
    private func _updateFonts() {
        font = UIFont.systemFont(ofSize: fontSize)
        headerFonts = [UIFont]()
        for i in 0..<6 {
            let size: CGFloat = headerFontSize - (headerFontSize - fontSize) / 5.0 * CGFloat(integerLiteral: i)
            headerFonts.append(UIFont.systemFont(ofSize: size))
        }
        boldFont = TextUtilities.textFont(withBold: font)
        italicFont = TextUtilities.textFont(withItalic: font)
        boldItalicFont = TextUtilities.textFont(withBoldItalic: font)
        monospaceFont = UIFont(name: "Menlo", size: fontSize)
        if monospaceFont == nil {
            monospaceFont = UIFont(name: "Courier", size: fontSize)
        }
    }
    
    private func lenghOfBeginWhite(in str: String?, with range: NSRange) -> Int {
        guard let s = str else {
            return 0
        }
        let nsStr = s as NSString
        guard range.location != NSNotFound, range.location >= 0, range.location + range.length <= nsStr.length else {
            return 0
        }
        for i in 0..<range.length {
            let c = nsStr.character(at: range.location + i)
            if c != 0x20 && c != 0x09 && c != 0x0A { // ' ', '\t', '\n'
                return i
            }
        }
        return range.length
    }
    
    private func lenghOfEndWhite(in str: String?, with range: NSRange) -> Int {
        guard let s = str else {
            return 0
        }
        let nsStr = s as NSString
        guard range.location != NSNotFound, range.location >= 0, range.location + range.length <= nsStr.length else {
            return 0
        }
        var i = range.length - 1
        while i >= 0 {
            let c = nsStr.character(at: range.location + i)
            if c != 0x20 && c != 0x09 && c != 0x0A {
                return range.length - 1 - i
            }
            i -= 1
        }
        return range.length
    }
    
    private func lenghOfBeginChar(_ c: Character, in str: String?, with range: NSRange) -> Int {
        guard let s = str, !s.isEmpty, let target = c.utf16.first else {
            return 0
        }
        let nsStr = s as NSString
        guard range.location != NSNotFound, range.location >= 0, range.location + range.length <= nsStr.length else {
            return 0
        }
        for i in 0..<range.length {
            if nsStr.character(at: range.location + i) != target {
                return i
            }
        }
        return range.length
    }
    
    @objc public func parseText(_ text: NSMutableAttributedString?, selectedRange range: NSRangePointer?) -> Bool {
        
        guard let t = text, t.length > 0 else {
            return false
        }
        
        t._bs_removeAttributes(in: NSRange(location: 0, length: t.length))
        t._bs_setAllFont(font)
        t._bs_setAllColor(textColor)
        let escapedString = NSMutableString(string: t.string)
        regexEscape.replaceMatches(in: escapedString, options: [], range: NSRange(location: 0, length: escapedString.length), withTemplate: "@@")
        let str = escapedString as String
        
        regexHeader.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r: NSRange = result!.range
            let whiteLen = self.lenghOfBeginWhite(in: str, with: r)
            var sharpLen = self.lenghOfBeginChar("#"["#".startIndex], in: str, with: NSRange(location: r.location + whiteLen, length: r.length - whiteLen))
            if sharpLen > 6 {
                sharpLen = 6
            }
            text?._bs_set(color: self.controlTextColor, range: NSRange(location: r.location, length: whiteLen + sharpLen))
            text?._bs_set(color: self.headerTextColor, range: NSRange(location: r.location + whiteLen + sharpLen, length: r.length - whiteLen - sharpLen))
            text?._bs_set(font: self.headerFonts[sharpLen - 1], range: r)
        })
        
        regexH1.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r = result!.range
            var linebreak: NSRange? = nil
            if let tmpRange = str.range(of: "\n", options: [], range: Range(r, in: str)!, locale: nil) {
                linebreak = NSRange(tmpRange, in: str)
            }
            
            if (linebreak?.location ?? 0) != NSNotFound {
                text?._bs_set(color: self.headerTextColor, range: NSRange(location: r.location, length: ((linebreak?.location ?? 0) - r.location)))
                text?._bs_set(font: self.headerFonts.first, range: NSRange(location: r.location, length: ((linebreak?.location ?? 0) - r.location) + 1))
                text?._bs_set(color: self.controlTextColor, range: NSRange(location: ((linebreak?.location ?? 0) + (linebreak?.length ?? 0)), length: (r.location + r.length - (linebreak?.location ?? 0) - (linebreak?.length ?? 0))))
            }
        })
        
        regexH2.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r = result!.range
            var linebreak: NSRange? = nil
            if let tmpRange = str.range(of: "\n", options: [], range: Range(r, in: str)!, locale: nil) {
                linebreak = NSRange(tmpRange, in: str)
            }
            
            if (linebreak?.location ?? 0) != NSNotFound {
                text?._bs_set(color: self.headerTextColor, range: NSRange(location: r.location, length: ((linebreak?.location ?? 0) - r.location)))
                text?._bs_set(font: self.headerFonts[1], range: NSRange(location: r.location, length: ((linebreak?.location ?? 0) - r.location) + 1))
                text?._bs_set(color: self.controlTextColor, range: NSRange(location: ((linebreak?.location ?? 0) + (linebreak?.length ?? 0)), length: (r.location + r.length - (linebreak?.location ?? 0) - (linebreak?.length ?? 0))))
            }
        })
        
        regexBreakline.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            text?._bs_set(color: self.controlTextColor, range: (result?.range)!)
        })
        
        regexEmphasis.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r = result!.range
            text?._bs_set(color: self.controlTextColor, range: NSRange(location: r.location, length: 1))
            text?._bs_set(color: self.controlTextColor, range: NSRange(location: (r.location + r.length) - 1, length: 1))
            text?._bs_set(font: self.italicFont, range: NSRange(location: r.location + 1, length: r.length - 2))
        })
        
        regexStrong.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r = result!.range
            text?._bs_set(color: self.controlTextColor, range: NSRange(location: r.location, length: 2))
            text?._bs_set(color: self.controlTextColor, range: NSRange(location: (r.location + r.length) - 2, length: 2))
            text?._bs_set(font: self.boldFont, range: NSRange(location: r.location + 2, length: r.length - 4))
        })
        
        regexStrongEmphasis.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r = result!.range
            text?._bs_set(color: self.controlTextColor, range: NSRange(location: r.location, length: 3))
            text?._bs_set(color: self.controlTextColor, range: NSRange(location: (r.location + r.length) - 3, length: 3))
            text?._bs_set(font: self.boldItalicFont, range: NSRange(location: r.location + 3, length: r.length - 6))
        })

        regexUnderline.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r = result!.range
            text?._bs_set(color: self.controlTextColor, range: NSRange(location: r.location, length: 2))
            text?._bs_set(color: self.controlTextColor, range: NSRange(location: (r.location + r.length) - 2, length: 2))
            text?._bs_set(textUnderline: TextDecoration.decoration(with: TextLineStyle.single, width: 1, color: nil), range: NSRange(location: r.location + 2, length: r.length - 4))
        })
        
        regexStrikethrough.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r = result!.range
            text?._bs_set(color: self.controlTextColor, range: NSRange(location: r.location, length: 2))
            text?._bs_set(color: self.controlTextColor, range: NSRange(location: (r.location + r.length) - 2, length: 2))
            text?._bs_set(textStrikethrough: TextDecoration.decoration(with: TextLineStyle.single, width: 1, color: nil), range: NSRange(location: r.location + 2, length: r.length - 4))
        })
        
        regexInlineCode.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r = result!.range
            let len: Int = self.lenghOfBeginChar("`", in: str, with: r)
            
            text?._bs_set(color: self.controlTextColor, range: NSRange(location: r.location, length: len))
            text?._bs_set(color: self.controlTextColor, range: NSRange(location: (r.location + r.length) - len, length: len))
            text?._bs_set(color: self.inlineTextColor, range: NSRange(location: r.location + len, length: r.length - 2 * len))
            text?._bs_set(font: self.monospaceFont, range: r)
            text?._bs_set(textBorder: (self.border.copy() as? TextBorder), range: r)
        })

        regexLink.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r = result!.range
            text?._bs_set(color: self.linkTextColor, range: r)
        })
        
        regexLinkRefer.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r = result!.range
            text?._bs_set(color: self.controlTextColor, range: r)
        })
        
        regexList.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r = result!.range
            text?._bs_set(color: self.controlTextColor, range: r)
        })

        regexBlockQuote.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r = result!.range
            text?._bs_set(color: self.controlTextColor, range: r)
        })
        
        regexCodeBlock.enumerateMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), using: { result, flags, stop in
            let r = result!.range
            let firstLineRange = self.regexNotEmptyLine.rangeOfFirstMatch(in: str, options: [], range: r)
            
            let lenStart = (firstLineRange.location != NSNotFound) ? (firstLineRange.location - r.location) : 0
            let lenEnd: Int = self.lenghOfEndWhite(in: str, with: r)
            if lenStart + lenEnd < r.length {
                let codeR = NSRange(location: r.location + lenStart, length: r.length - lenStart - lenEnd)
                text?._bs_set(color: self.codeTextColor, range: codeR)
                text?._bs_set(font: self.monospaceFont, range: codeR)
                let codeBorder = (self.border.copy() as? TextBorder) ?? TextBorder()
                codeBorder.cornerRadius = 3
                codeBorder.strokeWidth = TextUtilities.textCGFloat(fromPixel: 2)
                text?._bs_set(textBlockBorder: codeBorder, range: codeR)
            }
        })
        
        return true
    }
}

/**
 A simple emoticon parser.
 
 Use this parser to map some specified piece of string to image emoticon.
 Example: "Hello :smile:"  ->  "Hello 😀"
 
 It can also be used to extend the "unicode emoticon".
 */
public class TextSimpleEmoticonParser: NSObject, TextParser {
    
    private var regex: NSRegularExpression?
    private var mapper: [String : UIImage]?
    private let lock = NSLock()
    
    /**
     The custom emoticon mapper.
     The key is a specified plain string, such as @":smile:".
     The value is a UIImage which will replace the specified plain string in text.
     */
    @objc public var emoticonMapper: [String : UIImage]? {
        
        get {
            lock.lock()
            let m = self.mapper
            lock.unlock()
            
            return m
        }
        set {
            lock.lock()
            self.mapper = newValue
            
            if let tmpMapper = newValue, !tmpMapper.isEmpty {
                let sortedKeys = tmpMapper.keys.sorted { lhs, rhs in
                    let lLen = lhs.utf16.count
                    let rLen = rhs.utf16.count
                    if lLen != rLen { return lLen > rLen }
                    return lhs < rhs
                }
                let escapedKeys = sortedKeys.map { NSRegularExpression.escapedPattern(for: $0) }
                let pattern = "(" + escapedKeys.joined(separator: "|") + ")"
                regex = try? NSRegularExpression(pattern: pattern, options: [])
            } else {
                regex = nil
            }
            
            lock.unlock()
        }
    }
    
    @objc public override init() {
        super.init()
    }
    
    // correct the selected range during text replacement
    private func _replaceText(in range: NSRange, withLength length: Int, selectedRange: NSRange) -> NSRange {
        var selectedRange = selectedRange
        // no change
        if range.length == length {
            return selectedRange
        }
        // right
        if range.location >= selectedRange.location + selectedRange.length {
            return selectedRange
        }
        // left
        if selectedRange.location >= range.location + range.length {
            selectedRange.location = selectedRange.location + length - range.length
            return selectedRange
        }
        // same
        if NSEqualRanges(range, selectedRange) {
            selectedRange.length = length
            return selectedRange
        }
        // one edge same
        if (range.location == selectedRange.location && range.length < selectedRange.length) || (range.location + range.length == selectedRange.location + selectedRange.length && range.length < selectedRange.length) {
            selectedRange.length = selectedRange.length + length - range.length
            return selectedRange
        }
        
        selectedRange.location = range.location + length
        selectedRange.length = 0
        
        return selectedRange
    }

    @objc public func parseText(_ text: NSMutableAttributedString?, selectedRange range: NSRangePointer?) -> Bool {

        guard let t = text, t.length > 0 else {
            return false
        }

        let tmpMapper: [String : UIImage]?
        let tmpRegex: NSRegularExpression?

        lock.lock()
        tmpMapper = mapper
        tmpRegex = regex
        lock.unlock()

        guard let tMapper = tmpMapper, tMapper.count > 0, let tmpRegex = tmpRegex else {
            return false
        }

        let sourceStr = t.string as NSString
        let matches = tmpRegex.matches(in: sourceStr as String, options: [], range: NSRange(location: 0, length: sourceStr.length))
        if matches.isEmpty {
            return false
        }
        var selectedRange = range != nil ? range!.pointee : NSRange(location: 0, length: 0)
        var cutLength: Int = 0
        var didChange = false
        
        for one in matches {
            let originalRange = one.range
            if originalRange.length == 0 ||
                originalRange.location == NSNotFound ||
                originalRange.location > sourceStr.length ||
                originalRange.length > sourceStr.length - originalRange.location {
                continue
            }
            let subStr = sourceStr.substring(with: originalRange)
            guard let emoticon = tMapper[subStr] else {
                continue
            }
            let targetLocation = originalRange.location - cutLength
            guard targetLocation >= 0,
                  targetLocation <= t.length,
                  originalRange.length <= t.length - targetLocation else {
                continue
            }
            let oneRange = NSRange(location: targetLocation, length: originalRange.length)
            var fontSize: CGFloat = 12 // CoreText default value
            
            if let rawFont = t._bs_attribute(NSAttributedString.Key.font, at: oneRange.location) {
                if let uiFont = rawFont as? UIFont {
                    fontSize = uiFont.pointSize
                } else if CFGetTypeID(rawFont as CFTypeRef) == CTFontGetTypeID() {
                    fontSize = CTFontGetSize(rawFont as! CTFont)
                }
            }
            if fontSize <= 0 {
                fontSize = 12
            }
            let atr: NSMutableAttributedString?
            if Thread.isMainThread {
                let box = MainActor.assumeIsolated {
                    UncheckedMutableAttributedStringBox(
                        NSAttributedString._bs_attachmentString(with: emoticon, fontSize: fontSize)
                    )
                }
                atr = box.value
            } else {
                atr = NSAttributedString._bs_attachmentString(
                    with: emoticon,
                    contentMode: .scaleAspectFit,
                    attachmentSize: CGSize(width: fontSize, height: fontSize),
                    alignTo: UIFont.systemFont(ofSize: fontSize),
                    alignment: .center
                )
            }
            guard let attachmentText = atr, attachmentText.length > 0 else {
                continue
            }
            let backedstring = TextBackedString()
            backedstring.string = subStr
            attachmentText._bs_set(textBackedString: backedstring, range: NSRange(location: 0, length: attachmentText.length))
            t.replaceCharacters(in: oneRange, with: attachmentText.string)
            let insertedRange = NSRange(location: oneRange.location, length: attachmentText.length)
            t._bs_removeDiscontinuousAttributes(in: insertedRange)
            if let anAttributes = attachmentText._bs_attributes {
                t.addAttributes(anAttributes, range: insertedRange)
            }
            selectedRange = _replaceText(in: oneRange, withLength: attachmentText.length, selectedRange: selectedRange)
            cutLength += oneRange.length - attachmentText.length
            didChange = true
        }
        
        if didChange {
            range?.pointee = selectedRange
        }

        return didChange
    }
}
