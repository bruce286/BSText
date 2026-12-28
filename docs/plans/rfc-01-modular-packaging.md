# BSText 3.0 RFC-01：多 Target 模块化分包、零 UIKit 核心与构建单一事实源技术方案

| 关联 Issue | BSTEXT-3.0-RFC-01 | 方案状态 | 已落地验证（M1 完成） |
| --- | --- | --- | --- |
| **负责人** | @oss-arch | **涉及端** | iOS（核心层预留 macOS / visionOS 零 UIKit 演进能力） |
| **PRD 链接** | 不适用（架构演进 RFC） | **设计稿** | 不适用（无 UI 改动） |

---

## 1. 摘要

本期针对 BSText 在 commit `aa40266`（2.0 全量治理基线）下的单巨石 Target、核心层强绑定 UIKit、三轨构建漂移及缺少像素/性能回归门禁问题，提出 3.0 模块化分包与单一事实源构建方案。推荐主思路是将现有 43 个 Swift 文件（25,218 行）按职责与依赖方向拆分为 6 个独立 Target（`BSTextCore`、`BSTextRender`、`BSTextEditor`、`BSTextSwiftUI`、`BSTextYYImage`、`BSTextCompat`），在 `BSTextCore` 中通过平台无关的 `BSTextColorToken`、`BSTextFontDescriptor`、`BSTextRenderContext` 协议与值对象彻底剥离 `UIKit` 依赖，并全面切换为 `swift-tools-version: 6.0` + `.swiftLanguageMode(.v6)`。构建发布侧淘汰手工维护的 `Framework/BSText.xcodeproj`，统一以 `Package.swift` 作为单一事实源，配合自动化 XCFramework 构建流水线、CocoaPods Subspecs 对齐、离屏 RGBA 黄金图 Snapshot 回归测试与 `.xcbaseline` 性能门禁。升级兼容侧通过伞状兼容模块 `BSTextCompat` 为 2.x 接入方提供平滑过渡路径，同时允许仅需富文本渲染的业务按需引入 `BSTextRender` 以彻底裁剪编辑器代码面。

**待确认事项（定稿前清零或明确假设）：**

| 待确认问题 | 当前假设 / 备选方案 | 确认人 | 结论 |
| --- | --- | --- | --- |
| 最低系统版本是否确定为 `iOS 16.0+` | 当前默认假设为 `iOS 16.0+`（可直接使用 `UIEditMenuInteraction`、SwiftUI `Layout` / `sizeThatFits`、`OSAllocatedUnfairLock`）；备选方案为下探至 `iOS 15.0`（可保留 `Foundation.AttributedString` 桥接，但需继续维护 `UIMenuController` 与 `NSLock` 兼容分支） | @架构负责人 / @核心维护者 | 已确认（按推荐方案定稿） |
| `BSTextCore` 首发是否同步声明 `macOS(.v13)` 与 `visionOS(.v1)` 平台支持 | 当前假设首发仅在 CI 验证 `iOS 16.0+` 并通过纯 `Foundation` + `CoreText` + `CoreGraphics` 编译检查保证零 UIKit；备选方案为在 `Package.swift` 首发即声明 `.macOS(.v13)`、`.visionOS(.v1)` 并纳入 CI 矩阵 | @核心维护者 | 已确认（按推荐方案定稿） |
| `BSTextSwiftUI` 是否进一步拆分为 `BSTextSwiftUIRender` 与 `BSTextSwiftUIEditor` | 当前假设保持单一 `BSTextSwiftUI`（2 文件 / 760 行），仅需只读标签的 SwiftUI 宿主可先依赖 `BSTextRender` 自包或后续按需再拆；备选方案为 3.0 同步拆分两个 SwiftUI 产品 | @架构负责人 | 待确认 |
| `WeakTimerProxy.swift`（140 行，当前 `BSText/` 内部 0 调用）去留策略 | 当前假设迁入 `BSTextRender` 并标注 `@available(*, deprecated)`，待 3.1 评估移除；备选方案为直接放入 `BSTextCompat` | @核心维护者 | 待确认 |
| 2.x 伞状兼容产品是否命名为 `BSText`（通过 `BSTextCompat` re-export） | 当前假设保留 `BSText` Library Product 作为依赖 `BSTextCore` + `BSTextRender` + `BSTextEditor` + `BSTextCompat` 的伞状过渡包，3.0 推荐新接入方直接按需依赖具体 Target；备选方案为彻底移除 `BSText` 产品名，强制迁移 `import` | @架构负责人 | 已确认（按推荐方案定稿） |
| `BSText.podspec` 是否保留 CocoaPods 官方发布并继续同步 `BSText/YYImage` subspec | 当前假设 3.0 继续维护 `BSText.podspec` 映射相同 6 个 Subspec，并由 CI 执行 `pod lib lint` 校验；备选方案为宣布 3.x 仅支持 SPM + XCFramework | @发布负责人 | 已确认（按推荐方案定稿） |
| `BSText/DSL/BSTextAttributedStringBridge.swift` 跨端共享粒度与 `NSParagraphStyle` 兼容范围 | 当前假设留在 `BSTextCore` 并在 `#if canImport(UIKit)` / `#if canImport(AppKit)` 或 `\.coreText` 边界内复用；若 `iOS 15+` 且零 UIKit，则需把 `\.uiKit` AttributeScope 映射抽离至 `BSTextRender` | @attr-dsl / @架构负责人 | 待确认 |

**TODO（技术评审会议上记录的待办事项）：**

| TODO | 修改方案 | 确认人 | 结论 |
| --- | --- | --- | --- |
| 待评审后补充 | 评审会后按决议同步修订 6-Target 拆分粒度、最低系统版本与伞状兼容策略 | @oss-arch | 待处理 |

---

## 2. 背景与问题

- **一句话背景与核心问题**：BSText 2.0（commit `aa40266`）虽已完成并发安全、CoreText 侧表解耦、剪贴板隐私与静态依赖清理，但底层仍维持「单巨石 Target + 核心层直绑 UIKit + 三轨手工构建」形态，导致只读富文本宿主被迫承担重型编辑器编译与体积开销、核心排版逻辑无法跨平台复用、手工 Xcode 工程易再次漂移，且缺少像素级视觉回归与性能基准门禁。

- **系统现状与约束表（均基于 commit `aa40266` 只读核查）：**

| 现状 / 既有实现 | 对本需求的影响与约束 |
| --- | --- |
| 生产代码共 **43 个 Swift 文件 / 25,218 行**（单巨石 `BSText` Target 按 `wc -l` 实测 **40 文件 / 24,368 行**，`BSTextSwiftUI` **2 文件 / 760 行**，`Adapters` **1 文件 / 90 行**） | 仅使用 `BSLabel` 展示富文本的宿主，被迫全量编译与链接 `BSTextView`、`TextEffectWindow`、`TextKeyboardManager`、`TextMagnifier`、`TextSelectionView` 与 `UIPasteboardExtension`（仅编辑器域即达 10 文件 / 7,067 行） |
| 除 `BSTextUndoManager.swift`（281 行）与 `StringExtension.swift`（110 行）仅导入 `Foundation` 外，其余 **41 个生产文件**全部直接 `import UIKit`（其中 `BSTextBuilder.swift` 另导入 `ObjectiveC` 并用关联对象侵入 `BSLabel` / `BSTextView`） | 排版内核、样式模型、解析器、归档器无法脱离 UIKit 独立编译，无法在 macOS / Linux / 命令行工具中运行核心排版测试或构建跨平台文本引擎 |
| 全库存在 **672 处 `@objc`**、**31 处直接 `: NSObject` 声明**（含 `UIView`/`UIScrollView`/`CALayer`/`UIText*`/`NSKeyed*` 等间接子类共约 161 处继承声明）、**45 处 `@unchecked Sendable`**、**12 处 `nonisolated(unsafe)`** | ObjC 遗产税集中在 `NSAttributedStringExtension.swift`（170 处 `@objc` / 2,370 行）、`TextAttribute.swift`（74 处 `@objc` / 1,102 行）、`TextUtilities.swift`（65 处 `@objc` / 998 行）与 `BSTextView.swift`（51 处 `@objc` / 2,160 行）；直接开启 `.swiftLanguageMode(.v6)` 前必须按 Target 分层隔离并发债与 ObjC 兼容层 |
| `Package.swift`（排除 `BSText.h` / `SwiftUI` / `Adapters`）、`BSText.podspec`（`Core` / `SwiftUI` / `YYImage` 三个 Subspec）与手工维护的 `Framework/BSText.xcodeproj` 三轨并存；测试共 **8 文件 / 3,011 行**（另保留旧版 `Framework/BSTextTests/BSTextTests.swift` 60 行），CI 分别跑 SPM 85 用例、TSan 79 用例与 Framework 90 用例 | 新增源文件或资源时需手工同步 3 处清单，历史曾出现 `SwiftUI`/`Adapters` 漏编、`Tests/BSTextTests` 脱节及 `disableMainThreadChecker = "YES"` 漂移 |
| `Package.swift` 当前使用 `swift-tools-version: 5.9`、`platforms: [.iOS(.v13)]` 与 `.enableExperimentalFeature("StrictConcurrency")`；`BSText/Utility/TextUtilities.swift` 通过运行时 `NSSelectorFromString("sharedApplication")` 绕过 App Extension 编译限制 | 升级 Swift 6.0 语言模式时需显式处理隔离域、`Sendable` 与 `@preconcurrency`；同时 CI 必须持续保留 `APPLICATION_EXTENSION_API_ONLY=YES` 校验 |
| `Tests/BSTextTests/` 现有 8 个测试文件均为功能/并发/像素单点断言，仓库内无黄金图 Snapshot 回归集，无 `.xcbaseline` 性能基线文件 | 重构拆包与迁移值类型时缺乏系统性排版像素防劣化网与耗时/内存回归阈值告警 |
| `BSText` 在 2.0 中通过 `TextBorder`/`TextDecoration`/`TextShadow` 值判等（`isEqual`/`hash`）与 CoreText 侧表解耦解决了引用共享与泄漏，但 Foundation `NSAttributeDictionary` 会对值相等的可变对象做 intern 去重 | 拆分 `BSTextCore` 时应明确将不可变值 DTO 作为 3.0 推荐建模边界，兼容旧可变引用对象时仅留在过渡层并注明写前拷贝约束 |

> 注：以上 `BSTextSwiftUI` 行数（477 + 283 = 760 行）与单巨石 `BSText` 行数（24,368 行）均以 `wc -l` 实测为准，合计 **43 文件 / 25,218 行**（与基线总行数一致；`BSTextView` 4 文件合计 2,160 + 468 + 1,453 + 621 = 4,702 行，`TextLayout` 3 文件合计 933 + 1,737 + 1,460 = 4,130 行）。

---

## 3. 目标与非目标

### 3.1 目标

1. **完成 6-Target 单向 DAG 分层拆分**：在 `Package.swift` 与 `BSText.podspec` 中落地 `BSTextCore`、`BSTextRender`、`BSTextEditor`、`BSTextSwiftUI`、`BSTextYYImage`、`BSTextCompat` 六个职责清晰的 Target，杜绝任何循环依赖与反向侵入。
2. **实现零 UIKit 的 `BSTextCore`**：`BSTextCore` 仅依赖 `Foundation`、`CoreText`、`CoreGraphics` 与 `os`，所有色彩、字体、动态外观与扩展能力均经由平台无关 Token / Descriptor / Resolver 契约注入，可在纯 Core 编译与 App Extension 严格模式下通过。
3. **升级 Swift 6.0 语言模式**：目标工具链升级至 `swift-tools-version: 6.0` 并开启 `.swiftLanguageMode(.v6)`，清空 `BSTextCore` 与 `BSTextRender` 新增代码中的非必要 `@unchecked Sendable` 与 `nonisolated(unsafe)`。
4. **建立构建单一事实源与自动化发布流水线**：淘汰手工维护的 `Framework/BSText.xcodeproj`，由 `Package.swift` 驱动 CI 测试、App Extension 合规编译、XCFramework 产物打包与 `BSText.podspec` 校验（并同步清理已无独立价值的 `Framework/BSTextTests/BSTextTests.swift` 重复壳）。
5. **补齐质量安全网**：在 CI 中引入离屏 RGBA 黄金图 Snapshot 回归测试与 `.xcbaseline` 性能基线门禁，持续保持 TSan 零竞争与 `APPLICATION_EXTENSION_API_ONLY=YES` 零错误。
6. **保障 2.x 接入方零编译中断平滑升级**：提供伞状产品 `BSText`（组合 `BSTextCore` + `BSTextRender` + `BSTextEditor` + `BSTextCompat`）兼容既有 `import BSText` 代码，同时支持新接入方按需引入 `BSTextRender` 裁剪编辑器代码面。

### 3.2 非目标

1. 本 RFC **不重构** `BSTextView` 的 `TextKit 2` / Runestone 式视口增量排版内核（该部分由 `RFC-03` 承接）。
2. 本 RFC **不替换** `TextEffectWindow` / `TextMagnifier` / `TextSelectionView` / `TextKeyboardManager` 的交互实现为原生 `UITextInteraction` / `UIKeyboardLayoutGuide`（保留现有 iOS 16+ `UIEditMenuInteraction` 与 2.0 修复成果，原生交互重构由 `RFC-04` 承接）。
3. 本 RFC **不彻底移除** 2.x `@objc` / `bs_*` API 或 `NSAttributedStringExtension.swift`（统一下沉至 `BSTextCompat` 隔离并在 3.x 标为 deprecated，不在 3.0 强行删除导致下游断编）。
4. 本 RFC **不承诺** 未经实测的二进制体积缩减 MB 数值或编译耗时百分比承诺；文中仅给出基于真实文件数与代码行数的编译面量化对比及后续实测采集方法。
5. 本 RFC **不包含** Android / Web / 后端服务改造。

---

## 4. 方案设计

### 4.1 核心流程与时序

#### 目标 6-Target 单向依赖拓扑

```mermaid
flowchart TD
    Core["BSTextCore (Foundation + CoreText + CoreGraphics, 零 UIKit)"]
    Render["BSTextRender (UIKit + QuartzCore + ImageIO, 只读渲染层)"]
    Editor["BSTextEditor (UIKit + UniformTypeIdentifiers, 编辑交互层)"]
    SwiftUI["BSTextSwiftUI (SwiftUI, 声明式封装)"]
    YYImage["BSTextYYImage (可选 YYImage 适配器)"]
    Compat["BSTextCompat (2.x 旧版 @objc / bs_* 兼容层)"]
    Umbrella["BSText Umbrella Product (过渡兼容入口)"]

    Render --> Core
    Editor --> Render
    Editor --> Core
    SwiftUI --> Render
    SwiftUI --> Editor
    YYImage --> Render
    Compat --> Editor
    Compat --> Render
    Compat --> Core
    Umbrella --> Compat
    Umbrella --> Editor
    Umbrella --> Render
    Umbrella --> Core
```

#### 构建、测试与 XCFramework 发布单一事实源流水线

```mermaid
flowchart LR
    Manifest["Package.swift (单一事实源, Swift 6.0)"]
    CoreCheck["BSTextCore 零 UIKit / 跨平台检查"]
    SPMTest["SPM 全量单测 + Snapshot 黄金图测试"]
    TSan["SPM 全量 TSan + MTC + TPC 检查"]
    ExtBuild["App Extension 合规编译 (APPLICATION_EXTENSION_API_ONLY=YES)"]
    PerfGate["基准测试 (.xcbaseline 回归阈值门禁)"]
    XCF["自动化 xcodebuild archive + create-xcframework"]
    PodLint["BSText.podspec subspecs + pod lib lint"]

    Manifest --> CoreCheck
    Manifest --> SPMTest
    Manifest --> TSan
    Manifest --> ExtBuild
    Manifest --> PerfGate
    CoreCheck --> XCF
    SPMTest --> XCF
    TSan --> XCF
    ExtBuild --> XCF
    PerfGate --> XCF
    XCF --> PodLint
```

#### 读图说明（边界、幂等与失败处理）

- **依赖方向不变量**：`BSTextCore` 禁止出现 `import UIKit` / `import AppKit` / `import SwiftUI` / `import YYImage`；`BSTextRender` 禁止引用 `BSTextEditor`、`BSTextCompat` 与 `YYImage`；仅 `BSTextYYImage` 允许条件导入外部 `YYImage`。
- **动态解析与线程边界**：`BSTextCore` 排版与绘制期间若遇动态色或字体描述符，仅通过不可变 `BSTextRenderContext` 与 `@Sendable` `BSTextColorResolver` / `BSTextFontResolver` 回调读取解析后的 `CGColor` / `CTFont`，不触碰 `UITraitCollection.current` 或 `UIApplication.shared` 全局可变状态；所有 UIKit 视图挂载、窗口探测、剪贴板操作严格收口于 `@MainActor`。
- **发布流水线幂等与取消规则**：XCFramework 打包脚本以 Git tag（`v3.x.y`）为幂等键，产出前清空临时构建目录 `.build/xcframework/`；任一前置门禁（`CoreCheck` / `SPMTest` / `TSan` / `ExtBuild` / `PerfGate`）失败即中断发布，不生成不完整产物，不回写远端 tag。

---

#### 现有 43 个 Swift 源文件 → 6 Target 完整迁移映射表

下表覆盖 `find BSText -name '*.swift' | sort` 的全部 **43 个生产源文件（合计 25,218 行，零遗漏）**，并明确标出需按代码段切分的 6 个交叉文件。

##### A. `BSTextCore`（19 个主归属文件，原始总计 11,068 行；剔除上移 UI 代码段后为纯粹零 UIKit 核心）

| 原文件路径 | 原行数 | 目标归属与拆分动作 | UIKit 解耦关键点 |
| --- | ---: | --- | --- |
| `BSText/Component/BSTextUndoManager.swift` | 281 | 整文件迁入 `BSTextCore` | 已纯 `import Foundation`，无改造 |
| `BSText/Component/TextContainer.swift` | 482 | 整文件迁入 `BSTextCore`（UIKit `UIBezierPath`/`UIEdgeInsets` 便利构造器下放 `BSTextRender` 扩展） | 内部存储改用 `CGPath`、`CGSize`、`BSTextEdgeInsets`（值类型 `Sendable`） |
| `BSText/Component/TextLayout.swift` | 933 | 整文件迁入 `BSTextCore` | 附件侧表改为平台无关 `BSTextAttachmentContent` / `BSTextViewAttachmentBox`；高亮保持 `BSTextHighlight` 纯数据 + `@Sendable` 或 `AnyObject` 上下文回调 |
| `BSText/Component/TextLayout+Geometry.swift` | 1,737 | 整文件迁入 `BSTextCore` | 移除 `UIKit` 导入，改用 `CoreGraphics` / `CoreText` 与 `BSTextEdgeInsets` |
| `BSText/Component/TextLayout+Drawing.swift` | 1,460 | 整文件迁入 `BSTextCore` | 动态色解析统一改走 `BSTextColorResolver`，调试绘图保持纯 CoreGraphics（已在 2.0 去掉 `UIGraphicsPushContext`），附件视图绘制通过 `BSTextAttachmentRenderer` 回调交回 `BSTextRender` |
| `BSText/Component/TextLayoutCache.swift` | 303 | 整文件迁入 `BSTextCore` | Key 中 `UIUserInterfaceStyle`/`UILayoutDirection`/`UIContentSizeCategory` 替换为平台无关 `BSTextRenderContext` |
| `BSText/Component/TextLine.swift` | 283 | 整文件迁入 `BSTextCore` | 仅保留 `CTLine`、`CGPoint`、`CGRect` 与侧表索引 |
| `BSText/String/TextRunDelegate.swift` | 123 | 整文件迁入 `BSTextCore` | 已仅用 `CoreText`，移除多余 `import UIKit` |
| `BSText/String/TextRubyAnnotation.swift` | 148 | 整文件迁入 `BSTextCore` | 已仅用 `CoreText`，移除多余 `import UIKit` |
| `BSText/String/TextParser.swift` | 578 | 主体迁入 `BSTextCore`；亮/暗色 UIKit 主题预设（`:141-175` `UIColor`/`UIFont`）抽离至 `BSTextRender` 扩展 | 正则与解析逻辑改用 `BSTextColorToken` / `BSTextFontDescriptor` 注入或接收 `BSTextParserTheme` |
| `BSText/String/BSTextParsers.swift` | 233 | 整文件迁入 `BSTextCore`（`TextParser` 桥接协议同步在 Core） | 将默认高亮配色转为 `BSTextColorToken` 或通过主题参数传入 |
| `BSText/String/TextArchiver.swift` | 422 | 主体迁入 `BSTextCore`；白名单注册机制开放 `TextUnarchiver.registerAllowedClass(_:)` | `BSLabel.self`、`BSTextView.self`、`UIColor.self`、`UIFont.self`、`UIImage.self`、`UIBezierPath.self` 改为由 `BSTextRender`/`BSTextEditor` 启动时注册，Core 默认白名单仅保留 `Foundation` 与 Core 模型类 |
| `BSText/DSL/BSTextNamespace.swift` | 226 | **拆分为 3 段**：`:1-159`（`BSTextWrapper`、`BSTextLineThickness`、`BSTextLinePattern`、`BSTextLineStyleOptions`、Typed Key、`String.bs`）+ `:215-226`（`NSParagraphStyle.bs`）迁入 `BSTextCore`；`:161-183`（`UIView.bs`）迁入 `BSTextRender`；`:185-213`（`UIPasteboard.bs`）迁入 `BSTextEditor` | 消除 Core 命名空间文件反向绑定 `UIView` / `UIPasteboard` |
| `BSText/DSL/BSTextStyles.swift` | 410 | 整文件迁入 `BSTextCore` | `color`/`font`/`insets` 字段收敛为 `BSTextColorToken` / `BSTextFontDescriptor` / `BSTextEdgeInsets`，并在 `BSTextRender` 提供 `UIColor`/`UIFont`/`UIEdgeInsets` 便捷重载 |
| `BSText/DSL/BSTextBuilder.swift` | 986 | **拆分为 3 段**：`:1-719`（`BSTextComponent`、`BSTextBuilderBuffer`、`BSTextBuilderSpan`、`BSTextBuilder`、`BSAttributedText`、`String.bs`/`NSAttributedString.bs`/`NSMutableAttributedString.bs`）迁入 `BSTextCore`；`:720-867`（`BSLabel.bs` 关联对象扩展 + `BSLabelExpandState`）迁入 `BSTextRender`；`:868-986`（`BSTextView.bs` 格式化/Undo 快捷方法）迁入 `BSTextEditor` | 彻底移除 Core 内 `import ObjectiveC` 及关联对象对 `BSLabel`/`BSTextView` 的反向侵入 |
| `BSText/DSL/BSTextAttributedStringBridge.swift` | 188 | 核心键过滤与 `BSTextBridgeReport` 迁入 `BSTextCore`；涉及 `\.uiKit` AttributeScope 转换的扩展保留 `#if canImport(UIKit)` 或迁至 `BSTextRender`（详见待确认事项） | 解耦 `AttributedString` 的 `UIKit` scope 依赖 |
| `BSText/Utility/TextAttribute.swift` | 1,102 | 主体迁入 `BSTextCore`；`UIColor`/`UIFont`/`UIView.ContentMode` 便利属性扩展放 `BSTextRender` | `TextAttachment.content` 在 Core 内支持 `CGImage`/opaque `AnyObject`，UIKit 层提供 `UIImage`/`UIView`/`CALayer` 适配 |
| `BSText/Utility/ParagraphStyleExtension.swift` | 175 | 整文件迁入 `BSTextCore` | 移除 `import UIKit`，`NSParagraphStyle` 与 `CTParagraphStyle` 在 `Foundation`/`CoreText` 可用（macOS/iOS 通用） |
| `BSText/Utility/TextUtilities.swift` | 998 | **拆分为 2 段**：纯数学/纯 Swift `matrix_invert`/UTF-16/CoreText/CG 工具迁入 `BSTextCore`；`isAppExtension`、`sharedApplication`、`keyWindowForScene`、`windowsForScenes`、`resolvedDisplayScale(for:)`、`textScreenSize`/`textScreenScale` 与 `UIView.ContentMode` 转换迁入 `BSTextRender` | Core 不再出现 `NSClassFromString("UIApplication")` 或 `UIScreen` |

##### B. `BSTextRender`（9 个主归属文件，原始总计 3,753 行 + 从 Core 拆出的 UI 扩展段）

| 原文件路径 | 原行数 | 目标归属与说明 |
| --- | ---: | --- |
| `BSText/BSLabel.swift` | 1,924 | 迁入 `BSTextRender`（依赖 `BSTextCore` + `UIKit`） |
| `BSText/Component/TextContainerView.swift` | 198 | 迁入 `BSTextRender`（供 `BSLabel` 与 `BSTextEditor` 共用） |
| `BSText/Component/TextDebugOption.swift` | 236 | 迁入 `BSTextRender`（也可进一步剥离纯色调试配置到 Core，但目前仅含 `UIColor` 可视化调试项） |
| `BSText/DSL/BSTextAttachmentFactory.swift` | 220 | 迁入 `BSTextRender`（`badge`/`symbol`/`view`/`asyncImage` 依赖 `UIImage`/`UIView`/`UIGraphicsImageRenderer`） |
| `BSText/Utility/BSTextImageLoader.swift` | 427 | 迁入 `BSTextRender`（`ImageIO` + `URLSession` + `UIImage` + `animatedImagePasteboardData` 协议） |
| `BSText/Utility/TextAsyncLayer.swift` | 370 | 迁入 `BSTextRender`（`CALayer` 异步位图管线与 `clampedRenderScale`） |
| `BSText/Utility/TextTransaction.swift` | 104 | 迁入 `BSTextRender`（RunLoop 提交事务调度） |
| `BSText/Utility/UIViewExtension.swift` | 134 | 迁入 `BSTextRender`（视图层级与坐标换算） |
| `BSText/Utility/WeakTimerProxy.swift` | 140 | 迁入 `BSTextRender`（标 deprecated，待确认是否改入 `BSTextCompat`） |

##### C. `BSTextEditor`（10 个主归属文件，原始总计 7,067 行 + 从 Core 拆出的 `BSTextView.bs` 与 `UIPasteboard.bs`）

| 原文件路径 | 原行数 | 目标归属与说明 |
| --- | ---: | --- |
| `BSText/BSTextView.swift` | 2,160 | 迁入 `BSTextEditor` |
| `BSText/Component/BSTextView+Editing.swift` | 468 | 迁入 `BSTextEditor` |
| `BSText/Component/BSTextView+Interaction.swift` | 1,453 | 迁入 `BSTextEditor`（迁移 Swift 6 时为 `BSTextEditMenuInteractionDelegate` 补齐 `@MainActor` / `@preconcurrency`） |
| `BSText/Component/BSTextView+TextInput.swift` | 621 | 迁入 `BSTextEditor` |
| `BSText/Component/TextInput.swift` | 320 | 迁入 `BSTextEditor` |
| `BSText/Component/TextKeyboardManager.swift` | 577 | 迁入 `BSTextEditor` |
| `BSText/Component/TextEffectWindow.swift` | 503 | 迁入 `BSTextEditor` |
| `BSText/Component/TextMagnifier.swift` | 389 | 迁入 `BSTextEditor` |
| `BSText/Component/TextSelectionView.swift` | 411 | 迁入 `BSTextEditor` |
| `BSText/Utility/UIPasteboardExtension.swift` | 165 | 迁入 `BSTextEditor`（纯编辑器剪贴板能力，已零 `YYImage` 耦合） |

##### D. `BSTextSwiftUI`（2 个文件，760 行）

| 原文件路径 | 原行数 | 目标归属与说明 |
| --- | ---: | --- |
| `BSText/SwiftUI/BSLabelView.swift` | 477 | 迁入 `BSTextSwiftUI` |
| `BSText/SwiftUI/BSTextViewWrapper.swift` | 283 | 迁入 `BSTextSwiftUI` |

##### E. `BSTextYYImage`（1 个文件，90 行）

| 原文件路径 | 原行数 | 目标归属与说明 |
| --- | ---: | --- |
| `BSText/Adapters/BSTextYYImageLoader.swift` | 90 | 迁入 `BSTextYYImage`（独立可选适配器 Target，零侵入 `BSTextCore`/`BSTextRender`） |

##### F. `BSTextCompat`（2 个文件，2,480 行 + 非 Swift 伞头 `BSText/BSText.h`）

| 原文件路径 | 原行数 | 目标归属与说明 |
| --- | ---: | --- |
| `BSText/Utility/NSAttributedStringExtension.swift` | 2,370 | 迁入 `BSTextCompat`（隔离 170 处 `@objc` `bs_*` 历史扩展，避免污染轻量 Core 编译面） |
| `BSText/Utility/StringExtension.swift` | 110 | 迁入 `BSTextCompat`（隔离已废弃的无前缀 `String` 扩展） |

> 核对：19 + 9 + 10 + 2 + 1 + 2 = **43 个 Swift 文件**；11,068 + 3,753 + 7,067 + 760 + 90 + 2,480 = **25,218 行**（与 commit `aa40266` 仓库全量文件完全一一对应）。

---

#### 反向依赖解耦接口设计（`BSTextCore` 零 UIKit 核心契约）

```swift
// Sources/BSTextCore/Platform/BSTextTokens.swift

/// 平台无关的色彩外观上下文，替代 UIKit 的 UITraitCollection 快照。
public struct BSTextRenderContext: Hashable, Sendable {
    public enum ColorScheme: Int, Hashable, Sendable {
        case unspecified = 0
        case light = 1
        case dark = 2
    }

    public enum Contrast: Int, Hashable, Sendable {
        case standard = 0
        case increased = 1
    }

    public enum LayoutDirection: Int, Hashable, Sendable {
        case leftToRight = 0
        case rightToLeft = 1
    }

    public var colorScheme: ColorScheme
    public var contrast: Contrast
    public var layoutDirection: LayoutDirection
    public var displayScale: CGFloat

    public init(
        colorScheme: ColorScheme = .unspecified,
        contrast: Contrast = .standard,
        layoutDirection: LayoutDirection = .leftToRight,
        displayScale: CGFloat = 1
    ) {
        self.colorScheme = colorScheme
        self.contrast = contrast
        self.layoutDirection = layoutDirection
        self.displayScale = displayScale
    }
}

/// 平台无关色彩 Token：支持静态 RGBA、CGColor 或按外观上下文动态解析。
public enum BSTextColorToken: Hashable, Sendable {
    case rgba(r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat)
    case dynamic(id: String, resolver: @Sendable (BSTextRenderContext) -> CGColor)

    public func resolveCGColor(in context: BSTextRenderContext) -> CGColor {
        switch self {
        case let .rgba(r, g, b, a):
            return CGColor(srgbRed: r, green: g, blue: b, alpha: a)
        case let .dynamic(_, resolver):
            return resolver(context)
        }
    }

    public static func == (lhs: BSTextColorToken, rhs: BSTextColorToken) -> Bool {
        switch (lhs, rhs) {
        case let (.rgba(lr, lg, lb, la), .rgba(rr, rg, rb, ra)):
            return lr == rr && lg == rg && lb == rb && la == ra
        case let (.dynamic(lid, _), .dynamic(rid, _)):
            return lid == rid
        default:
            return false
        }
    }

    public func hash(into hasher: inout Hasher) {
        switch self {
        case let .rgba(r, g, b, a):
            hasher.combine(0)
            hasher.combine(r); hasher.combine(g); hasher.combine(b); hasher.combine(a)
        case let .dynamic(id, _):
            hasher.combine(1)
            hasher.combine(id)
        }
    }
}

/// 平台无关字体描述符，避免 Core 直接依赖 UIFont / NSFont。
public struct BSTextFontDescriptor: Hashable, Sendable {
    public struct Traits: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let bold = Traits(rawValue: 1 << 0)
        public static let italic = Traits(rawValue: 1 << 1)
        public static let monospace = Traits(rawValue: 1 << 2)
    }

    public var familyOrName: String?
    public var size: CGFloat
    public var weight: CGFloat
    public var traits: Traits

    public func makeCTFont() -> CTFont {
        if let name = familyOrName {
            return CTFontCreateWithName(name as CFString, size, nil)
        }
        return CTFontCreateUIFontForLanguage(.system, size, nil)
            ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
    }
}

/// 跨平台值类型内边距，替代 UIEdgeInsets / NSEdgeInsets。
public struct BSTextEdgeInsets: Hashable, Sendable {
    public var top: CGFloat
    public var left: CGFloat
    public var bottom: CGFloat
    public var right: CGFloat
    public static let zero = BSTextEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
}
```

**上移解耦策略汇总：**
- **`UIColor` / `UITraitCollection` → `BSTextColorToken` + `BSTextRenderContext`**：`BSTextRender` 提供 `UIColor.bs_token`（内部利用 `ObjectIdentifier` 或显式 `id` 包装 `resolvedColor(with:)`）与 `UITraitCollection.bs_appearanceContext` 桥接；`TextLayout+Drawing` 绘制期间直接调用 `resolver(context)`，无需再读取全局 `UITraitCollection.current`。
- **`BSLabel.bs` 与 `BSTextView.bs` 脱离 `BSTextBuilder.swift`**：分别移入 `Sources/BSTextRender/BSLabel+BSTextNamespace.swift` 与 `Sources/BSTextEditor/BSTextView+BSTextNamespace.swift`；`BSLabel.bs` 优先改为 `BSLabel` 内部私有存储属性（`expandState` / `asyncLayoutToken`），彻底消除 `objc_setAssociatedObject` 与 `import ObjectiveC`。
- **`TextUnarchiver` 白名单去耦合**：`BSTextCore` 默认仅注册 `Foundation` 与 Core 模型类；`BSTextRender` 与 `BSTextEditor` 通过幂等的一次性注册函数 `BSTextRenderBootstrap.registerArchiveClasses()` / `BSTextEditorBootstrap.registerArchiveClasses()` 注册 `UIColor`、`UIFont`、`UIImage`、`UIBezierPath`、`BSLabel`、`BSTextView`。

---

### 4.2 数据库与存储变更

**无数据库变更**（BSText 为纯客户端富文本框架，无服务端数据库与表结构）。

仅涉及以下仓库静态测试资产与 Apple 隐私清单目录归属调整：

| 表名 / 存储对象 | 变更类型 | 关键字段、索引与唯一约束 | 业务含义与读写归属 | 迁移、回填与回退兼容 |
| --- | --- | --- | --- | --- |
| `Sources/BSTextCore/PrivacyInfo.xcprivacy` | 路径迁移 | 标准 Apple Privacy Manifest（`NSPrivacyTracking = false`、`NSPrivacyCollectedDataTypes = []`、`NSPrivacyAccessedAPITypes = []`） | 跟随核心层随所有引用链自动打包，由 `BSTextCore` 唯一持有 | 需核对 `Package.swift` `.copy("PrivacyInfo.xcprivacy")` 与 `BSText.podspec` `resource_bundles` 名不冲突 |
| `Tests/BSTextSnapshotTests/__Snapshots__/` | 新增测试资产 | 离屏 RGBA 黄金图 PNG（按 `<TestCase>/<testName>@<scale>x_<style>.png` 命名） | 由 Snapshot 回归测试读取比对；仅在明确刷新基准时通过环境变量重录 | 不打入任何生产 Target 或 XCFramework 产物 |
| `Tests/BSTextTests/BSText.xcbaseline/` | 新增测试资产 | `XCTest` 性能基线 JSON/Plist（记录 10k 排版、100 条 Feed 缓存/非缓存、并发命中、50 次增量编辑与撤销） | 由 CI `PerfGate` 读取校验回归阈值 | 仅用于 CI 门禁，不影响生产包 |

---

### 4.3 配置、开关与关键规则

#### A. `Package.swift`（Swift 6.0 草案）

```swift
// swift-tools-version: 6.0
import PackageDescription

let swift6Settings: [SwiftSetting] = [
    .swiftLanguageMode(.v6)
]

let package = Package(
    name: "BSText",
    platforms: [
        .iOS(.v16)
        // 待确认：是否首发声明 .macOS(.v13), .visionOS(.v1)
    ],
    products: [
        // 推荐按需引入产品
        .library(name: "BSTextCore", targets: ["BSTextCore"]),
        .library(name: "BSTextRender", targets: ["BSTextRender"]),
        .library(name: "BSTextEditor", targets: ["BSTextEditor"]),
        .library(name: "BSTextSwiftUI", targets: ["BSTextSwiftUI"]),
        // 2.x 平滑过渡伞状产品
        .library(name: "BSText", targets: ["BSText"])
    ],
    targets: [
        .target(
            name: "BSTextCore",
            path: "Sources/BSTextCore",
            resources: [
                .copy("PrivacyInfo.xcprivacy")
            ],
            swiftSettings: swift6Settings,
            linkerSettings: [
                .linkedFramework("CoreText"),
                .linkedFramework("CoreGraphics")
            ]
        ),
        .target(
            name: "BSTextRender",
            dependencies: ["BSTextCore"],
            path: "Sources/BSTextRender",
            swiftSettings: swift6Settings,
            linkerSettings: [
                .linkedFramework("UIKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("ImageIO")
            ]
        ),
        .target(
            name: "BSTextEditor",
            dependencies: ["BSTextCore", "BSTextRender"],
            path: "Sources/BSTextEditor",
            swiftSettings: swift6Settings,
            linkerSettings: [
                .linkedFramework("UIKit"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .target(
            name: "BSTextSwiftUI",
            dependencies: ["BSTextCore", "BSTextRender", "BSTextEditor"],
            path: "Sources/BSTextSwiftUI",
            swiftSettings: swift6Settings,
            linkerSettings: [
                .linkedFramework("SwiftUI")
            ]
        ),
        .target(
            name: "BSTextCompat",
            dependencies: ["BSTextCore", "BSTextRender", "BSTextEditor"],
            path: "Sources/BSTextCompat",
            swiftSettings: swift6Settings
        ),
        // 伞状模块：仅含 @_exported import BSTextCore / BSTextRender / BSTextEditor / BSTextCompat
        .target(
            name: "BSText",
            dependencies: ["BSTextCore", "BSTextRender", "BSTextEditor", "BSTextCompat"],
            path: "Sources/BSTextUmbrella",
            swiftSettings: swift6Settings
        ),
        .testTarget(
            name: "BSTextCoreTests",
            dependencies: ["BSTextCore"],
            path: "Tests/BSTextCoreTests",
            swiftSettings: swift6Settings
        ),
        .testTarget(
            name: "BSTextUITests",
            dependencies: ["BSTextCore", "BSTextRender", "BSTextEditor", "BSTextSwiftUI", "BSTextCompat"],
            path: "Tests/BSTextUITests",
            swiftSettings: swift6Settings
        )
    ]
)
```

> 说明：`BSTextYYImage` 因依赖外部 `YYImage`（未官方维护 SPM 包），在 SPM 侧不硬加远端依赖，继续通过 `BSText.podspec` 的 `YYImage` Subspec 提供（或由需要 `YYImage` 的宿主按 `BSTextImageLoader` 协议粘贴 90 行适配器文件）。

#### B. `BSText.podspec` Subspecs 草案

```ruby
Pod::Spec.new do |spec|
  spec.name                  = 'BSText'
  spec.version               = '3.0.0'
  spec.platform              = :ios, '16.0'
  spec.ios.deployment_target = '16.0'
  spec.swift_version         = '6.0'
  spec.summary               = 'Modular high-performance asynchronous rich text framework for iOS'
  spec.homepage              = 'https://github.com/bruce286/BSText'
  spec.author                = { 'Geek Bruce' => 'a1049145827@hotmail.com' }
  spec.source                = { :git => 'https://github.com/bruce286/BSText.git', :tag => spec.version.to_s }
  spec.license               = { :type => 'MIT', :file => 'LICENSE' }
  # 保留 default_subspecs = 'Compat' 或 'All' 以兼容裸写 `pod 'BSText'`
  spec.default_subspecs      = 'Core', 'Render', 'Editor', 'Compat'

  spec.subspec 'Core' do |s|
    s.source_files = 'Sources/BSTextCore/**/*.swift'
    s.frameworks   = 'CoreText', 'CoreGraphics'
    s.resource_bundles = {
      'BSTextPrivacy' => ['Sources/BSTextCore/PrivacyInfo.xcprivacy']
    }
  end

  spec.subspec 'Render' do |s|
    s.dependency 'BSText/Core'
    s.source_files = 'Sources/BSTextRender/**/*.swift'
    s.frameworks   = 'UIKit', 'QuartzCore', 'ImageIO'
  end

  spec.subspec 'Editor' do |s|
    s.dependency 'BSText/Core'
    s.dependency 'BSText/Render'
    s.source_files = 'Sources/BSTextEditor/**/*.swift'
    s.frameworks   = 'UIKit', 'UniformTypeIdentifiers'
  end

  spec.subspec 'SwiftUI' do |s|
    s.dependency 'BSText/Core'
    s.dependency 'BSText/Render'
    s.dependency 'BSText/Editor'
    s.source_files = 'Sources/BSTextSwiftUI/**/*.swift'
    s.frameworks   = 'SwiftUI'
  end

  spec.subspec 'YYImage' do |s|
    s.dependency 'BSText/Render'
    s.dependency 'YYImage'
    s.source_files = 'Sources/BSTextYYImage/**/*.swift'
  end

  spec.subspec 'Compat' do |s|
    s.dependency 'BSText/Core'
    s.dependency 'BSText/Render'
    s.dependency 'BSText/Editor'
    s.source_files = 'Sources/BSTextCompat/**/*.swift', 'Sources/BSTextCompat/**/*.h'
  end
end
```

#### C. 淘汰手工 `Framework/BSText.xcodeproj` 与 XCFramework 流水线

- **移除对象**：删除手工维护的 `Framework/BSText.xcodeproj`、`Framework/BSText/Info.plist` 与仅含 60 行孤立用例的 `Framework/BSTextTests/BSTextTests.swift`。
- **替代机制**：需要二进制 `.xcframework` 分发的宿主，由 CI 执行基于 `Package.swift` 的标准命令构建（iOS 真机 `generic/platform=iOS` + 模拟器 `generic/platform=iOS Simulator`，开启 `BUILD_LIBRARY_FOR_DISTRIBUTION=YES` 与 `SKIP_INSTALL=NO`），经 `xcodebuild -create-xcframework` 合成每个产品的 `.xcframework` 并附加 SHA-256 校验文件发布至 GitHub Release。
- **App Extension 规则**：`BSTextCore`、`BSTextRender`、`BSTextEditor`、`BSTextCompat` 在 CI 中持续执行 `APPLICATION_EXTENSION_API_ONLY=YES` 构建校验；禁止引入直接编译期 `UIApplication.shared` 调用。

---

### 4.4 向后兼容

#### 2.x 接入方零编译中断升级路径

1. **伞状模块过渡（默认零改代码）**：保留 `BSText` Library Product（内部 `Sources/BSTextUmbrella/BSText.swift` 使用 `@_exported import` 导出 `BSTextCore` / `BSTextRender` / `BSTextEditor` / `BSTextCompat`）。2.x 宿主升级至 3.0 后，既有 `import BSText`、`bs_*` API 与 `@objc` 符号保持编译通过。
2. **按需轻量化迁移（推荐路径）**：
   - 仅需只读富文本标签/异步绘制/排版算高的模块：将依赖改为 `BSTextRender` 并把 `import BSText` 替换为 `import BSTextRender`（必要时 `import BSTextCore`）。
   - 需要富文本编辑器的模块：依赖 `BSTextEditor`。
   - 新业务推荐全部使用 `.bs` DSL 与值类型 `BSText*Style` DTO，不再新增 `bs_*` 与可变 `TextBorder`/`TextShadow` 调用。
3. **代码编译面裁剪测算（仅基于 commit `aa40266` 实测行数，不编造二进制 MB 数值）**：

| 宿主接入组合 | 引入 Swift 文件数 | 覆盖源码行数 | 相对 2.x 单巨石 (`24,368` 行) 源码编译面变化 |
| --- | ---: | ---: | --- |
| `BSText` 全量伞状包（含 `Compat`） | 40 | 24,368（分包前口径，拆出 UI 段后总量基本持平） | 0%（全量兼容 2.x 全部符号） |
| 仅 `BSTextCore`（纯排版/解析/归档，零 UIKit） | 19 | ~10,700（扣除拆出的 UI 扩展约 350 行） | 减少约 **56%** 源码行数，彻底移除 `UIKit`/`ImageIO`/`QuartzCore` 依赖 |
| `BSTextCore` + `BSTextRender`（只读 `BSLabel` 场景） | 28 | ~14,600（含从 Core 拆入的 UIKit 扩展） | 减少约 **40%** 源码行数，完全裁剪 `BSTextEditor`（10 文件 / 7,067 行）与 `BSTextCompat`（2 文件 / 2,480 行） |
| `BSTextCore` + `BSTextRender` + `BSTextEditor`（去掉 `Compat`） | 38 | ~21,900 | 减少约 **10%** 源码行数，移除 170 处 `@objc` `bs_*` 扩展与废弃 `StringExtension` |

> 体积与耗时实测方法：待 3.0-alpha 拆分分支就绪后，使用同一 Xcode 版本在空壳 Demo App（Release `-O`、`strip` 后）上分别链接 `BSText`（全量）与 `BSTextRender`（只读），记录 `__TEXT` 段增量（`size -m`）、`.ipa` 瘦身后差值与全量 `xcodebuild` 冷编译时间（`BuildTimingSummary`），实测结果再补入 Release Notes。

---

### 4.5 中间件相关改动

**无变更**。BSText 为纯客户端富文本与排版库，不涉及 RabbitMQ、Temporal、Redis 等任何服务端中间件。

---

### 4.6 业务埋点（可选）

**不涉及**。开源框架本身不集成任何业务埋点 SDK，亦不上报任何用户文本内容、剪贴板数据或设备标识。

---

## 5. 测试与验证

| 验证层级 | 重点验证场景与副作用隔离 |
| --- | --- |
| `BSTextCoreTests`（零 UIKit 逻辑自测） | 在无 `UIKit` 环境（或关闭 UIKit 导入的独立 Target）覆盖：`TextLayout` 排版与侧表零泄漏、`TextLayoutCache`、`.start/.middle/.end` 截断、BiDi 选区与 ZWJ Emoji 边界、`BSTextUndoStack`、`BSTextEntityParser`/`TextSimpleMarkdownParser` ReDoS 防护、`TextArchiver` `NSSecureCoding` 白名单、纯 Swift `matrix_invert` 与 `BSTextColorToken` 动态解析。外部依赖隔离：零 UIKit、零网络。 |
| `BSTextUITests` + 并发 TSan + 扩展合规 | 迁移现有 `Tests/BSTextTests/` 全部 8 个文件（3,011 行 / 85 SPM 用例）：覆盖 `BSLabel`/`BSTextView`、`TextAsyncLayer`、`BSTextDefaultImageLoader`（通过 `URLProtocol` 桩隔离外网）、剪贴板零读取（`UIPasteboard.withUniqueName()` 隔离系统剪贴板）、IME 组合输入、SwiftUI 封装与 `BSTextCompat` 兼容层。CI 执行 `-enableThreadSanitizer YES` 全量无竞争校验（仅跳过性能基准），以及 `APPLICATION_EXTENSION_API_ONLY=YES` 严格编译。 |
| 离屏 RGBA 黄金图 Snapshot 回归测试 | 在 `Tests/BSTextSnapshotTests/` 固定 `iOS Simulator` 机型/版本/缩放因子（如 `2x`/`3x`），采用纯 CoreGraphics 离屏 RGBA 位图渲染并与 `__Snapshots__/*.png` 逐像素比对（允许极小容差应对抗锯齿微小差异，例如单通道差值阈值或 SSIM 断言），覆盖：中英文混排、竖排 CJK + Emoji、BiDi 阿语、带边框/虚线/圆角背景、浮点描边、动态暗黑阴影、`.start/.middle/.end` 截断与自定义更高 `truncationToken`、图文混排。无外部网络副作用。 |
| `.xcbaseline` 性能基准门禁 | 将现有 `BSTextPerformanceBenchmarks.swift` 绑定 `.xcbaseline` 基线文件（覆盖 10k 字符冷排版、100 条 Feed 缓存/非缓存、并发缓存命中、10k 文档 50 次增量编辑与撤销/重做），在 CI 独立任务（关闭 TSan）中对比耗时与峰值内存回归百分比，超过容忍阈值（如均值劣化 > 20%）阻断合入。 |
| 打包与下游兼容验证 | CI 执行 `pod lib lint BSText.podspec --allow-warnings`（校验 6 个 Subspec 独立编译）、验证仅依赖 `BSTextRender` 的空壳 Demo 与仅 `import BSText` 的 2.x 兼容 Demo 均可零修改通过；**不适用**服务端 Staging 联调。 |

**验收标准：**

- 当在无 UIKit 依赖的独立 `BSTextCore` Target 下执行 `swift build --target BSTextCore` 与 `swift test --filter BSTextCoreTests` 时，编译与测试 100% 通过，且全 `Sources/BSTextCore/` 目录 `git grep -E "^import (UIKit|AppKit|SwiftUI|YYImage|ObjectiveC)"` 命中数为 **0**。
- 当使用 `swift-tools-version: 6.0` 与 `.swiftLanguageMode(.v6)` 编译全部 6 个 Target（含 `BSTextCompat` 与 `BSText` 伞状包）时，**0 error**、无新增未解释的 `@unchecked Sendable` / `nonisolated(unsafe)`。
- 当 2.x 既有业务工程仅把依赖版本切至 3.0 伞状包 `BSText`（保留原 `import BSText` 与 `bs_*` 调用）时，工程无需改动业务代码即可编译通过且原有单测全绿。
- 当只读富文本宿主仅依赖 `BSTextRender`（不依赖 `BSTextEditor` 与 `BSTextCompat`）时，成功使用 `BSLabel`、`TextLayout`、`BSTextImagePipeline` 与 `BSAttributedText` DSL，且编译器符号表中不存在 `BSTextView`、`TextEffectWindow`、`TextKeyboardManager`、`TextMagnifier`。
- 当在固定模拟器下故意改动任意下划线偏移/阴影亮度/截断位置 1px 后执行 Snapshot 回归测试时，测试精确失败并输出 diff 图像（或差异像素占比与定位）；恢复代码后全部黄金图 100% 通过。
- 当对 `Package.swift` 驱动的 XCFramework 流水线与 `APPLICATION_EXTENSION_API_ONLY=YES` 执行构建校验时，全部目标 **BUILD SUCCEEDED**，且 `BSText.podspec` 所有 Subspec 通过校验。

---

### 6. 发布顺序与回滚方案

- **发布顺序（渐进三步，不搞大爆炸切换）：**
  1. **阶段 A（`3.0.0-alpha.1`：物理拆目录 + 去 `Framework/BSText.xcodeproj` + 单一事实源）**：先在 `Sources/` 下完成 6 个目录迁移与 `BSText` 伞状导出，补齐 `BSTextCore` 解耦层与 `BSTextSnapshotTests` 黄金图基准（先用 2.0 `aa40266` 渲染结果作为黄金图锚点，确保分包重构零像素回归），同步下线 `Framework/BSText.xcodeproj`。
  2. **阶段 B（`3.0.0-beta.1`：Swift 6.0 语言模式 + CI 全门禁上线）**：切换 `swift-tools-version: 6.0` 与 `.swiftLanguageMode(.v6)`，收口 `BSTextEditMenuInteractionDelegate` 等剩余隔离警告；启用 `CoreCheck`、Snapshot、`TSan`、`ExtBuild`、`.xcbaseline` `PerfGate`、XCFramework 打包与 `pod lib lint` 全套 CI。
  3. **阶段 C（`3.0.0` GA：稳定发版与引导按需迁移）**：发布 GitHub Release（含各模块 XCFramework 与 SHA-256）及 CocoaPods 3.0.0；在 README 迁移指南中明确 `import BSText` 过渡方案与按需 `import BSTextRender` 轻量化指南，对 `BSTextCompat` 内旧 API 标注 `@available(*, deprecated, message: ...)`。

- **回滚与止损方案：**
  - 发布前在 `2.x` 分支保留 `2.0.x` 维护基线（基于 commit `aa40266`）。若 `3.0.0` 在下游集成后发现严重兼容缺陷或二进制/性能异常，下游可秒级锁回 `BSText 2.0.x` tag（零数据/存储格式破坏，无需回滚数据库或客户端本地缓存；`TextArchiver` 归档格式保持向后兼容）。
  - 若单个 Subspec（如 `BSText/YYImage`）或 Swift 6.0 严格模式在 Beta 阶段阻塞外部用户，可在 `Package.swift` 中独立回退目标文件的 `@preconcurrency` 标注或临时发 `3.0.x` patch，无需整体回退 6-Target 结构。

---

## 7. 可观测性与运维

BSText 为开源客户端库，无线上服务端指标、告警或生产后台运维入口；以下列出**工程研发期可观测性与发布运维体系**（明确为何无需新增运行时埋点/监控）：

| 类别 | 指标 / 日志 / 入口 | 用途、告警阈值与处理方式 |
| --- | --- | --- |
| CI 质量指标与门禁 | `CoreCheck`（零 UIKit grep）、`BSTextCoreTests`、`BSTextUITests`、`TSan`、`Snapshot`、`ExtBuild`、`pod lib lint` | 每次 PR 与 `master` push 自动触发；任一门禁失败（>0 error / >0 race / >0 pixel diff）阻断合并，维护者按失败 Target 归属定位修复 |
| 性能与体积跟踪 | `.xcbaseline`（10k 排版 / Feed 缓存 / 并发缓存 / 增量编辑）与 Release XCFramework 产物 `size` 报告 | CI 独立无 TSan 任务记录并归档每次发版的构建产物大小与基准耗时；均值劣化 > 20% 触发 PR 检查失败，由核心维护者排查热点回归 |
| 诊断与排障工具 | 既有 `TextDebugOption`（基线/框/字形可视化）与 `BSTextBridgeReport.droppedAttributeKeys` | 供宿主业务排查排版偏差与 `AttributedString` 桥接属性丢弃，无新增运行时日志污染 |
| 业务埋点 | 不涉及 | 纯开源客户端 UI/排版库，不接入埋点且严禁采集用户文本 |
| 运维 / 发布入口 | GitHub Actions Tag Release 工作流（输入 `v3.x.y` 自动执行全门禁 → 构建 XCFramework + SHA-256 → 发布 Release → 校验 podspec） | 替代手工 Xcode Archive / 打包，避免人为漏文件或版本号漂移；发版失败可重新触发同一 tag 或撤销 Draft Release |

> **M1 物理分层校准说明（已定稿）**：由于 `NSParagraphStyle`、`UIColor`、`UIFont`、`UIImage`、`UIBezierPath`、`UIEdgeInsets`、`UITextPosition`/`UITextRange`/`UITextSelectionRect`/`UITextLayoutDirection` 在 Apple SDK 中归属于 `UIKit`，M1 落地阶段将真正零 UIKit 的基础模型/Token/注册表/命名空间/CoreText 包装/实体检测/增量 Undo/纯数学工具落入 `Sources/BSTextCore/`；依赖 UIKit 的 2.x 既有渲染与布局类型落入 `Sources/BSTextRender/`（并通过 `@_exported import BSTextCore` 重导出，彻底隔离编辑器与兼容层）；编辑器交互与 SwiftUI/YYImage/Compat 分别落入独立 Target。最低系统版本锁定 `iOS 16.0+`，工具链锁定 `swift-tools-version: 6.0` + `.swiftLanguageMode(.v6)`。
