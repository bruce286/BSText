# BSText 3.0 RFC-04：现代 iOS 原生文本交互底座、统一无障碍容器与二代 SwiftUI 深度集成技术方案

| 关联 Issue | BSText 3.0 / RFC-04 | 方案状态 | 已落地验证（M4 / 3.0.0 GA 完成） |
| --- | --- | --- | --- |
| **负责人** | @editor-uikit | **涉及端** | iOS（Swift Package / Xcode Framework，最低 `iOS 16.0+`） |
| **PRD 链接** | 不适用（开源框架架构演进 RFC） | **设计稿** | 不适用（无 UI 视觉改版，交互行为对齐系统 `UITextView` / `SwiftUI.Text`） |

---

## 1. 摘要

**核心结论**：本方案面向 `BSText 3.0`（工具链 `swift-tools-version: 6.0`、`.swiftLanguageMode(.v6)`、最低 `iOS 16.0+`），覆盖 `BSTextEditor` 与 `BSTextSwiftUI`（以及 `BSTextCompat` 兼容层），**不改动**服务端与后端协议、不涉及 `BSTextYYImage` 图片解码实现、也不重复设计 RFC-02 的值类型属性模型或 RFC-03 的 `BSLayoutSnapshot` 排版与视口瓦片算法。核心路线是**彻底退役**沿袭自 2015 年 YYText 时代的自绘窗口交互栈（`TextEffectWindow`、`TextMagnifier`、`TextKeyboardManager` 私有类名探测），全面切换至 `UITextInteraction` + `UIEditMenuInteraction`（iOS 16+）+ `UITextSelectionDisplayInteraction`（iOS 17+ 渐进增强，iOS 16 轻量光标层兜底）+ `UIView.keyboardLayoutGuide`；同时通过共享状态协调器收敛 `BSLabel` 与 `BSTextView` 的重复状态同步逻辑，将 `textParser` 改造为「IME `markedTextRange` 组合期冻结、提交期仅对脏段落增量解析」管线，基于 RFC-03 侧表默认提供一等公民无障碍容器（虚拟焦点树 + `UIAccessibilityCustomRotor`）与单次缩放 Dynamic Type 曲线，并交付原生级二代 SwiftUI 组件 `BSText` 与 `BSTextEditor`（含 `@Environment`、`@FocusState`、基线对齐与 `@ViewBuilder` 内联 SwiftUI 视图附件）。关键取舍是在 iOS 16 上保留无私有 API 的轻量原生光标视图兜底、对 2.x API 仅通过 `BSTextCompat` 做单向适配桥接，并在默认无障碍行为上提供可回退开关以平滑迁移存量宿主 App。

**待确认事项（定稿前清零或明确假设）：**

| 待确认问题 | 当前假设 / 备选方案 | 确认人 | 结论 |
| --- | --- | --- | --- |
| `BSTextLabel` 在 3.0 是否默认开启分段无障碍（`isAccessibilityElement = false` 并暴露独立链接焦点） | 默认开启分段无障碍（当且仅当存在交互高亮或自定义语义附件时拆分为虚拟元素，纯静态文本仍保持单元素以减少 VoiceOver 滑动次数）；备选为保持 2.x `prefersSegmentedAccessibility = false` 默认值 | @架构评审 / @无障碍负责人 | 已确认（按推荐方案定稿） |
| `BSTextEditor` 是否内置 Markdown / Mention 实时语法解析器作为默认依赖 | 默认 `incrementalParser = nil`，由宿主按需注入 `BSTextIncrementalParser` 实例（保持核心编辑器零解析开销） | @架构评审 | 已确认并落地（默认 `nil`） |
| `TextEffectWindow`、`TextMagnifier`、`TextKeyboardManager` 在 `BSTextCompat` 中是直接移除还是保留 `@available(*, deprecated)` 空壳/旧实现 | 推荐直接从 `BSTextEditor` 移除，在 `BSTextCompat` 中提供 `@available(*, deprecated)` 迁移 stub（编译期引导切换至 `keyboardLayoutGuide` / `UITextInteraction`），避免继续携带私有类名探测与 `window.layer.render` 风险 | @架构评审 / @兼容负责人 | 已确认并落地（`BSTextLegacyInteractionCompat.swift` 零窗口 stub） |
| iOS 16（非 iOS 17+）下 `BSTextView` 选择手柄（Grabber）拖拽放大镜交互策略 | iOS 17+ 全权交由 `UITextSelectionDisplayInteraction` + 系统原生放大镜；iOS 16 使用 `UITextInteraction(.editable)` 自带系统手势与选择视图驱动（不再自绘 `TextMagnifier`），具体外观差异在真机验证后冻结 | @iOS 开发 / @QA | 已确认并落地（iOS 17+ 原生展示交互 + iOS 16 `BSCaretFallbackView`） |
| 二代 SwiftUI 组件最终公开类型名是否占用 `BSText`（与模块名 `BSTextCore` 无冲突，但与 2.x 模块名 `BSText` 同名） | 在 3.0 新 6-Target 命名下已无名为 `BSText` 的 Module，建议组件命名为 `BSText` 与 `BSTextEditor`；若 `BSTextCompat` 仍导出 `BSText` 命名空间，则备选命名为 `BSTextView` / `BSRichText` 与 `BSRichTextEditor` | @架构评审 / @SwiftUI 负责人 | 为保障 `BUILD_LIBRARY_FOR_DISTRIBUTION=YES` `.swiftinterface` 与 CocoaPods `BSText` / SwiftPM `BSTextEditor` 模块名零遮蔽，正式定名为 `BSRichText` 与 `BSRichTextEditor`（不保留同名顶层 `BSText` / `BSTextEditor` `typealias`） |

**TODO（技术评审会议上记录的待办事项）：**

| TODO | 修改方案 | 确认人 | 结论 |
| --- | --- | --- | --- |
| 待评审后补充 | 暂无 | @架构评审 | 待处理 |

---

## 2. 背景与问题

- **一句话背景与核心问题**：BSText 2.0 虽已完成阶段 1/2 安全与并发止血（修复了 IME `_markedTextRange` 双字段分裂、剪贴板隐私弹窗、强解包崩溃与 SwiftUI 重入），但编辑器与交互底座仍停留在 2015 年自绘窗口范式，与现代 iOS 16–26 系统交互、iPadOS Stage Manager 多窗口、Apple Pencil Scribble、VoiceOver 焦点导航及 SwiftUI 布局/焦点协议存在代际断层。
- **系统现状与约束表**（基于 commit `aa40266` 只读实测，生产代码共 **43 文件 / 25,218 行**）：

| 现状 / 既有实现 | 对本需求的影响与约束 |
| --- | --- |
| 自绘窗口交互栈规模庞大且高度耦合：`TextEffectWindow.swift`（503 行）、`TextMagnifier.swift`（389 行）、`TextKeyboardManager.swift`（577 行）、`TextSelectionView.swift`（411 行），合计 **1,880 行** | `TextEffectWindow.swift:459` 每帧调用 `window.layer.render(in: context)` 做全屏 CPU 软渲染，在 `CAMetalLayer`/视频/SwiftUI 材质/模糊层上失真且严重掉帧；`TextKeyboardManager.swift:160,317-367` 硬编码私有类名长度与前后缀（`UIRemoteKeyboardWindow`、`UIInputSetContainerView`、`UIInputSetHostView`），在浮动/拆分键盘及新系统版本中随时失效；均不支持原生放大镜、Scribble 与外接键盘快捷键 |
| 仓库零接入 `UITextInteraction`、`UITextSelectionDisplayInteraction`、`UIScribbleInteraction`、`UIKeyCommand` 与 `UIKeyboardLayoutGuide`（`git grep` 实测 0 命中）；仅在 `BSTextView+Interaction.swift:473-501,1438-1449` 接入 iOS 16+ `UIEditMenuInteraction`（且仍以 `AnyObject?` 存储兼容 iOS 13） | 3.0 将最低版本提升至 `iOS 16.0+` 后，可彻底去除 `UIMenuController` 兼容分支与 `AnyObject?` 类型擦除，直接构建原生交互体系 |
| `BSTextView` 4 文件合计 **4,702 行**（`BSTextView.swift` 2,160 行、`BSTextView+Interaction.swift` 1,453 行、`BSTextView+TextInput.swift` 621 行、`BSTextView+Editing.swift` 468 行），`BSLabel.swift` **1,924 行**；两者各自维护重复的 `_text`/`_font`/`_textColor`/`_attributedText`/`innerText` 双向同步状态机 | 属性写入容易出现状态漂移、不可变快照漏拷贝与撤销栈误清空；在 UIKit/编辑器文件内仍残留 **7 处 `@unchecked Sendable`**（`BSLabel.swift:1190,1195,1738`、`BSTextView.swift:2150`、`BSTextUndoManager.swift:12`、`TextDebugOption.swift:28,35`）与 **10 处 `nonisolated(unsafe)`**（`BSLabel.swift:798`、`BSTextView.swift:868-870,885-889`、`TextKeyboardManager.swift:17`、`TextSelectionView.swift:244-245`） |
| `BSTextView+Editing.swift:226-240` `_parseText()` 虽在阶段 1 增加了 `if _markedTextRange != nil { return false }` 防护，但提交期仍对整篇 `_innerText` 全量执行 `textParser.parseText`；`BSTextUndoManager.swift`（281 行）仅按编辑触发保存快照差量，缺乏基于输入停顿/分词边界的事务合并 | 万字长文档每次按键或输入法上屏均触发全量扫描与全量 `TextLayout` 重建（$O(N)$），输入卡顿且逐字撤销粒度过碎 |
| 无障碍支持仅做到基础级：`BSLabel.swift:1235,1511-1565` 默认 `prefersSegmentedAccessibility = false`（整段单一元素），`BSTextView.swift:1354-1392` 仅提供 `accessibilityValue` 与 `accessibilityCustomActions`；全库 **0 处 `UIAccessibilityCustomRotor`** | VoiceOver 用户无法通过「链接」转子快速跳转到富文本内可点击区域，也无法默认逐段聚焦高亮/交互附件 |
| 现有 `BSTextSwiftUI` 2 文件合计 **760 行**（`BSLabelView.swift` 477 行、`BSTextViewWrapper.swift` 283 行）：未接入 `@Environment(\.font)`、`@Environment(\.dynamicTypeSize)`、`@FocusState`、`firstTextBaseline`/`lastTextBaseline` 基线对齐与 `@ViewBuilder` 内联原生 SwiftUI 附件；注意 SwiftUI 未公开 `EnvironmentValues.foregroundStyle` 键，文本默认色须通过显式 modifier 或 `UIColor.label` / `Color.primary` 语义色解析 | 现有 wrapper 仍停留在「UIKit 套壳」层面，与原生 `SwiftUI.Text` / `TextEditor` 的布局、焦点和动态字体体验差距明显 |
| `BSLabel.swift:1270` 与 `BSTextView.swift:1235` 均重复实现 Dynamic Type 缩放逻辑；`TextContainerView.swift`（198 行）与 `TextInput.swift`（320 行）依赖可变 `TextLayout` / `UITextPosition` 持有主线程状态 | 与 RFC-03 `BSLayoutSnapshot`（纯 `Sendable` 不可变值快照）对接时，必须重构 `UITextInput` 几何查询与 `TextContainerView` 附件托管职责 |
| 跨模块统一 6-Target 蓝图已确定：`BSTextCore`、`BSTextRender`、`BSTextEditor`、`BSTextSwiftUI`、`BSTextYYImage`、`BSTextCompat` | 本 RFC 严格遵循依赖方向：`BSTextSwiftUI -> BSTextEditor -> BSTextRender -> BSTextCore`；`BSTextCompat` 独立承载 2.x 遗留 API 桥接 |

---

## 3. 目标与非目标

### 3.1 目标

1. **交互底座全面原生化（`BSTextEditor`）**：彻底移除 `TextEffectWindow`、`TextMagnifier`、`TextKeyboardManager` 对自绘窗口与私有类名的依赖；交付基于 `UITextInteraction`（`.editable` / `.nonEditable`）+ `UIEditMenuInteraction`（iOS 16+）+ `UITextSelectionDisplayInteraction`（iOS 17+，iOS 16 轻量光标视图兜底）+ `UIView.keyboardLayoutGuide` 的现代 `BSTextView` 交互架构，天然支持原生放大镜（兼容 Metal/SwiftUI 材质）、iPadOS Stage Manager 多窗口/浮动键盘、外接键盘快捷键（`UIKeyCommand`）、Apple Pencil Scribble（`UIScribbleInteraction`）与系统听写。
2. **编辑器状态机收口与 IME 安全增量管线（`BSTextEditor`）**：抽离 `BSLabel` 与 `BSTextView` 共享的 `@MainActor` 状态协调器（`BSTextContentCoordinator`），消除重复双向同步状态机；实现「`markedTextRange` 组合期冻结解析 → `unmarkText()` 提交期仅对脏段落运行 `BSTextIncrementalParser` → 基于分词/停顿窗口合并的增量撤销栈」，并清理本层全部 **7 处 `@unchecked Sendable` 与 10 处 `nonisolated(unsafe)`**。
3. **默认一等公民无障碍与统一 Dynamic Type（`BSTextEditor`）**：基于 RFC-03 的 `BSHighlightRegion` 与 `BSAttachmentPlacement` 侧表自动生成虚拟无障碍元素树与 `UIAccessibilityCustomRotor`（支持按链接/交互附件跳转），并收口单一 `BSDynamicTypeScaler` 曲线确保混排富文本单次精准缩放。
4. **二代 SwiftUI 原生组件（`BSTextSwiftUI`）**：交付面向 `iOS 16.0+` 的 `BSText`（只读富文本）与 `BSTextEditor`（可编辑富文本）组件，完整支持 `@Environment` 传播（`font`、`lineLimit`、`multilineTextAlignment`、`dynamicTypeSize`、`layoutDirection`、`colorScheme`、`displayScale`）、`@FocusState` 双向绑定、`firstTextBaseline`/`lastTextBaseline` 基线对齐，以及 `@ViewBuilder` 内联原生 SwiftUI `View` 附件（基于 `BSAttachmentPlacement` 几何锚点 Overlay 托管，零 `UIHostingController` 塞入 CoreText 属性字典）。
5. **可观测性、零 App Extension 违规与平滑迁移**：全链路通过 `APPLICATION_EXTENSION_API_ONLY=YES` 与 Swift 6 严格并发编译，提供清晰 `BSTextCompat` 弃用迁移路径与可量化验收标准。

### 3.2 非目标

1. 不重新设计 RFC-02 的纯值类型属性模型（`BSTextAttributes`、`BSAttachmentSpec`、`BSHighlightSpec`）或 `BSTextDocument` Codable Schema；本 RFC 直接消费其公开契约。
2. 不重新设计 RFC-03 的 `BSLayoutSnapshot` 内部排版算法、段落级 `CTTypesetter` 缓存数据结构、视口瓦片渲染器（Viewport Tiling）或有界 Swift 并发渲染执行器；本 RFC 仅定义 `UITextInput` / SwiftUI 与 RFC-03 快照的对接契约。
3. 不支持 `iOS 15` 及更低版本；不保留 `UIMenuController` 兼容代码。
4. 不实现富文本内置所见即所得工具栏 UI（如粗体/斜体浮动格式化栏、色板弹窗）或完整 Markdown AST 语法编辑器产品形态，仅提供可扩展的 `BSTextIncrementalParser` 协议与 `UIKeyCommand` 快捷键钩子。
5. 不涉及 `BSTextYYImage` 解码适配器与任何服务端/数据库/网络协议改造。
6. 不改动 2.x 时期 `BSLabel` / `BSTextView` 的历史归档二进制兼容策略（由 RFC-02 `4.2` 与 `BSTextCompat` 统一承接）。

---

## 4. 方案设计

### 4.1 核心流程与时序

#### 4.1.1 现代 `BSTextEditor` 与 `BSTextSwiftUI` 分层架构图

```mermaid
flowchart TD
    subgraph SwiftUI["BSTextSwiftUI (iOS 16+)"]
        BSTextSUI["BSText (只读富文本)"]
        BSEditorSUI["BSTextEditor (可编辑富文本)"]
        EnvBridge["Environment + FocusState + Baseline Guides"]
        OverlayHost["InlineAttachmentOverlayHost (@ViewBuilder)"]
    end

    subgraph Editor["BSTextEditor (@MainActor)"]
        Coord["BSTextContentCoordinator (共享状态与版本戳)"]
        BSLabel3["BSLabel (只读容器视图)"]
        BSTextView3["BSTextView (UIScrollView + UITextInput)"]
        TextInt["UITextInteraction (.editable / .nonEditable)"]
        EditMenu["UIEditMenuInteraction (iOS 16+)"]
        SelDisplay["UITextSelectionDisplayInteraction (iOS 17+)"]
        CaretFallback["BSLegacySelectionOverlay (iOS 16 兜底)"]
        KbdGuide["UIView.keyboardLayoutGuide (iOS 15+)"]
        Scribble["UIScribbleInteraction (iOS 14+) + UIKeyCommand"]
        ParserPipe["BSTextIncrementalParser (脏段落管线)"]
        UndoMgr["BSIncrementalUndoCoordinator (事务合并)"]
        A11yTree["BSAccessibilityContainer (虚拟元素 + CustomRotor)"]
        DynType["BSDynamicTypeScaler (单次缩放曲线)"]
    end

    subgraph RenderCore["BSTextRender + BSTextCore (RFC-02 / RFC-03)"]
        Model["BSTextDocument / BSTextAttributes (Sendable)"]
        Snapshot["BSLayoutSnapshot (不可变 Sendable 快照)"]
        SideTable["BSAttachmentPlacement + BSHighlightRegion 侧表"]
    end

    BSTextSUI --> EnvBridge
    BSEditorSUI --> EnvBridge
    EnvBridge --> BSLabel3
    EnvBridge --> BSTextView3
    OverlayHost -.->|"读取几何锚点"| SideTable

    BSLabel3 --> Coord
    BSTextView3 --> Coord
    BSTextView3 --> TextInt
    BSTextView3 --> EditMenu
    BSTextView3 --> SelDisplay
    BSTextView3 --> CaretFallback
    BSTextView3 --> KbdGuide
    BSTextView3 --> Scribble
    BSTextView3 --> ParserPipe
    BSTextView3 --> UndoMgr
    BSLabel3 --> A11yTree
    BSTextView3 --> A11yTree
    Coord --> DynType
    Coord --> Model
    Coord --> Snapshot
    Snapshot --> SideTable
    ParserPipe --> Model
    UndoMgr --> Coord
```

#### 4.1.2 中文/日文 IME 输入、脏段落增量解析与 Undo 事务合并时序图

```mermaid
sequenceDiagram
    actor User as 用户 / 系统输入法 / Scribble
    participant UIKit as UITextInteraction / UITextInput
    participant View as BSTextView (@MainActor)
    participant Coord as BSTextContentCoordinator
    participant Parser as BSTextIncrementalParser
    participant Undo as BSIncrementalUndoCoordinator
    participant Engine as RFC-03 段落增量排版引擎

    User->>UIKit: 键入拼音 "nihao" (setMarkedText)
    UIKit->>View: setMarkedText("ni hao", selectedRange:)
    View->>Coord: applyMutation(kind: .markedComposition, dirtyParagraphs:)
    Note over Coord,Parser: IME 组合期冻结 Parser，不改写内容与选区
    Coord-->>Undo: 暂存组合前基线（不入栈）
    Coord->>Engine: requestIncrementalLayout(dirtyParagraphIDs)
    Engine-->>View: 返回新 BSLayoutSnapshot (generation = N)
    View->>UIKit: 同步 markedTextRange 与 selectionRects

    User->>UIKit: 选词上屏 "你好" (unmarkText)
    UIKit->>View: unmarkText()
    View->>Coord: commitMarkedText()
    Coord->>Parser: parse(dirtyParagraphs, documentVersion: V)
    alt 解析成功且文档版本未过期
        Parser-->>Coord: 返回段落级 Attribute Patch（纯值类型）
        Coord->>Undo: mergeOrPush(delta, groupKey: .typing, coalesceWindow: 0.45s)
        Coord->>Engine: requestIncrementalLayout(dirty + affected)
        Engine-->>View: 发布 BSLayoutSnapshot (generation = N+1)
        View->>UIKit: 通知 textDidChange / selectionDidChange 与更新 A11y 树
    else 文档已被外部并发修改（version != V）
        Parser-->>Coord: 丢弃过期 Patch（幂等忽略）
        Coord->>Engine: 以最新文档版本触发重新解析或保持当前快照
    end
```

#### 4.1.3 SwiftUI `@ViewBuilder` 内联附件测量与 Overlay 渲染流程

```mermaid
flowchart LR
    A["SwiftUI 父视图提交 ProposedViewSize"] --> B["BSText.sizeThatFits(proposal, uiView, context)"]
    B --> C["读取 BSAttachmentSizeProbe 缓存的各附件 CGSize"]
    C --> D["构造 BSAttachmentSpec(id, size, baselineOffset) 占位"]
    D --> E["调用 RFC-03 布局计算 (同步缓存命中 / 快速路径)"]
    E --> F["返回 exact CGSize + 更新 PreferenceKey 基线偏移"]
    F --> G["ZStack Overlay 按 BSAttachmentID 读取 BSAttachmentPlacement.rect"]
    G --> H["将 @ViewBuilder 原生 SwiftUI View 精确定位并挂载"]
```

**读图说明**：
1. **单写事务边界**：`BSTextContentCoordinator` 是主线程唯一的文档状态写入口；一次按键、粘贴或 `unmarkText()` 提交期解析在同一个 `@MainActor` 事务内原子更新 `document`、`documentVersion`、选区区间与脏段落集合，随后再向 RFC-03 引擎投递异步排版任务，确保视图层绝不读取半提交状态。
2. **幂等校验与防乱序**：每次文本变更递增单调 `documentVersion: UInt64`；异步或延迟回调的 `BSLayoutSnapshot` 与解析 `Patch` 均携带源版本戳，提交时严格校验 `result.documentVersion == currentVersion`，过期结果直接丢弃（无副作用、零重复应用）。
3. **IME 冻结与撤销合并边界**：只要 `markedTextRange != nil`，解析器与自动数据检测（`NSDataDetector`）一律冻结，撤销栈仅记录进入组合态前的单一基线；`unmarkText()` 或连续英文/标点输入按 `coalesceWindow`（默认 `0.45s`）与输入类别（`.typing` / `.delete` / `.paste` / `.format`）合并为一个撤销事务，切换输入类型、显式移动光标、粘贴或达到单组字符上限时立即封口入栈。
4. **取消与终态**：当视图离屏、快速输入产生新 `documentVersion` 或滚动瓦片移出预渲染区时，通过 Swift 结构化并发取消旧排版 Task；若自定义解析器抛出错误或超时（防病态输入），协调器记录诊断日志并保持未着色原文可编辑（安全降级终态，绝不丢字或阻塞输入法）。

#### 4.1.4 关键模块设计与 API 契约（含精确 iOS SDK 版本）

1. **淘汰 2015 自绘窗口交互栈，构建原生 `BSTextInteractionController`**：

| 旧组件（退役） | 替代系统原生 API | 最低可用版本 | 核心收益与兜底策略 |
| --- | --- | --- | --- |
| `TextEffectWindow`（自定义 `UIWindow` + `window.layer.render`） | `UITextInteraction`（`.editable` / `.nonEditable`）+ 系统托管选择图层 | `iOS 13.0+` | 消除跨场景 `windowLevel` 抢占与 CPU 全屏软渲染，原生放大镜支持 `CAMetalLayer`/视频/SwiftUI 材质与 Stage Manager |
| `TextMagnifier`（手绘放大镜位图） | 由 `UITextInteraction` + `UITextSelectionDisplayInteraction` 原生接管 | `iOS 17.0+`（交互本身 `iOS 13.0+`） | 零位图快照开销；iOS 16 直接使用 `UITextInteraction` 原生手势交互，不自绘放大镜 |
| `TextSelectionView`（`Timer` 光标闪烁 + 手绘 Grabber） | `UITextSelectionDisplayInteraction`（自定义可选 `caretColor`/`handleColor` 样式） | `iOS 17.0+` | 自动遵循系统光标形变、悬浮动画与 Reduce Motion；iOS 16 仅保留无 `Timer` 的轻量 `BSCaretFallbackView`（支持 Reduce Motion 与 `CADisplayLink`/系统 `CAKeyframeAnimation` 闪烁，零 `nonisolated(unsafe)`） |
| `UIMenuController` 兼容分支与 `AnyObject?` 擦除 | 强类型 `UIEditMenuInteraction` + `UIEditMenuInteractionDelegate` | `iOS 16.0+` | 移除全部 `iOS 13-15` 分支与 `objc_setAssociatedObject` 托管；支持 `editMenuInteraction(_:menuFor:suggestedActions:)` 扩展自定义动作 |
| `TextKeyboardManager`（单例 + 私有类名探测 `UIRemoteKeyboardWindow`） | `UIView.keyboardLayoutGuide`（`followsUndockedKeyboard = true`） | `iOS 15.0+`（`usesBottomSafeArea` 为 `iOS 17.0+`） | 按宿主视图真实坐标约束滚动 `contentInset` 与光标可见区，天然适配 iPad 分屏、浮动/拆分键盘与 Stage Manager，零私有类名与零全局单例 |
| 手势硬编码与缺失手写输入 | `UIScribbleInteraction` + `keyCommands` (`UIKeyCommand`) | `iOS 14.0+` / `iOS 7.0+` | 支持 Apple Pencil 随手写（包括涂抹删除/画圈选择）与外接键盘 `Cmd+B`/`Cmd+I`/`Cmd+Z`/`Shift+Cmd+Z`/方向键词级跳选 |

2. **`UITextInput` 与 RFC-03 `BSLayoutSnapshot` 对接契约**：
   - `BSTextPosition` / `BSTextRange` 迁移为轻量不可变 `@MainActor` / `Sendable` 封装（底层存储 `utf16Offset: Int` 与 `affinity: BSTextAffinity`，通过 `Hasher` 实现一致 `hash`/`isEqual(_:)`，零 `CFSwapInt64` 历史包袱）。
   - `caretRect(for:)`、`firstRect(for:)`、`selectionRects(for:)`、`closestPosition(to:)`、`characterRange(at:)` 全部改为直接查询当前已提交 `BSLayoutSnapshot` 的空间索引（行级二分查找 $O(\log L + R)$），BiDi 混排选区矩形原样透传给 `UITextSelectionDisplayInteraction`，不再由 `BSTextView` 自绘 `markViews`。
   - `setBaseWritingDirection(_:for:)` 与 `baseWritingDirection(for:in:)` 统一读写 `BSTextAttributes.baseWritingDirection`，完全消除 `NSParagraphStyle` 与 `CTParagraphStyle` 混型强转。
   - **重要兼容修正**：`BSTextView.delegate` 保留 2.x 阶段 1 修复的双槽设计（`TextViewDelegate` + 普通 `UIScrollViewDelegate` 代理），推荐 3.0 新增强类型 `editorDelegate: (any BSTextEditorDelegate)?`，与 `UIScrollView.delegate` 职责彻底解耦，杜绝强转静默丢弃。
   - **撤销机制对接系统摇一摇与快捷键**：用 `UIResponder.undoManager`（系统 `UndoManager`）桥接 `BSIncrementalUndoCoordinator`，废弃手写多语言弹窗 `localizedUndoStringsDic`（`BSTextView+Editing.swift` 中 36 语言硬编码字典）与 `motionEnded` Alert，直接复用系统原生的撤销/重做气泡与三指滑动手势（iOS 13+）。
   - **剪贴板安全与解耦**：保留阶段 1 零隐私弹窗的纯元数据探测（`hasStrings` / `hasImages` / `contains(pasteboardTypes:)`），并在 `paste(_:)` 真正消费时才读取内容与调用 `BSTextImageLoader.animatedImagePasteboardData(for:)`（避免 `BSTextEditor` 直接耦合 `YYImage`）。

3. **共享状态协调器 `BSTextContentCoordinator`**：
   - 将 `BSLabel` 与 `BSTextView` 重复的文本、默认样式、段落、对齐、断行、Dynamic Type 基准快照、解析器管线与 `documentVersion` 状态统一收口至 `@MainActor final class BSTextContentCoordinator`（纯 Swift，零 `@objc`、`Sendable` 通过隔离保障，零 `@unchecked Sendable`）。
   - `BSLabel` 与 `BSTextView` 均降级为薄视图宿主：只负责挂载 `TextContainerView` / 瓦片渲染层（RFC-03）、转发交互手势、同步 `displayScale` 与无障碍容器。
   - 彻底清理本层 **7 处 `@unchecked Sendable` 与 10 处 `nonisolated(unsafe)`**：
     - `ReleaseBox` / `LayoutReleaseBox` / `AsyncDisplayLayoutBox` / `UncheckedEffectViewsBox` → 因 RFC-03 `BSLayoutSnapshot` 为纯 `Sendable` 且 `UIView`/`CALayer` 已剥离至主线程侧表，上述 4 个装箱类全部**直接删除**。
     - `BSTextUndoDelta` → 存储不可变 `BSTextDocument.Slice`（纯 `Sendable` struct），移除 `@unchecked Sendable`。
     - `DebugOptionStore` / `TextDebugOption` → 改用 `OSAllocatedUnfairLock`（iOS 16+，iOS 18+ 可按需走 `Mutex`）封装不可变 `BSTextDebugOptions: Sendable` struct。
     - 全部 `Timer` / `DispatchWorkItem` / `_selectionView` / `_magnifier*` / `keyboardView` 上的 `nonisolated(unsafe)` → `Timer` 替换为基于 `@MainActor` `Task` + `Task.sleep` 的可取消任务（自动随 `deinit` 取消，或由宿主生命周期 `stop()` 显式管理），自绘放大镜与键盘视图直接删除。

4. **默认一等公民无障碍容器（`BSAccessibilityContainer`）**：
   - **虚拟元素树**：当 `BSLayoutSnapshot.highlights` 或交互式 `BSAttachmentPlacement` 非空（且遵循「待确认事项 #1」默认值）时，自动设置 `isAccessibilityElement = false` 并懒构建 `[UIAccessibilityElement]`，按阅读顺序（RTL 自动反转）拼接纯文本段（`.staticText`）、高亮链接段（`.link`，`accessibilityActivate()` 派发 `BSHighlightAction`）与附件段（读取 `BSAttachmentSpec.accessibilityLabel` / 宿主 `accessibilityLabel`）。
   - **VoiceOver 转子（`UIAccessibilityCustomRotor`）**：在 `BSLabel` 与 `BSTextView` 上默认挂载「链接」（`.link`）与「交互附件」（自定义命名）两个 `UIAccessibilityCustomRotor`，内部直接基于 `BSLayoutSnapshot` 侧表数组前后索引定位，支持用户旋转双指一键跳转下一个/上一个链接并自动滚入可见区域。
   - **统一 Dynamic Type 曲线（`BSDynamicTypeScaler`）**：
     - 带语义 `textStyle` 的字体：单次调用 `UIFont.preferredFont(forTextStyle:compatibleWith:)` 并保留 `symbolicTraits`（bold/italic/monospace），绝不对已缩放的 `preferredFont` 再叠调 `UIFontMetrics.scaledFont`。
     - 固定字号字体：走 `UIFontMetrics.default.scaledFont(for:maximumPointSize:compatibleWith:)`（可选上限防止极巨字号破坏气泡布局）。
     - `BSLabel` 与 `BSTextView` 共享同一套基准快照与缩放函数，支持 `UIFont` 与 `SwiftUI.DynamicTypeSize` 双向映射。

5. **二代 SwiftUI 原生组件（`BSTextSwiftUI`）**：
   - **`BSText`（只读富文本）**：
     - 支持 `init(_ document: BSTextDocument)`、`init(_ attributed: AttributedString)`、`init(@BSTextBuilder _ content: () -> [BSTextComponent])` 与 `init(snapshot: BSLayoutSnapshot)`。
     - 自动读取 `@Environment(\.font)`、`@Environment(\.lineLimit)`、`@Environment(\.multilineTextAlignment)`、`@Environment(\.dynamicTypeSize)`、`@Environment(\.layoutDirection)`、`@Environment(\.colorScheme)`、`@Environment(\.displayScale)`；文本默认色通过显式 `.foregroundColor(_:)` / `.foregroundStyle(_:)` modifier 注入，未指定时回退 `Color.primary`（**说明**：SwiftUI 未公开 `EnvironmentValues.foregroundStyle` 键，不虚构该环境读取）。
     - 实现 `sizeThatFits(_:uiView:context:)`（iOS 16+）：直接基于不可变 `BSTextDocument` 与 `BSTextRenderContext` 计算尺寸，零读取滞后 `uiView` 状态；精确处理 `ProposedViewSize.width` 为 `0`、`nil`（返回自然宽度）、`.infinity`（返回自然宽度）与有限正值四类边界。
     - **基线对齐**：在 SwiftUI `Layout` / `ZStack` 封装中通过 `alignmentGuide(.firstTextBaseline)` 与 `alignmentGuide(.lastTextBaseline)` 读取 `BSLayoutSnapshot` 首行/末行基线 Y 坐标（`firstLineBaseline` / `lastLineBaseline`），使 `HStack(alignment: .firstTextBaseline)` 中 `BSText` 与原生 `SwiftUI.Text` 像素级齐平。
   - **`BSTextEditor`（可编辑富文本）**：
     - 支持 `init(text: Binding<String>, ...)` 与 `init(document: Binding<BSTextDocument>, ...)`。
     - **`@FocusState` 双向绑定**：提供 `.focused(_ binding: FocusState<Bool>.Binding)` 桥接（内部在 `Coordinator` 中单向去抖同步 `becomeFirstResponder()` / `resignFirstResponder()` 与 `textViewDidBeginEditing` / `textViewDidEndEditing`，杜绝 `updateUIView` 期间反向写状态）。
     - 实现 `sizeThatFits(_:uiView:context:)`：当 `.scrollDisabled(true)` 或 `proposal.height == nil` 时按当前文档、`textContainerInset` 与单行最小高度返回真实排版高度，消除 `Form` / `List` / `ScrollView` 内高度塌陷或循环抖动。
     - 保留并加固阶段 1 的 IME 防打断与 `isApplyingSwiftUIUpdate` 防重入守卫；新增 `.onSelectionChange(_:)` 与 `.incrementalParser(_:)` 链式修饰符。
   - **`@ViewBuilder` 内联原生 SwiftUI 视图附件**：
     - 新增 `BSTextInlineAttachment<Content: View>(id: BSAttachmentID, size: CGSize, baselineOffset: CGFloat, @ViewBuilder content: () -> Content)`。
     - **架构红线**：SwiftUI `View` 绝不塞入 CoreText / `NSAttributedString` 属性字典，也不为每个附件无节制创建独立 `UIHostingController`。渲染层在 `BSText` 内部使用 `ZStack(alignment: .topLeading)` + `.overlay`：底层由 `BSLabel` 绘制文本与占位符，上层按 `BSAttachmentPlacement` 侧表输出字典 `[BSAttachmentID: CGRect]`（经 `PreferenceKey` 或只读回调同步，位置按像素对齐且变化阈值 `> 0.25pt` 才触发重排）将原生 SwiftUI `View` 精准定位在对应文本行锚点上，天然支持 SwiftUI `@State`、按钮交互、动画与深色模式。
     - **动态尺寸附件闭环**：对于未指定固定尺寸的 `@ViewBuilder` 附件，通过隐藏/离屏 `GeometryReader`（或 iOS 16+ `Layout` 子视图测量）采集 `CGSize` 回填至 `BSAttachmentSizeMap` 后触发一次轻量增量重排（最多收敛 2 轮，防止无限抖动）。

### 4.2 数据库与存储变更

无服务端数据库变更（本框架为纯客户端 UI/排版库）。涉及的端内内存状态与系统剪贴板交互规范如下：

| 表名 / 存储对象 | 变更类型 | 关键字段、索引与唯一约束 | 业务含义与读写归属 | 迁移、回填与回退兼容 |
| --- | --- | --- | --- | --- |
| 服务端 / 本地数据库 | 无变更 | 无 | 不涉及 | 不涉及 |
| `UIPasteboard` 交互契约（`com.BlueSky.PasteboardAttributedString` / 新增 `com.BlueSky.BSTextDocument`） | 新增剪贴板 UTI 键（读宽写严） | 优先写入 JSON `BSTextDocument`（RFC-02 Schema）+ 纯文本 `public.utf8-plain-text` + 图片；读取时兼容旧归档 | `BSTextEditor` 读写；`canPerformAction` / 编辑菜单仅用 `hasStrings`、`hasImages`、`contains(pasteboardTypes:)` 元数据探测 | 老版本 App 仍可读纯文本与旧 UTI；3.0 读取旧 UTI 时经 RFC-02 只读迁移桥降级解析；回滚至 2.x 后仅忽略新 UTI |
| `BSTextContentCoordinator` 内存状态 | 内部结构重构 | `document: BSTextDocument`、`documentVersion: UInt64`、`markedTextRange: NSRange?`、`dirtyParagraphIDs: Set<BSParagraphID>` | `BSTextEditor` 独占主线程读写 | 纯内存运行时状态，无需持久化迁移 |
| `BSIncrementalUndoCoordinator` 内存撤销栈 | 内存结构演进 | `groupKey`、`coalesceWindow: TimeInterval`、`maxUndoLevel: Int`、纯 `Sendable` `BSTextDocument.Slice` 差量数组 | `BSTextEditor` 独占主线程读写，桥接 `UIResponder.undoManager` | 纯内存运行时状态，不兼容持久化快照（无此类存量数据） |

### 4.3 配置、开关与关键规则

1. **核心配置项与默认行为（`BSTextEditorConfiguration` / `BSTextAccessibilityConfiguration`）**：

| 配置项 / 开关 | 默认值 | 关闭态 / 降级态表现 | 归属模块 |
| --- | --- | --- | --- |
| `accessibilityMode: BSAccessibilityMode`（`.automatic` / `.singleElement` / `.segmented`） | `.automatic`（存在交互高亮或附件时拆分为虚拟元素树，否则保持单元素） | 设为 `.singleElement` 时退回 2.x 单一 `accessibilityLabel` + `accessibilityCustomActions` 行为，用于兼容依赖旧无障碍树结构的老 UI 自动化用例 | `BSTextEditor` |
| `enableLinkCustomRotor: Bool` | `true` | 关闭后不向 `accessibilityCustomRotors` 注入内置「链接」与「交互附件」转子 | `BSTextEditor` |
| `adjustsFontForContentSizeCategory: Bool` | `BSText`（SwiftUI）默认 `true`；UIKit `BSLabel`/`BSTextView` 默认 `false`（待确认是否 3.0 UIKit 也默认 `true`） | 关闭时不随 `preferredContentSizeCategory` 变化自动缩放字号，保留调用方显式固定字号 | `BSTextEditor` / `BSTextSwiftUI` |
| `maximumDynamicTypePointSize: CGFloat?` | `nil`（不封顶） | 设置上限后，固定字号经 `UIFontMetrics` 缩放时不超过该阈值 | `BSTextEditor` |
| `undoCoalesceInterval: TimeInterval` | `0.45` 秒 | 设为 `0` 时关闭停顿合并，退化为每次编辑独立撤销步 | `BSTextEditor` |
| `keyboardAvoidanceMode: BSKeyboardAvoidanceMode`（`.layoutGuide` / `.manual`） | `.layoutGuide`（绑定 `UIView.keyboardLayoutGuide`） | 宿主自行管理键盘避让时设为 `.manual`，编辑器不自动修改底部 `contentInset` | `BSTextEditor` |
| `selectionDisplayMode`（内部按系统版本自动分流） | iOS 17+ 启用 `UITextSelectionDisplayInteraction` | iOS 16 自动降级为 `UITextInteraction` + 无 `Timer` 轻量 `BSCaretFallbackView` | `BSTextEditor` |
| `incrementalParser: (any BSTextIncrementalParser)?` | `nil` | `nil` 时输入与上屏跳过解析阶段，零正则扫描开销 | `BSTextEditor` |

2. **关键规则**：
   - **边界单次校验**：外部传入的 `NSRange` / `UTF-16` 偏移 / `selectedRange` 仅在 `UITextInput` 与公开 API 入口通过统一 `clampRange(_:length:)` 校验一次，内部协调器与侧表依赖类型安全区间流转。
   - **零隐私采集与零敏感日志**：调试日志与 `os.Logger` 严禁打印文档正文、用户剪贴板内容、搜索词或 URL 参数，仅记录 `documentVersion`、段落数、耗时毫秒与错误码枚举。
   - **App Extension 红线**：`BSTextEditor` 与 `BSTextSwiftUI` 严禁引用 `UIApplication.shared` 或依赖 `UIWindow` 层级操作（移除 `TextEffectWindow` 后天然彻底合规）。
   - **主线程与并发边界**：所有 `UIView`、`UITextInput`、`BSTextContentCoordinator` 与 `@ViewBuilder` Overlay 托管代码显式隔离在 `@MainActor`；传递给 RFC-03 渲染管线的只有不可变 `Sendable` 的 `BSTextDocument` 与 `BSTextRenderContext`。

### 4.4 向后兼容

- **客户端与协议兼容**：
  - **`BSTextCompat` 桥接层**：提供 `BSLabel`、`BSTextView`、`TextParser`（包装适配器 `BSLegacyParserAdapter`：自动在 `markedTextRange == nil` 时把旧 `TextParser` 限制在脏段落副本运行并转回 Attribute Patch）、`TextKeyboardManager`（标记 `@available(*, deprecated, message: "Use UIView.keyboardLayoutGuide instead")`）与 `TextEffectWindow` / `TextMagnifier`（标记 `@available(*, deprecated)` 空壳或引导迁移）。
  - **存量 `UIScrollViewDelegate` 兼容**：维持阶段 1 修复的代理分流策略，避免老业务把普通 `UIScrollViewDelegate` 赋值给 `BSTextView.delegate` 时被静默丢弃。
  - **剪贴板读宽写严**：3.0 复制时同时写入 `com.BlueSky.BSTextDocument`（JSON）与 `public.utf8-plain-text`（及可选图片数据），粘贴时优先读新格式，失败后回退读取旧 UTI `com.BlueSky.PasteboardAttributedString` 与纯文本。
- **iOS 16 / iOS 17+ / iOS 18+ 系统兼容**：
  - 统一使用 `#available(iOS 17.0, *)` 启用 `UITextSelectionDisplayInteraction`、`registerForTraitChanges` 与 `usesBottomSafeArea`；iOS 16 走 `UITextInteraction` + `BSCaretFallbackView` + `traitCollectionDidChange`（无私有 API、无自绘窗口）。
- **存量 UI 测试与无障碍脚本兼容**：若宿主 App 的 UI 自动化用例依赖旧 `BSLabel` 单元素 `accessibilityLabel` 结构，可通过全局或实例级 `accessibilityMode = .singleElement` 平滑回退。
- **SwiftUI 2.x 兼容**：`BSLabelView` 与 `BSTextViewWrapper` 保留在 `BSTextCompat` 或标注 `@available(*, deprecated, renamed: ...)` 转发至新一代 `BSText` 与 `BSTextEditor`。

### 4.5 中间件相关改动

无变更。`BSText` 为纯客户端富文本与编辑器框架，不涉及 RabbitMQ、Temporal、Redis 或任何后端中间件资源。

### 4.6 业务埋点（可选）

不涉及。`BSText` 为通用客户端 UI 组件库，不包含业务埋点 SDK（如 PostHog）或特定产品统计事件；宿主 App 可通过 `onHighlightTap`、`onTextChange`、`onSelectionChange` 等回调自行决定业务上报（库文档中明确提示严禁上报用户正文内容）。

---

## 5. 测试与验证

| 验证层级 | 重点验证场景与副作用隔离 |
| --- | --- |
| 服务 / 逻辑自测（Swift Testing / XCTest + TSan） | ① `BSTextContentCoordinator` 状态流转与 `documentVersion` 过期 Patch 幂等丢弃；② `BSIncrementalUndoCoordinator` 停顿窗口（`0.45s`）合并、切换编辑类型封口、中文 IME 组合期不污染撤销栈；③ `BSDynamicTypeScaler` 对 `.textStyle` 与固定字号的单次缩放幂等性及 `maximumDynamicTypePointSize` 封顶；④ `BSAccessibilityContainer` 在 LTR/RTL 混排、纯图标高亮（`accessibilityLabel` 回退）与 `UIAccessibilityCustomRotor` 前后跳转索引；⑤ Swift 6 严格并发编译 + 全量 TSan 零数据竞争。使用内存桩 `BSTextIncrementalParser` 隔离正则与网络副作用。 |
| 端内 / UI 验证（iOS 16/17+/18+ 模拟器 + Snapshot 测试） | ① `BSTextView` 原生 `UITextInteraction` 单击/双击选词/三击选段/拖拽手柄/编辑菜单关闭复位 `showingMenu`；② 剪贴板零读取隐私探测（使用 `UIPasteboard.withUniqueName()` 隔离系统剪贴板）；③ `BSLabel` 与 `BSTextView` 在 `UITraitDisplayScale`（`@2x`/`@3x`）、Dark Mode 与 Dynamic Type 极端字号（`AX5`）下的布局与像素快照比对；④ SwiftUI `BSText` / `BSTextEditor` 在 `ScrollView` / `List` / `LazyVStack` / `Form` 中的高度稳定性、`ProposedViewSize(0 / nil / .infinity / 有限值)` 边界、`@FocusState` 双向同步与 `@ViewBuilder` 内联附件锚点像素对齐及 `firstTextBaseline` 对齐。 |
| 端到端 / 真机与多形态联调 | ① 真机中文九宫格/全键盘拼音、日文假名变换与联想词连续 `setMarkedText` → `unmarkText`；② iPadOS Stage Manager 多窗口分屏、浮动/拆分键盘下 `keyboardLayoutGuide` 避让与放大镜层级（叠加 `AVPlayer` / `SwiftUI .ultraThinMaterial` 材质验证无软渲染黑屏）；③ 外接物理键盘快捷键（`Cmd+Z`/`Shift+Cmd+Z`/方向键词跳选）；④ Apple Pencil Scribble 随手写、涂抹删除与系统听写；⑤ VoiceOver 实机朗读与「链接」转子跳转；⑥ `APPLICATION_EXTENSION_API_ONLY=YES` 构建 Share/Widget Extension 验证零禁用 API。 |

**验收标准**（前置条件 + 操作/输入 + 可观察结果）：
- 当 `BSTextView`（iOS 17+，包含 `AVPlayer`/模糊材质背景）处于可编辑状态且有 1,000 字文本时，执行长按拖拽移动光标与选择手柄操作后，观察到系统原生放大镜流畅显示背景 GPU 图层内容（无黑块/重影），且全程不创建任何非系统 `UIWindow` 实例。
- 当 `BSTextView` 注入了 `BSTextIncrementalParser` 并输入中文拼音 `"ceshi"`（`markedTextRange` 非空）时，执行连续键入候选音节与父视图 SwiftUI 重绘后，观察到 `parser.parse` 调用次数为 `0`、下划线组合文本不被覆盖打断；当执行 `unmarkText()` 选词上屏 `"测试"` 后，观察到 `parser.parse` 仅收到当前脏段落 ID 且撤销栈仅新增 1 个合并事务（单次 `undo` 即可回退至组合前状态）。
- 当 `BSTextView` 运行于 iPadOS Stage Manager 分屏并切换为浮动键盘时，执行底部段落聚焦与打字后，观察到 `keyboardLayoutGuide` 正确驱动可见区域避让且光标不被键盘遮挡；当用户切换为拆分键盘或外接键盘收起软键盘时，底部 `contentInset` 自动恢复且无残余空白。
- 当剪贴板包含来自其他 App 的文本且 `BSTextView` 弹出 `UIEditMenuInteraction` 时，执行长按弹菜单操作后，观察到 iOS 16+ **不弹出**“请求粘贴自…”系统隐私横幅；仅当用户主动点击「粘贴」按钮时才读取剪贴板内容。
- 当 `BSText`（包含两段纯文本、一个无文本纯图标高亮附件及一个 `@ViewBuilder` 交互按钮）启用默认 `accessibilityMode = .automatic` 时，执行 VoiceOver 开启并滑动焦点及切换「链接」`UIAccessibilityCustomRotor` 后，观察到焦点可依次落入文本、高亮链接（朗读附件/回退标签且双击激活回调）与原生 SwiftUI 按钮，且转子可跳过纯文本直接定位链接。
- 当 SwiftUI `HStack(alignment: .firstTextBaseline)` 并排放置 `SwiftUI.Text("Hello")` 与 `BSText("Hello")`（同字号）并在 `LazyVStack` 中渲染 200 条含 `@ViewBuilder` 徽章附件的 `BSText` 时，执行快速上下滚动与 `dynamicTypeSize` 切换（`.large` → `.accessibility3`）后，观察到基线偏差 `<= 1pt`、内联徽章无错位闪烁、无 `Modifying state during view update` 运行时警告。
- 当 `BSTextEditor` 与 `BSText` 使用 `APPLICATION_EXTENSION_API_ONLY=YES` 及 Swift 6 `.swiftLanguageMode(.v6)` 编译时，执行全量 build 与 TSan 测试后，观察到 **0 编译错误、0 `@unchecked Sendable`、0 `nonisolated(unsafe)`、0 TSan 数据竞争报警、0 Main Thread Checker 报警**。

---

## 6. 发布顺序与回滚方案

- **发布顺序（严格遵循底层依赖先行与灰度验证原则）**：
  1. **M1（基础与契约冻结）**：先行合入 RFC-01（6-Target SPM 工程拆分与 `swift-tools-version: 6.0`）、RFC-02（纯值类型属性模型 + `BSTextDocument`）与 RFC-03（`BSLayoutSnapshot` + 段落增量排版 + 视口瓦片渲染）。
  2. **M2（`BSTextEditor` 原生交互重构，`3.0.0-alpha`）**：发布 `BSTextContentCoordinator`、`UITextInteraction` + `UIEditMenuInteraction` + `UITextSelectionDisplayInteraction` / iOS 16 `BSCaretFallbackView`、`keyboardLayoutGuide` 与 `BSIncrementalUndoCoordinator`，彻底移除 `TextEffectWindow`/`TextMagnifier`/`TextKeyboardManager` 实现；先在内部 Sample App 与自动化回归集跑通全部真机矩阵。
  3. **M3（无障碍与二代 SwiftUI，`3.0.0-beta`）**：合入 `BSAccessibilityContainer`、`UIAccessibilityCustomRotor`、`BSDynamicTypeScaler` 与 `BSTextSwiftUI`（`BSText`/`BSTextEditor`/`@ViewBuilder` 内联附件）；通过 `BSTextCompat` 在 1～2 个真实宿主 App 的非核心页面灰度试用 2 周（验证 iOS 16/17+/18+ 与 iPadOS 兼容性、无障碍反馈与 SwiftUI 滚动帧率）。
  4. **M4（稳定版 `3.0.0-rc` → `3.0.0 GA`）**：解决灰度问题并冻结 API，同步更新迁移指南与 `CHANGELOG.md`。
- **回滚与止损方案**：
  - **宿主 App 级即时回退**：由于 `BSText 3.0` 为独立主版本（SemVer Major）且不改变服务端协议或本地数据库结构，业务方出现严重交互或视觉回归时可直接在 SwiftPM/CocoaPods 锁回 `2.x` tag 并重新发版（无数据清洗或回滚迁移成本）。
  - **单特性运行期止损（无需降级大版本）**：若线上仅出现分段无障碍与旧自动化脚本冲突，可立即将 `accessibilityMode` 切换为 `.singleElement`；若自定义 `BSTextIncrementalParser` 异常拖慢输入，可在宿主配置中将 `incrementalParser` 置 `nil` 秒级旁路解析；若自定义键盘动画与宿主框架冲突，可切为 `keyboardAvoidanceMode = .manual`。

---

## 7. 可观测性与运维

| 类别 | 指标 / 日志 / 入口 | 用途、告警阈值与处理方式 |
| --- | --- | --- |
| 技术指标与告警（`os.signpost` / Instruments 基准） | ① `BSText.editor.keystrokeToSnapshot`（按键至快照提交 P95/P99）；② `BSText.parser.dirtyParagraphMs`（脏段落解析耗时）；③ `BSText.swiftui.overlaySyncCount`（每帧内联附件布局同步次数）；④ CI 自动化基准（`BSTextPerformanceBenchmarks`） | CI 阶段设定回归阈值：万字文档单字符输入中位耗时 `<= 4ms`（120Hz 帧预算内）、P95 `<= 8ms`，超越阈值直接阻断合并；线上宿主 App 可按需采集 `OSSignposter` 聚合指标（不含正文）用于帧率诊断 |
| 结构化日志（`os.Logger`） | Subsystem: `com.bstext.editor`，Category: `interaction` / `ime` / `parser` / `a11y`；字段仅限 `event`、`documentVersion`、`paragraphCount`、`durationMs`、`errorCode` | 定位 IME 乱序丢弃、增量解析超时降级、附件尺寸收敛超过 2 轮等异常；**严禁记录文本内容、剪贴板数据或高亮 URL 参数** |
| 业务埋点 | 不涉及 | 通用开源 UI 组件库不内置业务埋点（详见 `4.6`），由宿主 App 按需接入 |
| 运维 / 调试与补偿入口 | `BSTextDebugOptions`（复用并现代化既有调试叠加层，支持绘制段落脏区、行基线、高亮命中框与 SwiftUI 附件锚点框）；Xcode SwiftUI Previews 覆盖 Dark Mode / AX5 / RTL / iPad 分屏矩阵 | 研发排障时直接通过环境开关或调试菜单开启可视化叠加层定位错位与脏区放大，无需修改生产数据或线上配置 |
