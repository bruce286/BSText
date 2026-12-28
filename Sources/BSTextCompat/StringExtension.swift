//
//  StringExtension.swift
//  BSText
//
//  Created by BlueSky on 2018/12/11.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import Foundation

extension String {
    
    /// compatibility API -intValue for NSString
    @available(*, deprecated, message: "Use Int(string) instead to avoid polluting String.")
    public var toInt: Int? {
        return Int(self)
    }
    
    /// compatibility API -floatValue for NSString
    @available(*, deprecated, message: "Use Float(string) instead to avoid polluting String.")
    public var toFloat: Float? {
        return Float(self)
    }
    
    /// compatibility API -doubleValue for NSString
    @available(*, deprecated, message: "Use Double(string) instead to avoid polluting String.")
    public var toDouble: Double? {
        return Double(self)
    }
    
    /// Remove the blank characters at both ends of the string
    @available(*, deprecated, renamed: "bs.trimmed()")
    public func trim() -> String {
        return self.trimmingCharacters(in: CharacterSet.whitespaces)
    }
    
    // String's count is equal to String's character.count
    /// compatibility API for NSString
    @available(*, deprecated, renamed: "bs.utf16Length")
    public var length: Int {
        return self.utf16.count
    }
    
    @available(*, deprecated, message: "Use firstIndex(of:) or .bs helpers instead.")
    public func indexOf(_ target: Character) -> Int? {
        #if swift(>=5.0)
        return self.firstIndex(of: target)?.utf16Offset(in: self)
        #else
        return self.firstIndex(of: target)?.encodedOffset
        #endif
    }
    
    @available(*, deprecated, message: "Use String slicing or bs.substring(nsRange:) instead.")
    public func subString(to: Int) -> String {
        #if swift(>=5.0)
        let endIndex = String.Index(utf16Offset: to, in: self)
        #else
        let endIndex = String.Index.init(encodedOffset: to)
        #endif
        let subStr = self[self.startIndex..<endIndex]
        return String(subStr)
    }
    
    @available(*, deprecated, message: "Use String slicing or bs.substring(nsRange:) instead.")
    public func subString(from: Int) -> String {
        #if swift(>=5.0)
        let startIndex = String.Index(utf16Offset: from, in: self)
        #else
        let startIndex = String.Index.init(encodedOffset: from)
        #endif
        let subStr = self[startIndex..<self.endIndex]
        return String(subStr)
    }
    
    @available(*, deprecated, message: "Use String(self[range]) instead.")
    public func subString(range: Range<String.Index>) -> String {
        return String(self[range.lowerBound..<range.upperBound])
    }
    
    @available(*, deprecated, message: "Use String slicing or bs.substring(nsRange:) instead.")
    public func subString(start: Int, end: Int) -> String {
        #if swift(>=5.0)
        let startIndex = String.Index(utf16Offset: start, in: self)
        let endIndex = String.Index(utf16Offset: end, in: self)
        #else
        let startIndex = String.Index.init(encodedOffset: start)
        let endIndex = String.Index.init(encodedOffset: end)
        #endif
        return String(self[startIndex..<endIndex])
    }
    
    @available(*, deprecated, renamed: "bs.substring(nsRange:)")
    public func subString(withNSRange range: NSRange) -> String {
        
        return subString(start: range.location, end: range.location + range.length)
    }
    
    /// NSRange 转化为 Range
    @available(*, deprecated, renamed: "bs.range(from:)")
    public func range(from nsRange: NSRange) -> Range<String.Index>? {
        guard
            let from16 = utf16.index(utf16.startIndex, offsetBy: nsRange.location, limitedBy: utf16.endIndex),
            let to16 = utf16.index(from16, offsetBy: nsRange.length, limitedBy: utf16.endIndex),
            let from = String.Index(from16, within: self),
            let to = String.Index(to16, within: self)
            else { return nil }
        
        return from ..< to
    }
}
