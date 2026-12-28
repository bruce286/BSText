# Changelog

## 3.0.0 (M4 & 3.0.0 GA — Native Interactions, Accessibility, Dynamic Type & SwiftUI v2)

### Native Interaction Stack & Editor Modernization
- **Retired 2015 custom-window interaction stack**: removed `TextEffectWindow`, `TextMagnifier`, `TextKeyboardManager`, and `TextSelectionView` from `BSTextEditor` (zero extra `UIWindow` allocations, zero private keyboard class probing, zero `window.layer.render`, zero `UIMenuController`). Added deprecated zero-window migration stubs in `BSTextCompat.BSTextLegacyInteractionCompat`.
- **Native UIKit interaction controller**: added `BSTextInteractionController`, `BSTextEditorConfiguration`, `BSTextEditorDelegate`, `BSCaretFallbackView` (CAKeyframeAnimation caret respecting Reduce Motion, zero `Timer`), `UITextInteraction` (`.editable`/`.nonEditable`), `UIEditMenuInteraction`, `UIScribbleInteraction`, iOS 17+ `UITextSelectionDisplayInteraction`, `UIView.keyboardLayoutGuide` avoidance (`.layoutGuide`/`.manual`), and external keyboard shortcuts (`Cmd+Z`, `Shift+Cmd+Z`, `Cmd+B`, `Cmd+I`, `Cmd+U`).
- **IME-safe incremental parsing & coalesced Undo**: added `BSTextContentCoordinator`, `BSTextIncrementalParser`, `BSLegacyParserAdapter`, and `BSIncrementalUndoCoordinator` (0.45s typing/delete coalescing, single-step IME composition grouping, bridged directly to `UIResponder.undoManager`). Removed the 36-language hardcoded undo alert dictionary.
- **Pasteboard document format**: added `UIPasteboard.UTTypeBSTextDocument` (`com.BlueSky.BSTextDocument`) and `bs_Document` JSON round-trip with read-wide/write-strict fallback and zero-read metadata probing.

### Accessibility & Dynamic Type
- **First-class accessibility container**: added `BSAccessibilityContainer`, `BSAccessibilityMode` (`.automatic`/`.singleElement`/`.segmented`), `BSTextAccessibilityConfiguration`, `BSTextVirtualAccessibilityElement`, RTL same-line ordering, icon-only highlight label fallback, and built-in `.link` / `Attachments` `UIAccessibilityCustomRotor` navigation with automatic scroll-into-view.
- **Unified single-scale Dynamic Type**: added `BSDynamicTypeScaler` with single-pass `.textStyle` scaling (zero double inflation) and optional `maximumDynamicTypePointSize` cap shared across `BSLabel`, `BSTextView`, and SwiftUI.

### Second-Gen SwiftUI (`BSTextSwiftUI`)
- **Native `BSRichText` & `BSRichTextEditor`**: named to avoid shadowing the `BSText` umbrella and `BSTextEditor` module names in `.swiftinterface` (Library Evolution), CocoaPods, and SPM; added `@Environment` propagation, `ProposedViewSize` boundary handling, `SwiftUI.Layout` first/last baseline alignment driven by `BSLayoutSnapshot.firstLineBaselineY`/`lastLineBaselineY`, `.scrollDisabled(true)` auto-sizing, `.bsFocused` / `FocusState` sync, and `@ViewBuilder` `BSTextInlineAttachment` overlay rendering (zero `UIView`/`UIHostingController` inside `NSAttributedString`).
- **CI & Docs GA**: added CI static check banning legacy window/keyboard/menu API literals in `Sources/`, added `BSTextM4InteractionAccessibilitySwiftUITests`, silenced deprecated stub warning in `BSTextP0RegressionTests`, finalized `docs/plans/rfc-04-modern-editor-swiftui.md` and `docs/plans/README.md`, and upgraded `README.md` (EN/ZH) to 3.0.0.

## 3.0.0 (M3 — Incremental Paragraph Layout, Viewport Tiled Rendering & Bounded Concurrency)

### Layout Engine & Snapshots
- **Immutable `BSLayoutSnapshot` & paragraph-level incremental engine**: added `BSLayoutConfiguration`, `BSContainerSpec`, `BSRenderTelemetry` (`OSSignposter` + privacy-safe `Logger`), `BSLayoutDrawFlags`, `BSGlyphRunMetrics`, `BSLineFragment`, `BSParagraphFragment` (CoW `LineBuffer` O(1) suffix shifting), `BSLayoutEditDelta`, `BSLayoutSnapshot+Geometry`, `BSParagraphLayoutEngine` (with CoreText side-table sanitization, sentinel-character tail precision, cross-paragraph baseline bridging, block-border dirty expansion, and automatic fallback telemetry), and deterministic byte-LRU `BSLayoutCache`.
- **Extended `BSTextRenderContext`**: added `bytesPerPixel`, `scaleQuantized`, and explicit-scale `pixelRound`/`pixelCeil`/`pixelFloor`/`pixelHalf` helpers.

### Viewport Tiled Rendering & Concurrency
- **Dual-mode native-resolution tiled renderer**: added `BSRenderConfiguration`, `BSTiledBitmapCache` (deterministic per-container 32 MB / global 64 MB LRU with memory-warning offscreen eviction), `BSViewportTiledRenderer` (256 pt full-width / 256×256 wide-grid bands at native display scale, OOM retry, line clipping), and `BSTiledLayerHost`; removed `TextContainerView.draw(_:)` full-size backing-store allocation.
- **Bounded structured concurrency & 120Hz commit coordinator**: added `BSBoundedRenderExecutor` (priority queue with cancellation dropping) and `BSDisplayCommitCoordinator` (60–120Hz ProMotion `CADisplayLink` with main-queue fallback for headless tests); migrated `TextAsyncLayer` and `TextTransaction`.
- **Editor & SwiftUI integration**: wired `BSTextView` incremental edit delta tracking, viewport scroll updates, `layoutSnapshot`, and `prefersExtendedRange` (plus SwiftUI `BSLabelView` / `BSTextViewWrapper` modifiers); added `BSTextCompat` `TextLayout.bs_snapshot`, `BSLayoutSnapshotAndIncrementalTests`, `BSTextM3TiledEngineAndEditorTests`, and `testBenchmark12kCharacterIncrementalKeystrokeLayout`.

## 3.0.0 (M2 — Pure Value Model, Codable Document & Swift 6 Zero-Exemption Concurrency)

### Value Model & Document Protocol
- **Pure value-type model in `BSTextCore`**: added `BSJSONValue`, `BSTextUTF16Range`, `BSSize`, `BSAffineTransform`, `BSBlendMode`, `BSLineJoin`, `BSVerticalAlignment`, `BSColorValue`, `BSFontSpec`, `BSParagraphSpec`, `BSShadowStyle`, `BSLineStyle`, `BSDecorationStyle`, `BSBorderStyle`, `BSRubySpec`, `BSBindingSpec`, `BSAttachmentID`, `BSAttachmentKind`, `BSAttachmentSpec`, `BSHighlightVisualStyle`, `BSHighlightAction`, `BSHighlightSpec`, `BSTextAttributes`, `BSTextDocument` (Schema v1), `BSTextDocumentError`, and `BSTextDiagnostics`.
- **Native `AttributedString` scopes**: added `AttributeScopes.BSTextCoreAttributes` (`\.bsTextCore`) in `BSTextCore` and `AttributeScopes.BSTextAttributes` (`\.bsText`) in `BSTextRender`, supporting full round-trip with `BSTextDocument` and `NSAttributedString`.
- **Externalized view & action boundaries**: added `BSAttachmentViewProvider`, `BSHighlightContext`, and `document` / `attachmentViewProvider` / `onAction` on `BSLabel`, `BSTextView`, and SwiftUI `BSLabelView` / `BSTextViewWrapper` with zero closure/view retention inside CoreText or document models.
- **One-way 2.x migrator**: added `BSTextCompat.BSTextLegacyMigrator` (`requiresSecureCoding = true` + allow-list validation, privacy-safe `BSTextMigrationReport`, and diagnostics emission for dropped closures/views/non-JSON payloads).

### Concurrency & CI Hardening
- **Zero-exemption Swift 6 concurrency**: introduced `BSTextAtomicInt32` (`Synchronization.Atomic` on iOS 18+ with `OSAllocatedUnfairLock` fallback on iOS 16–17), eliminated `nonisolated(unsafe)` across all `Sources/` targets, and cleared `@unchecked Sendable` down to the sole approved `BSImmutableCTLine` handle.
- **Warning cleanup & CI gate**: cleared deprecated `Timer.bs_scheduledTimer` warnings and unused `resolvedTraits` warnings; added CI enforcement forbidding `nonisolated(unsafe)` and unauthorized `@unchecked Sendable` in `Sources/`; added `BSTextValueModelAndDocumentTests` and `BSTextM2IntegrationAndMigrationTests`.

## 3.0.0 (M1 — Modular Architecture & Swift 6 Foundation)

### Architecture & Packaging
- **6-Target modular split + umbrella compatibility module**: replaced the monolithic `BSText` target with `BSTextCore`, `BSTextRender`, `BSTextEditor`, `BSTextSwiftUI`, `BSTextYYImage`, `BSTextCompat`, and umbrella `BSText` (`@_exported import`).
- **Zero-UIKit `BSTextCore`**: introduced platform-neutral `BSTextRenderContext`, `BSTextColorToken`, `BSTextColorPalette`, `BSTextFontDescriptor`, `BSTextEdgeInsets`, `BSTextContentFitMode`, `BSImmutableCTLine`, `BSTextCoreArchiverRegistry`, `BSTextEntityDetector`, `BSTextUndoStack`, and pure CoreText/CoreGraphics utilities (verified zero `UIKit`/`AppKit`/`SwiftUI`/`YYImage`/`ObjectiveC` imports).
- **Isolated `BSTextRender` & `BSTextCompat`**: moved legacy `@objc` `bs_*` extensions (`NSAttributedStringExtension`, `StringExtension`) into `BSTextCompat` forwarding to internal `package _bs_*` helpers; removed `ObjectiveC` associated-object extensions from `BSTextBuilder` in favor of stored properties on `BSLabel` and `BSTextView+BSTextNamespace.swift`; decoupled `BSTextSwiftUI` with explicit `BSTextRender.BSLabel` / `BSTextEditor.BSTextView` qualification.
- **Swift 6.0 & `iOS 16.0+` single source of truth**: upgraded `Package.swift` to `swift-tools-version: 6.0`, `platforms: [.iOS(.v16)]`, `.swiftLanguageMode(.v6)`; fixed `BSTextEditMenuInteractionDelegate` `@MainActor` isolation; replaced `ActiveRunDelegateBufferRegistry` lock with `OSAllocatedUnfairLock`; removed manual `Framework/BSText.xcodeproj` and legacy `BSText/` / `Tests/BSTextTests/`.
- **Release & quality automation**: updated `BSText.podspec` to `3.0.0` with 6 matching subspecs, added `Scripts/build-xcframeworks.sh` (`--smoke` and full archive + `.sha256`), landed finalized architecture roadmap & RFCs under `docs/plans/`, updated `.github/workflows/ci.yml`, added `BSTextCoreTests`, `BSTextRenderOnlyTests`, offscreen RGBA `BSTextSnapshotTests`, and `.xcbaseline` / `PerformanceBaselineThresholds.json` benchmarks.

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
- **Concurrency fixes**: protected `BSTextLayoutCache` and `BSTextDefaultImageLoader` mutable config with `NSLock` (and `TextContainer`/`TextDebugOption` switched from `DispatchSemaphore` to `NSLock`), snapshotted `TextAsyncLayerDisplayTask` closures before background dispatch, and captured `UITraitCollection` / `TextDebugOption` snapshots for async `BSLabel` draws.
- **Phase 1 hardening (security, concurrency, IME, privacy & CI)**:
  - Enforced `NSSecureCoding` allow-list decoding across `TextArchiver`/`TextUnarchiver`, core text models, `BSLabel`, and `BSTextView`; guarded `CTRunDelegate` archival with active-pointer tracking (`TextRunDelegate.delegate(from:)`); removed unused `CoreImage` import.
  - Migrated `TextSimpleEmoticonParser` from `DispatchSemaphore` to `NSLock`, sorted emoticon keys by descending UTF-16 length, fixed `TextSimpleMarkdownParser` code-block ReDoS and dead border logic, and hardened `BSTextShadowStyle` / `BSTextBuilderSpan` / paragraph setter copy isolation.
  - Added main-thread `UIView`/`CALayer` attachment release guards in `TextLayout.deinit` and `BSLabel._clearInnerLayout()`, zero-size/nil-display sentinel cancellation and pixel-budget `clampedRenderScale` in `TextAsyncLayer`, `truncationToken` safety/keying in `BSTextLayoutCache`, and `APPLICATION_EXTENSION_API_ONLY=YES` compile safety in `TextUtilities`.
  - Fixed `BSTextView` IME `_markedTextRange` split state, plain `UIScrollViewDelegate` preservation, zero-read metadata pasteboard probing (`_canPaste(from:)`), SwiftUI `BSTextViewWrapper` reentrancy guard, `TextPosition`/`TextRange` hashing/equality, `textStyling`/`baseWritingDirection`/`TextBinding` crashes, and `TextKeyboardManager`/`TextEffectWindow` force unwraps.
  - Expanded GitHub Actions TSan coverage to skip only `BSTextPerformanceBenchmarks`, added `APPLICATION_EXTENSION_API_ONLY=YES` CI build check, restored Main Thread Checker in `BSText.xcscheme`, synced `SwiftUI`/`Adapters`/`Tests/BSTextTests` into `Framework/BSText.xcodeproj`, and added `BSTextPhase1HardeningTests`.
- **Phase 2 & 3 architecture, rendering, accessibility & dependency cleanup**:
  - Decoupled `TextAttachment` and `TextHighlight` from CoreText attributed-string caches via an internal side-table index (`BSTextAttachmentIndex`), eliminating iOS 26.5 CoreText `UIView`/closure retention leaks.
  - Removed dead `Accelerate` and `CoreImage` framework links from `Package.swift` and `BSText.podspec`, replaced CLAPACK `dgetrf_`/`dgetri_` with pure-Swift Gaussian-Jordan inversion, and removed Core `YYImage` KVC coupling via `BSTextImageLoader.animatedImagePasteboardData(for:)` (implemented in `BSTextYYImageLoader`).
  - Fixed `.start`/`.middle` double-ellipsis truncation and leading empty-run bounding rect origin; improved BiDi cross-direction `selectionRects` and ZWJ/skin-tone/flag Emoji boundaries; optimized vertical glyph drawing, dynamic dark-mode `TextShadow`, `TextLayoutCache` color-scheme sharing, `TextTransaction` identity checks, and `WeakTimerProxy` dispatch.
  - Enhanced `BSTextDefaultImageLoader` with scale-isolated caching, EXIF orientation preservation, even tail-covering GIF frame sampling, `maxAnimatedPixelSize` downsampling, and concurrent URL request coalescing.
  - Switched `linePositionModifier` to strong copied storage and `_attributedText` to immutable snapshots on `BSLabel`/`BSTextView`; fixed Dynamic Type double-scaling, dynamic `displayScale`, icon-only highlight & segmented VoiceOver accessibility, `UIEditMenuInteractionDelegate` dismissal state, `TextContainerView` lifecycle/thread safety, `BSLabelView` pre-update sizing, and `BSTextViewWrapper` iOS 16+ auto-height `sizeThatFits`.
  - Added value-based `isEqual`/`hash` on text style models, orthogonal `BSTextLineThickness`/`BSTextLinePattern`, reverse `init(from:)` DSL style conversions, expanded `BSTextAttributedStringBridge` with `BSTextBridgeReport` (`toStandardAttributedStringWithReport()`), immutable `ParagraphStyleExtension.bs_styleWith(ctStyle:)` return (`CTParagraphStyle` does not support `hyphenationFactor` natively), and `BSTextPhase2And3VerificationTests`.
- **Packaging & hygiene**: bumped `BSText.podspec` and `Framework/BSText/Info.plist` to `2.0.0`, added `PrivacyInfo.xcprivacy` to `Framework/BSText.xcodeproj`, removed dangling `YYImage.framework` and legacy `lipo` script, registered `BSTextDSLExample.swift` in `Demo`, added Thread Sanitizer job in GitHub Actions CI, and corrected `README.md` code snippets.
