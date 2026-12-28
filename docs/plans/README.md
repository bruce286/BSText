# BSText 3.0 架构演进规划文档索引

本目录记录 BSText 3.0 架构演进路线图与四份设计 RFC，所有文档均基于 commit `aa40266`（2.0 全量治理基线）代码实测口径定稿。

## 文档索引

| 文档 | 说明 | 对应里程碑 | 状态 |
| --- | --- | --- | --- |
| [bstext-3.0-master-roadmap.md](./bstext-3.0-master-roadmap.md) | 总体架构蓝图、6-Target 依赖图、M1–M4 里程碑与关键决议 | M0–M4 | 已定稿 |
| [rfc-01-modular-packaging.md](./rfc-01-modular-packaging.md) | 多 Target 模块化分包、零 UIKit `BSTextCore`、单一事实源构建与黄金图门禁 | M1 | 已落地验证（M1 完成） |
| [rfc-02-value-model-swift6.md](./rfc-02-value-model-swift6.md) | 不可变 CoW 值模型、Swift 6 严格并发清零、`BSTextDocument` Schema v1 | M2 | 已落地验证（M2 完成） |
| [rfc-03-layout-tiled-engine.md](./rfc-03-layout-tiled-engine.md) | 不可变 `BSLayoutSnapshot`、段落增量排版与 `256 pt` 视口条带瓦片引擎 | M3 | 已落地验证（M3 完成） |
| [rfc-04-modern-editor-swiftui.md](./rfc-04-modern-editor-swiftui.md) | 原生 `UITextInteraction`/`keyboardLayoutGuide` 底座、无障碍转子与二代 SwiftUI | M4 | 已落地验证（M4 / 3.0.0 GA 完成） |

## 5 项已拍板架构决议（全部按推荐方案定稿）

1. **`CTLine` / `CTTypesetter` 并发边界**：采用极薄不可变句柄 `BSImmutableCTLine: @unchecked Sendable` 封装冻结 CoreText 对象，其余新增类型保持 **0 `@unchecked Sendable`**。
2. **跨 RFC 统一命名**：`BSTextColorToken`、`BSTextFontDescriptor`、`BSTextRenderContext`、`BSTextColorPalette`、`BSTextEdgeInsets`、`BSImmutableCTLine`。
3. **最低系统版本与语言模式**：锁定 **`iOS 16.0+`**、`swift-tools-version: 6.0`、`.swiftLanguageMode(.v6)`；`BSTextCore` 通过零 UIKit 编译校验保障跨平台演进。
4. **2.x 兼容性与分发**：保留 `BSText` 伞状过渡产品与 `BSText.podspec`（6 个 Subspec）；淘汰手工 `Framework/BSText.xcodeproj`，改走 `Package.swift` 单一事实源 + XCFramework 自动化流水线。
5. **性能预算与无障碍默认行为**：视口条带默认 `256 pt` / 单容器 `32 MB` / 全局 `64 MB` / 默认 `8bpc`；存在交互高亮时默认启用分段无障碍，纯静态文本保持单元素。

## M1 物理分层校准说明

由于 `NSParagraphStyle`、`UIColor`、`UIFont`、`UIImage`、`UIBezierPath`、`UIEdgeInsets`、`UITextPosition` / `UITextRange` / `UITextSelectionRect` / `UITextLayoutDirection` 在 Apple SDK 中归属于 `UIKit`，M1 阶段采取以下务实物理分层：

- **`Sources/BSTextCore/`**：严格零 `UIKit`/`AppKit`/`SwiftUI`/`YYImage`/`ObjectiveC`（仅 `Foundation`、`CoreText`、`CoreGraphics`、`os`），承载 Token/Descriptor/RenderContext、注册表、命名空间、CoreText 包装、实体检测、增量 Undo 与纯数学工具。
- **`Sources/BSTextRender/`**：`@_exported import BSTextCore`，承载依赖 UIKit 的 2.x 渲染/排版/解析/DSL/异步绘制与图片管线，完全隔离编辑器（`BSTextView` 等）与兼容层。
- **`Sources/BSTextEditor/`**：承载 `BSTextView`、选择/放大镜/键盘/窗口交互与剪贴板扩展（修复 `BSTextEditMenuInteractionDelegate` 的 Swift 6 `@MainActor` 隔离）。
- **`Sources/BSTextSwiftUI/`**：`BSLabelView` 与 `BSTextViewWrapper`（明确限定 `BSTextRender.BSLabel` / `BSTextEditor.BSTextView`）。
- **`Sources/BSTextYYImage/`**：独立可选 `YYImage` 适配器。
- **`Sources/BSTextCompat/`**：2.x `@objc` / `bs_*` 扩展与废弃 `StringExtension` 转发层（底层复用 `BSTextRender` 的 `package _bs_*` helper，零重复逻辑）。
- **`Sources/BSTextUmbrella/`**：`BSText` 过渡伞状模块（`@_exported import` 上述主模块）。

## 里程碑追踪

| 里程碑 | 目标范围 | 状态 |
| --- | --- | --- |
| M0 | 冻结 5 项跨 RFC 决策与命名规范 | 已完成 |
| M1 | 6-Target + 伞状模块落地、`Package.swift` Swift 6.0、黄金图 Snapshot、淘汰 `Framework/BSText.xcodeproj` | 已完成（六重门禁全绿） |
| M2 | 纯 CoW 值模型、`BSTextDocument` Schema v1、全库 `@unchecked Sendable` 收敛 | 已完成（六重门禁全绿） |
| M3 | `BSLayoutSnapshot`、段落级增量排版、条带瓦片双模渲染与 `OSSignposter` 观测 | 已完成（六重门禁全绿，`c770ed9`） |
| M4 | 退役自绘窗口交互栈、原生 `UITextInteraction`/`keyboardLayoutGuide`、二代 SwiftUI（`BSRichText` / `BSRichTextEditor`）与 `3.0.0` GA | 已落地（待门禁验收） |
