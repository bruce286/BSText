# BSText 3.0 总体架构演进蓝图与里程碑规划

> **规划基线**：`BSText` commit `aa40266`（2.x 全量治理后：生产代码 **43 文件 / 25,218 行**，单巨石 `BSText` Target **40 文件 / 24,368 行**，`BSTextSwiftUI` **2 文件 / 760 行**，`Adapters` **1 文件 / 90 行**；测试 **8 文件 / 3,011 行**；**672 处 `@objc`**、**31 处直接 `: NSObject`**（`git grep` 含间接子类共 41 行命中）、**45 处 `@unchecked Sendable`**、**12 处 `nonisolated(unsafe)`**）  
> **审校状态**：四份子 RFC（共 **1,612 行**）均已通过 `write-clear-docs` 1–7 节模板零缺项规范、跨方案口径对齐与本机 `iPhoneSimulator26.5.sdk` 头文件逐项核验；**代码仓库严格只读，未做任何改动**。

---

## 一、核心主线：为什么做 3.0，以及与 2.x 的本质区别

2.0 完成了「止血与防雷」（修复了安全漏洞、CoreText 侧表泄漏、剪贴板弹窗、IME 分裂和死链框架），但受制于 2.x 兼容壳，**它依然是“在 YYText 2015 单巨石地基上加护栏”**。3.0 的目标是一次**真正彻底的现代 Swift 6 重塑**：

1. **模块化瘦身（RFC-01）**：拆解单巨石 Target 为 6 个单向 DAG Target，核心排版层 `BSTextCore` 零 `UIKit` 依赖，消除手工 `Framework/BSText.xcodeproj` 三轨漂移。
2. **真并发与值语义（RFC-02）**：以单一不可变 CoW 值模型取代可变 `NSObject` 引用对象，杜绝 `NSAttributeDictionary` interning 跨串篡改和闭包泄漏，在 `.swiftLanguageMode(.v6)` 下清零 **45 处 `@unchecked Sendable` + 12 处 `nonisolated(unsafe)`**，并落地跨端可 JSON 持久化的 `BSTextDocument: Codable`。
3. **高清长图文与万字流畅编辑（RFC-03）**：用不可变 `BSLayoutSnapshot` + **段落级增量排版引擎**解决万字文档每次按键 $O(N)$ 卡顿；用**视口条带瓦片渲染**替代 2.x 的降采样变糊方案（如 `390×20,000pt @3x` 显存从 `280.8 MB` 压至 `20.6 MB` 且保持 100% 原生清晰度）。
4. **告别自绘窗口栈、拥抱原生体验（RFC-04）**：彻底退役 `TextEffectWindow`、`TextMagnifier`、`TextKeyboardManager` 私有类名探测（共 1,880 行），切换至系统原生 `UITextInteraction` + `UIEditMenuInteraction` + `UITextSelectionDisplayInteraction` + `keyboardLayoutGuide`，并交付支持 `@Environment`、`@FocusState` 与 `@ViewBuilder` 内联视图附件的二代 SwiftUI 组件。

---

## 二、3.0 目标 6-Target 全局架构图

```mermaid
flowchart TB
    subgraph CoreLayer["零 UIKit 纯跨平台核心 (Foundation + CoreText + CoreGraphics)"]
        Core["BSTextCore<br/>值类型属性 / BSTextDocument Codable /<br/>BSLayoutSnapshot / 段落增量排版 / 空间索引"]
    end

    subgraph PlatformUI["iOS 16+ 现代渲染与交互层 (@MainActor UI 边界)"]
        Render["BSTextRender<br/>双模异步渲染 (单图 + 视口瓦片) /<br/>Structured Concurrency 调度 / BSLabel / 图片管线"]
        Editor["BSTextEditor<br/>共享状态协调器 / UITextInteraction /<br/>UIEditMenuInteraction / keyboardLayoutGuide /<br/>IME 安全增量解析与无障碍转子"]
        SUI["BSTextSwiftUI<br/>BSText & BSTextEditor (二代封装) /<br/>@Environment / @FocusState / Overlay 内联附件"]
        YY["BSTextYYImage<br/>可选 YYImage 独立适配器"]
    end

    subgraph Legacy["平滑过渡兼容层 (独立可选)"]
        Compat["BSTextCompat<br/>2.x @objc / bs_* / TextArchiver 只读迁移器"]
        Umbrella["BSText (伞状过渡产品)"]
    end

    Render --> Core
    Editor --> Render
    SUI --> Editor
    YY --> Render
    Compat --> Editor
    Umbrella --> Compat
```

---

## 三、四大核心 RFC 文档导航

| 编号 | 方案文档（点击打开完整 1–7 节方案） | 主责领域 | 核心交付物与亮点 |
| :--- | :--- | :--- | :--- |
| **RFC-01** | [bstext_3_0_rfc01_modular_packaging.md](./rfc-01-modular-packaging.md)（602 行） | 模块化分包与工程构建 | 43/43 源文件零遗漏迁移映射、`Package.swift` (Swift 6.0) 单一事实源、XCFramework 流水线、RGBA 黄金图 Snapshot 与 `.xcbaseline` 门禁 |
| **RFC-02** | [bstext_3_0_rfc02_value_model_swift6.md](./rfc-02-value-model-swift6.md)（332 行） | 值模型、Swift 6 并发与文档协议 | 45 处 `@unchecked Sendable` + 12 处 `nonisolated(unsafe)` 逐项清零表、`BSAttachmentID` + `BSHighlightAction` 剥离、`AttributeScopes.BSTextAttributes`、`BSTextDocument` Schema v1 与 2.x 只读迁移 |
| **RFC-03** | [bstext_3_0_rfc03_layout_tiled_engine.md](./rfc-03-layout-tiled-engine.md)（342 行） | 排版渲染内核与并发调度 | 真不可变 `BSLayoutSnapshot`、`BSParagraphLayoutEngine` 增量重排、单图 + `256 pt` 视口条带瓦片双模渲染、有界 Swift Concurrency 执行器、`OSSignposter` (iOS 15+) 观测 |
| **RFC-04** | [bstext_3_0_rfc04_modern_editor_swiftui.md](./rfc-04-modern-editor-swiftui.md)（336 行） | 原生交互底座、无障碍与 SwiftUI | 退役 `TextEffectWindow`/`TextMagnifier`/`TextKeyboardManager`（1,880 行）、原生 `UITextInteraction` / `UITextSelectionDisplayInteraction` (iOS 17+) / `keyboardLayoutGuide` (iOS 15+)、`UIAccessibilityCustomRotor` 与二代 `@ViewBuilder` 内联附件 |

---

## 四、分阶段实施里程碑（M1 → M4）

```mermaid
flowchart LR
    D["M0: 拍板 5 项决策<br/>统一跨 RFC 命名"] --> M1["M1: 拆包与 CI 黄金图基线<br/>(RFC-01 落地)"]
    M1 --> M2["M2: 纯值模型与 Swift 6 清零<br/>(RFC-02 落地)"]
    M2 --> M3["M3: 增量排版与视口瓦片引擎<br/>(RFC-03 落地)"]
    M3 --> M4["M4: 原生交互底座与二代 SwiftUI<br/>(RFC-04 落地 + 3.0.0 RC)"]
```

| 里程碑 | 对应 RFC | 关键交付与准出硬门禁 |
| :--- | :--- | :--- |
| **M0 — 决策冻结** | 总纲 | 拍板下方第五节 5 项跨 RFC 决策；冻结 `BSTextCore` 公开类型统一命名（消除重叠命名） |
| **M1 — 工程与边界** | RFC-01 | 完成 6-Target 分包与 `Package.swift` 单一事实源；建立离屏 RGBA 黄金图 Snapshot 与 `.xcbaseline` 回归基线；`BSTextCore` 零 `UIKit` + `APPLICATION_EXTENSION_API_ONLY=YES` 绿灯 |
| **M2 — 值模型与并发** | RFC-02 | 交付 CoW `BSTextAttributes` / `BSTextDocument` (Schema v1) / `BSTextLegacyMigrator`；全库切换 `.swiftLanguageMode(.v6)` 并达成 `@unchecked Sendable` 与 `nonisolated(unsafe)` 清零目标（按 M0 决策执行） |
| **M3 — 引擎升级** | RFC-03 | 交付 `BSLayoutSnapshot`、`BSParagraphLayoutEngine`、双模条带瓦片渲染器与 Swift Concurrency 调度器；通过万字编辑帧率基准、`390×20,000pt @3x` 显存预算（`≤ 32 MB` 单容器）与 TSan 零竞争验收 |
| **M4 — 原生体验发布** | RFC-04 | 退役自绘窗口交互栈；落地原生 `UITextInteraction` / `UIKeyboardLayoutGuide` / 分段无障碍与 `UIAccessibilityCustomRotor` / 二代 `BSText` & `BSTextEditor` SwiftUI 组件；通过 iPad Stage Manager / Scribble / 外接键盘真机验证与 2.x 兼容迁移测试后发布 `3.0.0` |

---

## 五、动工前必须由你拍板的 5 项关键决策

在启动 M1 编码前，请确认以下跨 RFC 核心取舍（其余细粒度参数见各子 RFC 第 1 节「待确认事项」表）：

| # | 决策项 | 推荐选项（当前 RFC 默认假设） | 备选方案 | 影响范围 |
| :--- | :--- | :--- | :--- | :--- |
| **1** | **`CTLine` / `CTTypesetter` 并发边界策略**（RFC-02 与 RFC-03 唯一核心分歧） | **方案 A（务实推荐）**：允许极薄不可变句柄 `BSImmutableCTLine: @unchecked Sendable` 封装已冻结的 CoreText 对象（绘制零重算，仅此 1 处有严格不变量证明的例外） | **方案 B（极致纯洁）**：严格要求全库非 Compat 代码 **0 `@unchecked Sendable`**，瓦片绘制期按段重建 `CTLine`（每瓦片增加约 15–25% CPU） | RFC-02 / RFC-03 |
| **2** | **跨 RFC 重叠类型命名收口** | 统一采用：`BSTextColorToken`、`BSTextFontDescriptor`、`BSTextRenderContext`（合并 RFC-01 `BSTextRenderContext` 与 RFC-03 `BSTextRenderContext`）、`BSTextColorPalette` | 按 `BS*` 短前缀统一或保留各自独立类型 | RFC-01 / 02 / 03 |
| **3** | **最低系统版本与平台声明** | 锁定 **`iOS 16.0+`**（直接解锁 `OSAllocatedUnfairLock`、`UIEditMenuInteraction`、`SwiftUI.Layout`/`sizeThatFits`）；`BSTextCore` 首发保持 CI 仅验 iOS + 零 UIKit 编译校验 | 下探至 `iOS 15.0`（须维护 `UIMenuController` 与 `NSLock` 分支）；或首发声明 `.macOS(.v13)` / `.visionOS(.v1)` 纳入 CI | 全部 RFC |
| **4** | **2.x 兼容性与分发策略** | 保留 `BSText` 伞状过渡产品与 `BSText.podspec` CocoaPods 发布；`BSTextCompat` 在 3.0.x 保留只读 `TextArchiver` 迁移器，3.2 移除；二代 SwiftUI 组件占用 `BSText` / `BSTextEditor` 名称 | 彻底砍掉 CocoaPods 或移除 `BSText` 伞状包名；SwiftUI 组件改为 `BSRichText` / `BSRichTextEditor` 避让 | RFC-01 / 02 / 04 |
| **5** | **性能预算与默认无障碍行为** | 视口条带默认 `256 pt` / 单容器 `32 MB` / 全局 `64 MB` / 默认 `8bpc`（显式开启广色域时翻倍扣费）；存在交互高亮时默认开启分段无障碍（纯静态文本保持单元素） | 瓦片改 `512 pt` 或低内存设备动态降为 `16 MB`；保持 2.x 默认 `prefersSegmentedAccessibility = false` | RFC-03 / 04 |

> [!TIP]
> 建议下一步：你在回复中只需给出这 5 项决策的偏好（例如“全部按推荐选项”或单独指出要改的项），我就可以先帮你把这 4 份 RFC 沉淀进仓库 `docs/plans/` 并按 M1 里程碑正式开工。

> **M1 物理分层校准说明（已定稿）**：由于 `NSParagraphStyle`、`UIColor`、`UIFont`、`UIImage`、`UIBezierPath`、`UIEdgeInsets`、`UITextPosition`/`UITextRange`/`UITextSelectionRect`/`UITextLayoutDirection` 在 Apple SDK 中归属于 `UIKit`，M1 落地阶段将真正零 UIKit 的基础模型/Token/注册表/命名空间/CoreText 包装/实体检测/增量 Undo/纯数学工具落入 `Sources/BSTextCore/`；依赖 UIKit 的 2.x 既有渲染与布局类型落入 `Sources/BSTextRender/`（并通过 `@_exported import BSTextCore` 重导出，彻底隔离编辑器与兼容层）；编辑器交互与 SwiftUI/YYImage/Compat 分别落入独立 Target。最低系统版本锁定 `iOS 16.0+`，工具链锁定 `swift-tools-version: 6.0` + `.swiftLanguageMode(.v6)`。
