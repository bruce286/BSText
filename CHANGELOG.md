# Changelog

## 2.0.0

### Breaking Changes
- **Removed `YYImage` hard dependency from `Core`**: Default animated/async image loading now uses zero-dependency `ImageIO` (`BSTextDefaultImageLoader`). CocoaPods users who need `YYImage` should switch to `pod 'BSText/YYImage'`; SwiftPM users can conform their preferred loader to `BSTextImageLoader`.
- **Swift 5.9+ toolchain & `StrictConcurrency`**: Enabled `.enableExperimentalFeature("StrictConcurrency")` across `BSText`, `BSTextSwiftUI`, and `BSTextTests`.
- **Deprecated unprefixed `StringExtension` helpers**: Migrate to `String.bs.*` helpers (e.g., `text.bs.utf16Length`, `text.bs.ranges(of:)`).

### New Features
- **Modern `.bs` DSL & single-buffer `BSAttributedText`** builder with composable `BSTextLineStyleOptions`, `BSTextShadowStyle`, `BSTextDecorationStyle`, `BSTextBorderStyle`, `BSTextHighlightStyle`, and `BSTruncationConfig`.
- **Unified attachments & image pipeline**: `BSTextAttachment.image/symbol/badge/view/asyncImage` with generation-token cancellation.
- **Bounded layout cache & cooperative async layout**: `BSTextLayoutCache` and `TextLayout.layoutAsync(...)`.
- **Composable entity parsers**: `BSTextEntityParser` (URL / email / mention / hashtag with strict non-overlap priority) and `BSTextCompositeParser`.
- **Foundation `AttributedString` bridge** (iOS 15+, 9 common attributes at module boundaries).
- **Character-level delta Undo/Redo**: `BSTextUndoDelta` & `BSTextUndoStack`, plus `BSTextView.performIncrementalEdit(_:)` and `tv.bs.canUndo / canRedo / undo() / redo()`.
- **Upgraded SwiftUI wrappers**: `BSLabelView` (iOS 16+ `sizeThatFits`, `@BSTextBuilder`, environment-aware `SizingKey`) and `BSTextViewWrapper` (two-way binding preserving undo stack, `.natural` default alignment).
- **Modularized core files**: split `TextLayout` (4 files) and `BSTextView` (4 files).

### Bug Fixes & Reliability
- **Dark Mode dynamic color resolution**: resolve `UIColor` dynamically against `UITraitCollection` in CoreText draw passes (`TextDrawRun`, `TextDrawBorderRects`, `TextDrawDecoration`) without requiring relayout.
- **Vertical CJK + multi-scalar emoji crash fix**: replaced Swift grapheme indexing with bounds-checked UTF-16 `NSString` slicing in `TextLayout` and fixed inner `glyphRotate` variable shadowing.
- **Strikethrough metric & crash fix**: removed inverted `!= 0` guards in `TextGetRunsMaxMetric`, hoisted metric computation out of run loops, and eliminated `color!` / `offset!` force unwraps.
- **Composed `BSTextLineStyleOptions` preservation**: `TextDecoration` and `TextBorder` now store and render full `Int` bitmasks (`styleRawValue` / `lineStyleRawValue`), preserving combinations such as `[.single, .patternDash]`.
- **`BSTextView` editing fixes**: fixed inverted `canResignFirstResponder` delegate check, preserved undo/redo stack across `.bs` formatting helpers / attachment insertion / paste / SwiftUI updates, guarded deprecated `UIMenuController.shared.update()` behind `#unavailable(iOS 16.0)`, replaced deprecated `scrollIndicatorInsets` reads/writes, and scoped `TextEffectWindow` lookups per `windowScene`.
- **Archiver & Ruby fixes**: removed global `k_sharedDelegate` and unsafe `didDecode:` ABI hack in favor of pure-Swift post-decode CoreFoundation restoration (`restoreCoreFoundationObjects`); fixed `TextRubyAnnotation` `Int32` coding and `CTRubyAnnotationCreate` pointer safety; fixed `ParagraphStyleExtension` `tabStops` `Unmanaged<CFArray>` handling.
- **Concurrency fixes**: protected `BSTextLayoutCache` and `BSTextDefaultImageLoader` mutable config with `os_unfair_lock_s`, replaced `DispatchSemaphore` with `os_unfair_lock_s` in `TextContainer`/`TextDebugOption`, snapshotted `TextAsyncLayerDisplayTask` closures before background dispatch, and captured `UITraitCollection` / `TextDebugOption` snapshots for async `BSLabel` draws.
- **Packaging & hygiene**: bumped `BSText.podspec` and `Framework/BSText/Info.plist` to `2.0.0`, added `PrivacyInfo.xcprivacy` to `Framework/BSText.xcodeproj`, removed dangling `YYImage.framework` and legacy `lipo` script, registered `BSTextDSLExample.swift` in `Demo`, added Thread Sanitizer job in GitHub Actions CI, and corrected `README.md` code snippets.
