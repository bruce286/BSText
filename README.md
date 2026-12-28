# BSText（The Swift Version of YYText）

[![License MIT](https://img.shields.io/badge/license-MIT-green.svg?style=flat)](https://raw.githubusercontent.com/a1049145827/BSText/master/LICENSE)&nbsp;
[![SPM compatible](https://img.shields.io/badge/SPM-compatible-4BC51D.svg?style=flat)](https://swift.org/package-manager/)&nbsp;
[![CocoaPods](https://img.shields.io/cocoapods/v/BSText.svg?style=flat)](https://cocoapods.org/pods/BSText)&nbsp;
[![Support](https://img.shields.io/badge/support-iOS%2016%2B-blue.svg?style=flat)](https://developer.apple.com/ios/)&nbsp;
[![Swift](https://img.shields.io/badge/Swift-6.0%2B-orange.svg?style=flat)](https://swift.org/)

![鼠奎特](https://github.com/a1049145827/Resources/raw/master/framework/BSText/squirrel.jpg)

Powerful text framework for iOS to display and edit rich text (the prefix 'BS' is come from BlueSky, The BlueSky Studio who created films named "Ice Age", Here is The cute squirrel.).<br/>

# Features

- UILabel and UITextView API compatible
- High performance asynchronous text layout and rendering
- Extended CoreText attributes with more text effects
- Text attachments with UIImage, UIView and CALayer
- Custom highlight text range to allow user interact with
- Text parser support (built in markdown/emoticon parser)
- Text container path and exclusion paths support
- Vertical form layout support (for CJK text)
- Image and attributed text copy/paste support
- Attributed text placeholder support
- Custom keyboard view support
- Undo and redo control
- Attributed text archiver and unarchiver support
- Multi-language and VoiceOver support
- Fully documented

# Architecture (BSText 3.0)

BSText 3.0 is organized into 6 focused modules plus an umbrella compatibility product (`Package.swift` as single source of truth):

| Module | Dependencies | Responsibility |
| --- | --- | --- |
| `BSTextCore` | Zero UIKit (`Foundation`, `CoreText`, `CoreGraphics`, `os`) | Value-type document & attributes (`BSTextDocument` Schema v1), `BSLayoutSnapshot`, paragraph incremental CoreText engine, deterministic byte-LRU cache, telemetry |
| `BSTextRender` | `BSTextCore` | `BSLabel`, `BSViewportTiledRenderer`, `BSBoundedRenderExecutor`, `BSDisplayCommitCoordinator`, `BSDynamicTypeScaler`, `BSAccessibilityContainer`, `BSTextContentCoordinator`, DSL & parsers |
| `BSTextEditor` | `BSTextCore`, `BSTextRender` | `BSTextView` on native `UITextInteraction`, `UIEditMenuInteraction`, `UITextSelectionDisplayInteraction` (iOS 17+), `UIScribbleInteraction`, `keyboardLayoutGuide`, IME-safe incremental parser & coalesced undo |
| `BSTextSwiftUI` | `BSTextCore`, `BSTextRender`, `BSTextEditor` | Second-gen SwiftUI `BSRichText` & `BSRichTextEditor` (avoiding `BSText`/`BSTextEditor` module-name shadowing in `.swiftinterface`), baseline alignment, `@ViewBuilder` `BSTextInlineAttachment` overlay, plus 2.x `BSLabelView` / `BSTextViewWrapper` |
| `BSTextYYImage` | `BSTextRender`, `YYImage` | Optional `YYImage` animated-image adapter |
| `BSTextCompat` | `BSTextCore`, `BSTextRender`, `BSTextEditor` | 2.x `bs_*` compatibility extensions, `BSTextLegacyMigrator`, and deprecated zero-window interaction stubs |
| `BSText` (umbrella) | Exports all core targets | Convenience transition product (`@_exported import`) |

# Text Attributes

### BSText supported attributes

<table>
  <thead>
    <tr>
      <th>Demo</th>
      <th>Attribute Name</th>
      <th>Class</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextAttachment.gif" width="200"></td>
      <td>TextAttachment</td>
      <td>TextAttachment</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextHighlight.gif" width="200"></td>
      <td>TextHighlight</td>
      <td>TextHighlight</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextBinding.gif" width="200"></td>
      <td>TextBinding</td>
      <td>TextBinding</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextShadow.png" width="200"></td>
      <td>TextShadow<br/>TextInnerShadow</td>
      <td>TextShadow</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextBorder.png" width="200"></td>
      <td>TextBorder</td>
      <td>TextBorder</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextBackgroundBorder.png" width="200"></td>
      <td>TextBackgroundBorder</td>
      <td>TextBorder</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextBlockBorder.png" width="200"></td>
      <td>TextBlockBorder</td>
      <td>TextBorder</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Obliqueness.png" width="200"></td>
      <td>TextGlyphTransform</td>
      <td>NSValue(CGAffineTransform)</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Underline.png" width="200"></td>
      <td>TextUnderline</td>
      <td>TextDecoration</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Strikethrough.png" width="200"></td>
      <td>TextStrikethrough</td>
      <td>TextDecoration</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextBackedString.png" width="200"></td>
      <td>TextBackedString</td>
      <td>TextBackedString</td>
    </tr>
  </tbody>
</table>

### CoreText attributes which is supported by BSText

<table>
  <thead>
    <tr>
      <th>Demo</th>
      <th>Attribute Name</th>
      <th>Class</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Font.png" width="200"></td>
      <td> Font </td>
      <td>UIFont(CTFontRef)</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Kern.png" width="200"></td>
      <td> Kern </td>
      <td> NSNumber </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Stroke.png" width="200"></td>
      <td> StrokeWidth </td>
      <td> NSNumber </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/StrokeColor.png" width="200"></td>
      <td> StrokeColor </td>
      <td> CGColorRef </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Shadow.png" width="200"></td>
      <td> Shadow </td>
      <td> NSShadow </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Ligature.png" width="200"></td>
      <td> Ligature </td>
      <td> NSNumber </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/VerticalForms.png" width="200"></td>
      <td> VerticalGlyphForm </td>
      <td> NSNumber(BOOL) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/WriteDirection.png" width="200"></td>
      <td> WritingDirection </td>
      <td> NSArray(NSNumber) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/RunDelegate.png" width="200"></td>
      <td> RunDelegate </td>
      <td> CTRunDelegateRef </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/Alignment.png" width="200"></td>
      <td> TextAlignment </td>
      <td> NSParagraphStyle <br/>(NSTextAlignment) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/LineBreakMode.png" width="200"></td>
      <td> LineBreakMode </td>
      <td> NSParagraphStyle <br/>(NSLineBreakMode) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/LineSpacing.png" width="200"></td>
      <td> LineSpacing </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/ParagraphSpacing.png" width="200"></td>
      <td> ParagraphSpacing <br/> ParagraphSpacingBefore </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/FirstLineHeadIndent.png" width="200"></td>
      <td> FirstLineHeadIndent </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/HeadIndent.png" width="200"></td>
      <td> HeadIndent </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/TailIndent.png" width="200"></td>
      <td> TailIndent </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/MinimumLineHeight.png" width="200"></td>
      <td> MinimumLineHeight </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/MaximumLineHeight.png" width="200"></td>
      <td> MaximumLineHeight </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/LineHeightMultiple.png" width="200"></td>
      <td> LineHeightMultiple </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/BaseWritingDirection.png" width="200"></td>
      <td> BaseWritingDirection </td>
      <td> NSParagraphStyle <br/>(NSWritingDirection) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/Tab.png" width="200"></td>
      <td> DefaultTabInterval <br/> TabStops </td>
      <td> NSParagraphStyle <br/>CGFloat/NSArray(NSTextTab)</td>
    </tr>
  </tbody>
</table>



# Usage

### Basic

```swift
// BSLabel (similar to UILabel)
let label = BSLabel()
label.frame = ...
label.font = ...
label.textColor = ...
label.textAlignment = ...
label.lineBreakMode = ...
label.numberOfLines = ...
label.text = ...
    
// BSTextView (similar to UITextView)
let textView = BSTextView()
textView.frame = ...
textView.font = ...
textView.textColor = ...
textView.dataDetectorTypes = ...
textView.placeholderText = ...
textView.placeholderTextColor = ...
textView.delegate = ...
```

### Attributed text

```swift
// 1. Create an attributed string.
let text = NSMutableAttributedString(string: "Some Text, blabla...")
    
// 2. Set attributes to text, you can use almost all CoreText attributes.
text.bs_font = UIFont.boldSystemFont(ofSize:30)
text.bs_color = UIColor.blue
text.bs_set(color: UIColor.red, range: NSRange(location: 0, length: 4))
text.bs_lineSpacing = 10
    
// 3. Set to BSLabel or BSTextView.
let label = BSLabel()
label.frame = CGRect(x: 15, y: 100, width: 200, height: 80)
label.attributedText = text
    
let textView = BSTextView()
textView.frame = CGRect(x: 15, y: 200, width: 200, height: 80)
textView.attributedText = text
```

### Text highlight

You can use some convenience methods to set text highlight:

```swift
text.bs_set(textHighlightRange: range,
            color: UIColor.blue,
            backgroundColor: UIColor.gray) { (view, text, range, rect) in
    print("tap text range:...")
}
```

Or set the text highlight with your custom config:

```swift
// 1. Create a 'highlight' attribute for text.
let border = TextBorder.border(with: UIColor.gray, cornerRadius: 3)

let highlight = TextHighlight()
highlight.color = .white
highlight.backgroundBorder = border
highlight.tapAction = { (containerView, text, range, rect) in
    print("tap text range:...")
    // you can also set the action handler to BSLabel or BSTextView.
}

// 2. Add 'highlight' attribute to a range of text.
let attributedText = NSMutableAttributedString(string: " ")
attributedText.bs_set(textHighlight: highlight, range: highlightRange)

// 3. Set text to label or text view.
let label = BSLabel()
label.attributedText = attributedText

let textView = BSTextView()
textView.delegate = self
textView.attributedText = ...

// 4. Receive user interactive action.
label.highlightTapAction = { (containerView, text, range, rect) in
    print("tap text range:...")
};
label.highlightLongPressAction = { (containerView, text, range, rect) in
    print("tap text range:...")
};

// MARK: - TextViewDelegate
func textView(_ textView: BSTextView, didTap highlight: TextHighlight, in characterRange: NSRange, rect: CGRect) {
    print("tap text range:...")
}
func textView(_ textView: BSTextView, didLongPress highlight: TextHighlight, in characterRange: NSRange, rect: CGRect) {
    print("tap text range:...")
}
```

### Text attachments

```swift
let text = NSMutableAttributedString()
let font = UIFont.systemFont(ofSize: 16)

// UIImage attachment
let image = UIImage.init(named: "dribbble64_imageio")
guard let attachment = NSMutableAttributedString.bs_attachmentString(with: image, contentMode: .center, attachmentSize: image?.size ?? .zero, alignTo: font, alignment: .center) else {
    return
}
text.append(attachment)

// UIView attachment
let switcher = UISwitch()
switcher.sizeToFit()
guard let attachment1 = NSMutableAttributedString.bs_attachmentString(with: switcher, contentMode: .center, attachmentSize: switcher.frame.size, alignTo: font, alignment: .center) else {
    return
}
text.append(attachment1)

// CALayer attachment
let layer = CAShapeLayer()
layer.path = ...
guard let attachment2 = NSMutableAttributedString.bs_attachmentString(with: layer, contentMode: .center, attachmentSize: layer.frame.size, alignTo: font, alignment: .center) else {
    return
}
text.append(attachment2)
```

### Text layout calculation

```swift
let text = NSAttributedString()
let size = CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude)
let container = TextContainer()
container.size = size
guard let layout = TextLayout(container: container, text: text) else {
    return
}

// get text bounding
layout.textBoundingRect // get bounding rect
layout.textBoundingSize // get bounding size

// query text layout
layout.lineIndex(for: CGPoint(x: 10, y: 10))
layout.closestLineIndex(for: CGPoint(x: 10, y: 10))
layout.closestPosition(to: CGPoint(x: 10, y: 10))
layout.textRange(at: CGPoint(x: 10, y: 10))
layout.rect(for: TextRange(range: NSRange(location: 10, length: 2)))
layout.selectionRects(for: TextRange(range: NSRange(location: 10, length: 2)))

// text layout display
let label = BSLabel()
label.frame = CGRect(x: 0, y: 0, width: layout.textBoundingSize.width, height: layout.textBoundingSize.height)
label.textLayout = layout;
```

### Adjust text line position

```swift
// Convenience methods:
// 1. Create a text line position modifier, implements `TextLinePositionModifier` protocol.
// 2. Set it to label or text view.
	
let modifier = TextLinePositionSimpleModifier()
modifier.fixedLineHeight = 24
	
let label = BSLabel()
label.linePositionModifier = modifier
	
// Fully control
let modifier = TextLinePositionSimpleModifier()
modifier.fixedLineHeight = 24
	
let container = TextContainer()
container.size = CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude)
container.linePositionModifier = modifier
	
guard let layout = TextLayout(container: container, text: text) else {
    return
}
let label = BSLabel()
label.frame.size = layout.textBoundingSize
label.textLayout = layout
```

### Asynchronous layout and rendering

```swift
// If you have performance issues,
// you may enable the asynchronous display mode.
let label = BSLabel()
label.displaysAsynchronously = true

// If you want to get the highest performance, you should do 
// text layout with `TextLayout` class in background thread.
let label = BSLabel()
label.displaysAsynchronously = true
label.ignoreCommonProperties = true
    
DispatchQueue.global().async {
    // Create attributed string.
    let text = NSMutableAttributedString(string: "Some Text")
    text.bs_font = UIFont.systemFont(ofSize: 16)
    text.bs_color = UIColor.gray
    text.bs_set(color: .red, range: NSRange(location: 0, length: 4))

    // Create text container
    let container = TextContainer()
    container.size = CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude);
    container.maximumNumberOfRows = 0;

    // Generate a text layout.
    let layout = TextLayout(container: container, text: text)

    DispatchQueue.main.async {
        label.frame = CGRect(x: 0, y: 0, width: layout.textBoundingSize.width, height: layout.textBoundingSize.height)
        label.textLayout = layout;
    }
}
```

### Text container control

```swift
let label = BSLabel()
label.textContainerPath = UIBezierPath(...)
label.exclusionPaths = [UIBezierPath(), ...]
label.textContainerInset = UIEdgeInsets(...)
label.verticalForm = true/false
    
let textView = BSTextView()
textView.exclusionPaths = [UIBezierPath(), ...]
textView.textContainerInset = UIEdgeInsets(...)
textView.verticalForm = true/false

```

### Text parser

```swift
// 1. Create a text parser
let simpleEmoticonParser = TextSimpleEmoticonParser()
var mapper = [String: UIImage]()
mapper[":smile:"] = UIImage.init(named: "smile.png")
mapper[":cool:"] = UIImage.init(named: "cool.png")
mapper[":cry:"] = UIImage.init(named: "cry.png")
mapper[":wink:"] = UIImage.init(named: "wink.png")
simpleEmoticonParser.emoticonMapper = mapper;

let markdownParser = TextSimpleMarkdownParser()
markdownParser.setColorWithDarkTheme()

let parser = MyCustomParser() // custom parser

// 2. Attach parser to label or text view
let label = BSLabel()
label.textParser = parser

let textView = BSTextView()
textView.textParser = parser

```

### Debug

```swift
// Set a shared debug option to show text layout result.
let debugOption = TextDebugOption()
debugOption.baselineColor = .red
debugOption.ctFrameBorderColor = .red
debugOption.ctLineFillColor = UIColor(red: 0, green: 0.463, blue: 1, alpha: 0.18)
debugOption.cgGlyphBorderColor = UIColor(red: 1, green: 0.524, blue: 0, alpha: 0.2)
TextDebugOption.setSharedDebugOption(debugOption)

```

### More examples

See `Demo/BSTextDemo.xcodeproj` for more examples:

<img src="https://raw.github.com/a1049145827/BSText/master/Demo/DemoSnapshot/text_path.gif" width="320">
<img src="https://raw.github.com/a1049145827/BSText/master/Demo/DemoSnapshot/text_markdown.gif" width="320">
<img src="https://raw.github.com/a1049145827/BSText/master/Demo/DemoSnapshot/text_vertical.gif" width="320">
<img src="https://raw.github.com/a1049145827/BSText/master/Demo/DemoSnapshot/text_paste.gif" width="320">

# Modern Swift API (`.bs` Namespace & `@BSTextBuilder` DSL)

BSText provides a Kingfisher-style `.bs` namespace and single-buffer `@BSTextBuilder` DSL alongside the classic `bs_*` APIs:

```swift
let text = BSAttributedText {
    BSTextAttachment.badge("VIP", fill: .systemBlue, cornerRadius: 4, textColor: .white)
    " "
    BSTextAttachment.symbol("sparkles", font: .systemFont(ofSize: 15), color: .systemOrange)
    " Hello "
    "@alice".bs
        .color(.systemBlue)
        .onTap(backgroundColor: UIColor.systemBlue.withAlphaComponent(0.12)) { ctx in
            print("Tapped: \(ctx.substring)")
        }
}
.font(.systemFont(ofSize: 15))
.lineSpacing(6)
.build()

label.bs.setExpandable(.expandable(lines: 3, more: "More", less: "Less"), text: text)
label.bs.applyParser(BSTextEntityParser(options: .social))
```

### SwiftUI v2 (`BSTextSwiftUI`) & `BSTextDocument`

```swift
import BSTextCore
import BSTextSwiftUI

// Pure value-type document (Codable, Sendable)
let document = BSTextDocument(
    plainText: "Hello BSText 3.0",
    runs: [
        BSTextDocumentRun(
            range: BSTextUTF16Range(location: 6, length: 10),
            attributes: BSTextAttributes(
                foregroundColor: BSColorValue(light: .init(r: 0.1, g: 0.45, b: 0.91, a: 1.0))
            )
        )
    ]
)

// Native SwiftUI BSRichText with baseline alignment & @ViewBuilder inline attachment
HStack(alignment: .firstTextBaseline) {
    Text("Label:")
    BSRichText {
        "BSText 3.0 "
        BSTextInlineAttachment(id: "badge", size: CGSize(width: 44, height: 20), baselineOffset: -4) {
            Text("NEW")
                .font(.caption2.bold())
                .padding(.horizontal, 6)
                .background(Color.accentColor.opacity(0.15), in: Capsule())
        }
    }
    .accessibilityMode(.automatic)
    .enableLinkCustomRotor(true)
}

// Native SwiftUI BSRichTextEditor with FocusState & document binding
BSRichTextEditor(document: $document, placeholder: "Type here...")
    .scrollDisabled(true)
    .keyboardAvoidanceMode(.layoutGuide)
    .undoCoalesceInterval(0.45)
```

*Legacy `BSLabelView` and `BSTextViewWrapper` remain available for smooth migration.*

### Custom Image Loader (Kingfisher / SDWebImage / YYImage)

BSText Core has **zero third-party dependencies** and uses ImageIO by default for static and animated images (GIF/APNG/WebP). Plug in any image library by conforming to `BSTextImageLoader`:

```swift
final class KingfisherBSTextLoader: BSTextImageLoader {
    func decodeImage(data: Data, scale: CGFloat) -> BSTextLoadedImage? {
        BSTextDefaultImageLoader.shared.decodeImage(data: data, scale: scale)
    }
    func loadImage(from url: URL, scale: CGFloat, completion: @escaping (Result<BSTextLoadedImage, Error>) -> Void) -> BSTextImageLoadCancellable? {
        // Delegate to KingfisherManager.shared.retrieveImage(with: url) { ... }
        return nil
    }
}

BSTextImagePipeline.shared.loader = KingfisherBSTextLoader()
```

# Installation

### Swift Package Manager

Add `https://github.com/a1049145827/BSText.git` in Xcode or `Package.swift`, and select any needed library product:
- `BSTextCore` — zero-UIKit value model, `BSTextDocument`, and paragraph incremental layout engine
- `BSTextRender` — `BSLabel`, tiled rendering engine, Dynamic Type, accessibility container, DSL & parsers
- `BSTextEditor` — modern native `BSTextView` editor stack
- `BSTextSwiftUI` — native `BSRichText` & `BSRichTextEditor` SwiftUI components (plus `BSLabelView` / `BSTextViewWrapper`)
- `BSTextYYImage` — optional `YYImage` animated-image adapter
- `BSTextCompat` — 2.x compatibility APIs & `BSTextLegacyMigrator`
- `BSText` — umbrella product re-exporting all core modules

### CocoaPods

```ruby
platform :ios, '16.0'
use_frameworks!

target 'MyApp' do
  pod 'BSText'            # Core + Render + Editor + Compat (zero external dependencies)
  # pod 'BSText/SwiftUI'  # Optional SwiftUI components
  # pod 'BSText/YYImage'  # Optional YYImage animated-image adapter
end
```

### XCFramework Build

```bash
./Scripts/build-xcframeworks.sh --smoke   # Verify Library Evolution build
./Scripts/build-xcframeworks.sh           # Produce XCFrameworks + .sha256
```

### Migration Guide (2.x → 3.0)

| 2.x | 3.0 | Notes |
| --- | --- | --- |
| `iOS 13.0+` / `Swift 5.9+` | `iOS 16.0+` / `Swift 6.0+` | Full Swift 6 language mode with zero unauthorized `@unchecked Sendable` or `nonisolated(unsafe)`. |
| Monolithic `BSText` target | 6 focused targets + `BSText` umbrella | Depend on `BSTextCore` / `BSTextRender` / `BSTextEditor` / `BSTextSwiftUI` as needed. |
| `TextEffectWindow` / `TextMagnifier` / `TextKeyboardManager` | Native `UITextInteraction`, `UITextSelectionDisplayInteraction` (iOS 17+), `UIView.keyboardLayoutGuide` | Deprecated zero-window migration stubs live in `BSTextCompat`. |
| `UIMenuController` | `UIEditMenuInteraction` | Legacy menu APIs removed. |
| `BSLabelView` / `BSTextViewWrapper` | `BSRichText` / `BSRichTextEditor` | Native `@Environment`, baseline alignment, `@ViewBuilder` inline attachments & focus sync (no module-name shadowing with `BSText`/`BSTextEditor`). |
| `textParser` (full-document parse) | `incrementalParser` (`BSTextIncrementalParser`) | Freezes during IME composition; parses only dirty paragraph slices on commit. |
| `TextArchiver` / `TextUnarchiver` | `BSTextDocument` (`Codable`) + `BSTextLegacyMigrator` | Pure value-type JSON format; also used by `UIPasteboard.UTTypeBSTextDocument`. |
| `prefersSegmentedAccessibility` | `accessibilityMode` (`.automatic` / `.singleElement` / `.segmented`) | Automatic virtual element tree + `.link` / `Attachments` `UIAccessibilityCustomRotor`. |

### Requirements

`iOS 16.0+`, `Swift 6.0+`, `Xcode 16+`.

# License

BSText is released under the MIT license. See LICENSE file for details.

## <br/><br/>

# 中文介绍

功能强大的 iOS 富文本编辑与显示框架。<br/>
(该项目是 [YYText](https://github.com/ibireme/YYText) 的 Swift 版本，项目的前缀 'BS' 来自于 BlueSky，就是创作了《冰河世纪》系列电影的 BlueSky 工作室)

# 特性

- API 兼容 UILabel 和 UITextView
- 支持高性能的异步排版和渲染
- 扩展了 CoreText 的属性以支持更多文字效果
- 支持 UIImage、UIView、CALayer 作为图文混排元素
- 支持添加自定义样式的、可点击的文本高亮范围
- 支持自定义文本解析 (内置简单的 Markdown/表情解析)
- 支持文本容器路径、内部留空路径的控制
- 支持文字竖排版，可用于编辑和显示中日韩文本
- 支持图片和富文本的复制粘贴
- 文本编辑时，支持富文本占位符
- 支持自定义键盘视图
- 撤销和重做次数的控制
- 富文本的序列化与反序列化支持
- 支持多语言，支持 VoiceOver
- 全部代码都有文档注释

# 架构（BSText 3.0）

BSText 3.0 以 `Package.swift` 为单一事实源，拆分为 6 个独立职责模块与 1 个伞状过渡产品：

| 模块 | 依赖 | 核心职责 |
| --- | --- | --- |
| `BSTextCore` | 零 UIKit（仅 `Foundation`、`CoreText`、`CoreGraphics`、`os`） | 纯值类型模型与 `BSTextDocument` Schema v1、不可变 `BSLayoutSnapshot`、段落增量 CoreText 排版引擎、确定性字节 LRU 缓存与遥测 |
| `BSTextRender` | `BSTextCore` | `BSLabel`、`BSViewportTiledRenderer` 条带瓦片引擎、`BSBoundedRenderExecutor`、`BSDisplayCommitCoordinator`、`BSDynamicTypeScaler`、`BSAccessibilityContainer`、`BSTextContentCoordinator`、DSL 与解析器 |
| `BSTextEditor` | `BSTextCore`, `BSTextRender` | 原生 `UITextInteraction`、`UIEditMenuInteraction`、iOS 17+ `UITextSelectionDisplayInteraction`、`UIScribbleInteraction`、`keyboardLayoutGuide`、IME 安全增量解析与停顿合并撤销栈 |
| `BSTextSwiftUI` | `BSTextCore`, `BSTextRender`, `BSTextEditor` | 二代 SwiftUI `BSRichText`、`BSRichTextEditor`（避免与 `BSText` / `BSTextEditor` 模块名在 `.swiftinterface` 发生遮蔽）、基线对齐、`@ViewBuilder` `BSTextInlineAttachment` Overlay，兼容 `BSLabelView`/`BSTextViewWrapper` |
| `BSTextYYImage` | `BSTextRender`, `YYImage` | 可选 `YYImage` 动图适配器 |
| `BSTextCompat` | `BSTextCore`, `BSTextRender`, `BSTextEditor` | 2.x `bs_*` 兼容扩展、`BSTextLegacyMigrator` 迁移桥与零窗口弃用交互 stub |
| `BSText`（伞状模块） | 聚合导出以上核心模块 | 便于 2.x 平滑升级的 `@_exported import` 入口 |

# 文本属性

### BSText 原生支持的属性

<table>
  <thead>
    <tr>
      <th>Demo</th>
      <th>Attribute Name</th>
      <th>Class</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextAttachment.gif" width="200"></td>
      <td>TextAttachment</td>
      <td>TextAttachment</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextHighlight.gif" width="200"></td>
      <td>TextHighlight</td>
      <td>TextHighlight</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextBinding.gif" width="200"></td>
      <td>TextBinding</td>
      <td>TextBinding</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextShadow.png" width="200"></td>
      <td>TextShadow<br/>TextInnerShadow</td>
      <td>TextShadow</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextBorder.png" width="200"></td>
      <td>TextBorder</td>
      <td>TextBorder</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextBackgroundBorder.png" width="200"></td>
      <td>TextBackgroundBorder</td>
      <td>TextBorder</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextBlockBorder.png" width="200"></td>
      <td>TextBlockBorder</td>
      <td>TextBorder</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Obliqueness.png" width="200"></td>
      <td>TextGlyphTransform</td>
      <td> NSValue(CGAffineTransform)</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Underline.png" width="200"></td>
      <td>TextUnderline</td>
      <td>TextDecoration</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Strikethrough.png" width="200"></td>
      <td>TextStrikethrough</td>
      <td>TextDecoration</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/YYText Extended/TextBackedString.png" width="200"></td>
      <td>TextBackedString</td>
      <td>TextBackedString</td>
    </tr>
  </tbody>
</table>



### BSText 支持的 CoreText 属性

<table>
  <thead>
    <tr>
      <th>Demo</th>
      <th>Attribute Name</th>
      <th>Class</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Font.png" width="200"></td>
      <td> Font </td>
      <td>UIFont(CTFontRef)</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Kern.png" width="200"></td>
      <td> Kern </td>
      <td>NSNumber</td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Stroke.png" width="200"></td>
      <td> StrokeWidth </td>
      <td> NSNumber </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/StrokeColor.png" width="200"></td>
      <td> StrokeColor </td>
      <td> CGColorRef </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Shadow.png" width="200"></td>
      <td> Shadow </td>
      <td> NSShadow </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Ligature.png" width="200"></td>
      <td> Ligature </td>
      <td> NSNumber </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/VerticalForms.png" width="200"></td>
      <td> VerticalGlyphForm </td>
      <td> NSNumber(BOOL) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/WriteDirection.png" width="200"></td>
      <td> WritingDirection </td>
      <td> NSArray(NSNumber) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/RunDelegate.png" width="200"></td>
      <td> RunDelegate </td>
      <td> CTRunDelegateRef </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/Alignment.png" width="200"></td>
      <td> TextAlignment </td>
      <td> NSParagraphStyle <br/>(NSTextAlignment) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/LineBreakMode.png" width="200"></td>
      <td> LineBreakMode </td>
      <td> NSParagraphStyle <br/>(NSLineBreakMode) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/LineSpacing.png" width="200"></td>
      <td> LineSpacing </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/ParagraphSpacing.png" width="200"></td>
      <td> ParagraphSpacing <br/> ParagraphSpacingBefore </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/FirstLineHeadIndent.png" width="200"></td>
      <td> FirstLineHeadIndent </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/HeadIndent.png" width="200"></td>
      <td> HeadIndent </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/TailIndent.png" width="200"></td>
      <td> TailIndent </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/MinimumLineHeight.png" width="200"></td>
      <td> MinimumLineHeight </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/MaximumLineHeight.png" width="200"></td>
      <td> MaximumLineHeight </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/LineHeightMultiple.png" width="200"></td>
      <td> LineHeightMultiple </td>
      <td> NSParagraphStyle <br/>(CGFloat) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/BaseWritingDirection.png" width="200"></td>
      <td> BaseWritingDirection </td>
      <td> NSParagraphStyle <br/>(NSWritingDirection) </td>
    </tr>
    <tr>
      <td><img src="https://raw.github.com/a1049145827/BSText/master/Attributes/CoreText and TextKit/Paragraph/Tab.png" width="200"></td>
      <td> DefaultTabInterval <br/> TabStops </td>
      <td> NSParagraphStyle <br/>CGFloat/NSArray(NSTextTab)</td>
    </tr>
  </tbody>
</table>



# 用法

### 基本用法

```swift
// BSLabel (和 UILabel 用法一致)
let label = BSLabel()
label.frame = ...
label.font = ...
label.textColor = ...
label.textAlignment = ...
label.lineBreakMode = ...
label.numberOfLines = ...
label.text = ...
    
// BSTextView (和 UITextView 用法一致)
let textView = BSTextView()
textView.frame = ...
textView.font = ...
textView.textColor = ...
textView.dataDetectorTypes = ...
textView.placeholderText = ...
textView.placeholderTextColor = ...
textView.delegate = ...

```

### 属性文本

```swift
// 1. 创建一个属性文本
let text = NSMutableAttributedString(string: "Some Text, blabla...")
    
// 2. 为文本设置属性
text.bs_font = UIFont.boldSystemFont(ofSize:30)
text.bs_color = UIColor.blue
text.bs_set(color: UIColor.red, range: NSRange(location: 0, length: 4))
text.bs_lineSpacing = 10
    
// 3. 赋值到 BSLabel 或 BSTextView
let label = BSLabel()
label.frame = CGRect(x: 15, y: 100, width: 200, height: 80)
label.attributedText = text
    
let textView = BSTextView()
textView.frame = CGRect(x: 15, y: 200, width: 200, height: 80)
textView.attributedText = text

```

### 文本高亮

你可以用一些已经封装好的简便方法来设置文本高亮：

```swift
text.bs_set(textHighlightRange: range,
            color: UIColor.blue,
            backgroundColor: UIColor.gray) { (view, text, range, rect) in
    print("tap text range:...")
}

```

或者用更复杂的办法来调节文本高亮的细节：

```swift
// 1. 创建一个"高亮"属性，当用户点击了高亮区域的文本时，"高亮"属性会替换掉原本的属性
let border = TextBorder.border(with: UIColor.gray, cornerRadius: 3)

let highlight = TextHighlight()
highlight.color = .white
highlight.backgroundBorder = border
highlight.tapAction = { (containerView, text, range, rect) in
    print("tap text range:...")
    // 你也可以把事件回调放到 BSLabel 和 BSTextView 来处理。
}

// 2. 把"高亮"属性设置到某个文本范围
let attributedText = NSMutableAttributedString(string: " ")
attributedText.bs_set(textHighlight: highlight, range: highlightRange)
    
// 3. 把属性文本设置到 BSLabel 或 BSTextView
let label = BSLabel()
label.attributedText = attributedText

let textView = BSTextView()
textView.delegate = self
textView.attributedText = ...
    
// 4. 接受事件回调
label.highlightTapAction = { (containerView, text, range, rect) in
    print("tap text range:...")
};
label.highlightLongPressAction = { (containerView, text, range, rect) in
    print("tap text range:...")
};

// MARK: - TextViewDelegate
func textView(_ textView: BSTextView, didTap highlight: TextHighlight, in characterRange: NSRange, rect: CGRect) {
    print("tap text range:...")
}
func textView(_ textView: BSTextView, didLongPress highlight: TextHighlight, in characterRange: NSRange, rect: CGRect) {
    print("tap text range:...")
}

```

### 图文混排

```swift
let text = NSMutableAttributedString()
let font = UIFont.systemFont(ofSize: 16)
	
// 嵌入 UIImage
let image = UIImage.init(named: "dribbble64_imageio")
guard let attachment = NSMutableAttributedString.bs_attachmentString(with: image, contentMode: .center, attachmentSize: image?.size ?? .zero, alignTo: font, alignment: .center) else {
    return
}
text.append(attachment)
	
// 嵌入 UIView
let switcher = UISwitch()
switcher.sizeToFit()
guard let attachment1 = NSMutableAttributedString.bs_attachmentString(with: switcher, contentMode: .center, attachmentSize: switcher.frame.size, alignTo: font, alignment: .center) else {
    return
}
text.append(attachment1)
	
// 嵌入 CALayer
let layer = CAShapeLayer()
layer.path = ...
guard let attachment2 = NSMutableAttributedString.bs_attachmentString(with: layer, contentMode: .center, attachmentSize: layer.frame.size, alignTo: font, alignment: .center) else {
    return
}
text.append(attachment2)

```

### 文本布局计算

```swift
let text = NSAttributedString()
let size = CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude)
let container = TextContainer()
container.size = size
guard let layout = TextLayout(container: container, text: text) else {
    return
}
	
// 获取文本显示位置和大小
layout.textBoundingRect // get bounding rect
layout.textBoundingSize // get bounding size
	
 // 查询文本排版结果
layout.lineIndex(for: CGPoint(x: 10, y: 10))
layout.closestLineIndex(for: CGPoint(x: 10, y: 10))
layout.closestPosition(to: CGPoint(x: 10, y: 10))
layout.textRange(at: CGPoint(x: 10, y: 10))
layout.rect(for: TextRange(range: NSRange(location: 10, length: 2)))
layout.selectionRects(for: TextRange(range: NSRange(location: 10, length: 2)))
	
// 显示文本排版结果
let label = BSLabel()
label.frame = CGRect(x: 0, y: 0, width: layout.textBoundingSize.width, height: layout.textBoundingSize.height)
label.textLayout = layout;

```

### 文本行位置调整

```swift
// 由于中文、英文、Emoji 等字体高度不一致，或者富文本中出现了不同字号的字体，
// 可能会造成每行文字的高度不一致。这里可以添加一个修改器来实现固定行高，或者自定义文本行位置。
  
// 简单的方法:
// 1. 创建一个文本行位置修改类，实现 `TextLinePositionModifier` 协议。
// 2. 设置到 Label 或 TextView。

let modifier = TextLinePositionSimpleModifier()
modifier.fixedLineHeight = 24
  
let label = BSLabel()
label.linePositionModifier = modifier

// 完全控制:
let modifier = TextLinePositionSimpleModifier()
modifier.fixedLineHeight = 24
  
let container = TextContainer()
container.size = CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude)
container.linePositionModifier = modifier
  
guard let layout = TextLayout(container: container, text: text) else {
    return
}
let label = BSLabel()
label.frame.size = layout.textBoundingSize
label.textLayout = layout

```

### 异步排版和渲染

```swift  
// 如果你在显示字符串时有性能问题，可以这样开启异步模式：
let label = BSLabel()
label.displaysAsynchronously = true
    
// 如果需要获得最高的性能，你可以在后台线程用 `TextLayout` 进行预排版： 
let label = BSLabel()
label.displaysAsynchronously = true // 开启异步绘制
label.ignoreCommonProperties = true // 忽略除了 textLayout 之外的其他属性

DispatchQueue.global().async {
    // 创建属性字符串
    let text = NSMutableAttributedString(string: "Some Text")
    text.bs_font = UIFont.systemFont(ofSize: 16)
    text.bs_color = UIColor.gray
    text.bs_set(color: .red, range: NSRange(location: 0, length: 4))

    // 创建文本容器
    let container = TextContainer()
    container.size = CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude);
    container.maximumNumberOfRows = 0;

    // 生成排版结果
    let layout = TextLayout(container: container, text: text)

    DispatchQueue.main.async {
        label.frame = CGRect(x: 0, y: 0, width: layout.textBoundingSize.width, height: layout.textBoundingSize.height)
        label.textLayout = layout;
    }
}

```

### 文本容器控制

```swift
let label = BSLabel()
label.textContainerPath = UIBezierPath(...)
label.exclusionPaths = [UIBezierPath(), ...]
label.textContainerInset = UIEdgeInsets(...)
label.verticalForm = true/false
    
let textView = BSTextView()
textView.exclusionPaths = [UIBezierPath(), ...]
textView.textContainerInset = UIEdgeInsets(...)
textView.verticalForm = true/false

```

### 文本解析

```swift
// 1. 创建一个解析器
	
// 内置简单的表情解析
let simpleEmoticonParser = TextSimpleEmoticonParser()
var mapper = [String: UIImage]()
mapper[":smile:"] = UIImage.init(named: "smile.png")
mapper[":cool:"] = UIImage.init(named: "cool.png")
mapper[":cry:"] = UIImage.init(named: "cry.png")
mapper[":wink:"] = UIImage.init(named: "wink.png")
simpleEmoticonParser.emoticonMapper = mapper;
	
// 内置简单的 markdown 解析
let markdownParser = TextSimpleMarkdownParser()
markdownParser.setColorWithDarkTheme()
    
// 实现 `TextParser` 协议的自定义解析器
let parser = MyCustomParser()
    
// 2. 把解析器添加到 BSLabel 或 BSTextView
let label = BSLabel()
label.textParser = parser

let textView = BSTextView()
textView.textParser = parser

```

### Debug

```swift
// 设置一个全局的 debug option 来显示排版结果。
let debugOption = TextDebugOption()
debugOption.baselineColor = .red
debugOption.ctFrameBorderColor = .red
debugOption.ctLineFillColor = UIColor(red: 0, green: 0.463, blue: 1, alpha: 0.18)
debugOption.cgGlyphBorderColor = UIColor(red: 1, green: 0.524, blue: 0, alpha: 0.2)
TextDebugOption.setSharedDebugOption(debugOption)

```

### 更多示例

查看演示工程 `Demo/BSTextDemo.xcodeproj`:

<img src="https://raw.github.com/a1049145827/BSText/master/Demo/DemoSnapshot/text_path.gif" width="320">
<img src="https://raw.github.com/a1049145827/BSText/master/Demo/DemoSnapshot/text_markdown.gif" width="320">
<br/> <br/>
<img src="https://raw.github.com/a1049145827/BSText/master/Demo/DemoSnapshot/text_vertical.gif" width="320">
<img src="https://raw.github.com/a1049145827/BSText/master/Demo/DemoSnapshot/text_paste.gif" width="320">

# 安装

### Swift Package Manager

在 Xcode 或 `Package.swift` 中添加 `https://github.com/a1049145827/BSText.git`，按需引入：
- `BSTextCore`：零 UIKit 纯值模型、`BSTextDocument` 与段落增量排版内核
- `BSTextRender`：`BSLabel`、视口瓦片引擎、Dynamic Type、无障碍容器、DSL 与解析器
- `BSTextEditor`：基于原生 UIKit 交互底座的 `BSTextView` 编辑器
- `BSTextSwiftUI`：二代 SwiftUI `BSRichText` / `BSRichTextEditor`（兼容 `BSLabelView`、`BSTextViewWrapper`）
- `BSTextYYImage`：可选 `YYImage` 动图适配器
- `BSTextCompat`：2.x 兼容 API 与 `BSTextLegacyMigrator`
- `BSText`：聚合导出以上核心模块的伞状产品

### CocoaPods

```ruby
platform :ios, '16.0'
use_frameworks!

target 'MyApp' do
  pod 'BSText'            # Core + Render + Editor + Compat（零第三方强依赖）
  # pod 'BSText/SwiftUI'  # 可选 SwiftUI 组件
  # pod 'BSText/YYImage'  # 可选 YYImage 动图适配器
end
```

### 构建 XCFramework

```bash
./Scripts/build-xcframeworks.sh --smoke   # 验证 Library Evolution 构建
./Scripts/build-xcframeworks.sh           # 生成全量 XCFramework 与 .sha256
```

### 从 2.x 升级至 3.0

| 2.x | 3.0 推荐写法 | 说明 |
| --- | --- | --- |
| `iOS 13.0+` / `Swift 5.9+` | `iOS 16.0+` / `Swift 6.0+` | 全库开启 Swift 6 严格并发模式，零未授权 `@unchecked Sendable` 与 `nonisolated(unsafe)`。 |
| 单体 `BSText` Target | 6 模块拆分 + `BSText` 伞状产品 | 可按需只依赖 `BSTextCore` / `BSTextRender` / `BSTextEditor` / `BSTextSwiftUI`。 |
| `TextEffectWindow` / `TextMagnifier` / `TextKeyboardManager` | 原生 `UITextInteraction`、`UITextSelectionDisplayInteraction`（iOS 17+）、`UIView.keyboardLayoutGuide` | `BSTextCompat` 提供零窗口弃用迁移 stub。 |
| `UIMenuController` | `UIEditMenuInteraction` | 已彻底移除旧菜单分支。 |
| `BSLabelView` / `BSTextViewWrapper` | `BSRichText` / `BSRichTextEditor` | 接入 `@Environment`、基线对齐、`@ViewBuilder` 内联附件与焦点同步（避免遮蔽 `BSText` / `BSTextEditor` 模块名）。 |
| 全量 `textParser` | `incrementalParser`（`BSTextIncrementalParser`） | IME 组合期冻结，提交期仅增量解析脏段落切片。 |
| `TextArchiver` / `TextUnarchiver` | `BSTextDocument`（`Codable`）+ `BSTextLegacyMigrator` | 纯值类型 JSON 格式，剪贴板同步支持 `UIPasteboard.UTTypeBSTextDocument`。 |
| `prefersSegmentedAccessibility` | `accessibilityMode`（`.automatic` / `.singleElement` / `.segmented`） | 含高亮/附件时自动启用虚拟元素树与 `.link` / `Attachments` 转子。 |

# 系统要求

该项目最低支持 `iOS 16.0+`、`Swift 6.0+` 与 `Xcode 16+`。

# 已知问题

- 与 YYText 一样，BSText 并不能支持所有 CoreText/TextKit 的属性，比如 NSBackgroundColor、NSStrikethrough、NSUnderline、NSAttachment、NSLink 等，但 BSText 中基本都有对应属性作为替代。详情见上方表格。
- BSTextView 未实现局部刷新，所以在输入和编辑大量的文本（比如超过大概五千个汉字、或大概一万个英文字符）时会出现较明显的卡顿现象。
- 竖排版时，添加 exclusionPaths 在少数情况下可能会导致文本显示空白。
- 当添加了非矩形的 textContainerPath，并且有嵌入大于文本排版方向宽度的 RunDelegate 时，RunDelegate 之后的文字会无法显示。这是 CoreText 的 Bug（或者说是 Feature）。

# 许可证

BSText 使用 MIT 许可证，详情见 LICENSE 文件。





