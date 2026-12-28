# BSText 3.0 RFC-03：真不可变排版快照、视口分块渲染与段落级增量排版引擎技术方案

| 关联 Issue | BSTEXT-3.0-RFC-03 | 方案状态 | 已落地验证（M3 完成） |
| --- | --- | --- | --- |
| **负责人** | @layout-render | **涉及端** | iOS（`BSTextCore` / `BSTextRender` / `BSTextEditor` / `BSTextSwiftUI` / `BSTextCompat`） |
| **PRD 链接** | 不适用（架构演进 RFC） | **设计稿** | 不适用 |

---

## 1. 摘要

- **核心结论**：基于 commit `aa40266`（生产代码 43 文件 / 25,218 行，单 Target 40 文件 / 24,368 行），本方案针对 BSText 2.x 在排版不可变性、超长图文渲染、长文档编辑复杂度及异步调度上的四项结构性瓶颈，提出面向 `swift-tools-version: 6.0`、`.swiftLanguageMode(.v6)`、最低 `iOS 16.0+` 的 3.0 排版与渲染内核设计，覆盖 `BSTextCore`、`BSTextRender`、`BSTextEditor`、`BSTextSwiftUI`、`BSTextYYImage`、`BSTextCompat` 六 Target 中的核心渲染链路，明确不改动业务层解析规则与外部图像 SDK 协议语义。推荐主思路为四位一体改造：
  1. 以纯值语义、零 `lazy var`、零 `[NSValue]` 装箱的 `BSLayoutSnapshot`（`Sendable` CoW `struct`）取代 `TextLayout: NSObject`，并引入显式 `BSTextRenderContext` 废除全局 `ScreenScaleStore`；
  2. 以按段切分、片段级复用的段落增量排版引擎（`BSParagraphLayoutEngine`）取代编辑器按键全量重建 `CTFramesetter`；
  3. 以「单图极速模式 + 视口驱动条带瓦片模式（Viewport Tiled Renderer）」双模管线取代 `TextAsyncLayer.clampedRenderScale` 的超大尺寸降采样变糊方案，在保持 100% 原生 `@3x` 清晰度的同时将长图文显存封顶于可视区 1.5–2 屏预算；
  4. 以 Swift Structured Concurrency 有界优先级调度器（协作取消直通绘制循环、适配 120Hz ProMotion）取代 4 队列轮询 `RenderQueueSelector` 与主 RunLoop `TextTransaction`。
- **关键取舍**：保留 CoreText `CTLine` / `CTTypesetter` 作为底层塑形原语（不自研 HarfBuzz/排版内核），将 `CTLine` 安全封装于不可变句柄并严格通过 2.x 已验证的侧表解耦方案隔离 `UIView`/`CALayer` 与交互载荷；非矩形 `path` / `exclusionPaths` 与竖排模式不强行切片，自动回退至整容器排版路径以控制复杂度。

**待确认事项（定稿前清零或明确假设）：**

| 待确认问题 | 当前假设 / 备选方案 | 确认人 | 结论 |
| --- | --- | --- | --- |
| 视口瓦片默认条带高度与缓存显存预算上限 | 假设采用「容器全宽 × `256 pt` 条带」，单容器活跃瓦片池上限 `32 MB`（全局共享上限 `64 MB`）；备选 `512 pt` 条带或按设备总内存动态缩放（低内存设备 `16 MB`） | @layout-render / @oss-arch | 已确认（按推荐方案定稿） |
| `BSLayoutSnapshot` 对 `CTLine` 的持有策略 | 假设采用方案 A：将不可变 `CTLine` 封装于极薄 `final class BSImmutableCTLine: @unchecked Sendable`（仅保留全库极少数 CoreText 句柄边界，绘制零重算）；备选方案 B：纯值存储，绘制期按段落重建 `CTLine`（彻底 0 `@unchecked Sendable`，但每瓦片增加 ~15–25% CPU） | @layout-render / @attr-dsl | 已确认（按推荐方案定稿） |
| `BSTextCompat` 中 `TextLayout` 对外 `@objc` 兼容期长度 | 假设 3.0.x 保留完整只读桥接壳（由 `BSLayoutSnapshot` 投影生成），3.1 标记 deprecated，4.0 移除 | @oss-arch / @coordinator | 已确认（保留 3.0.x `bs_snapshot` 桥接） |
| 段落增量引擎在 `exclusionPaths` 场景是否尝试局部段失效 | 假设 3.0 阶段 `exclusionPaths`、`path != nil`、`isVerticalForm == true` 统一回退整容器排版；待 3.1 视真实长文环绕图需求再评估 Y 区间相交局部重排 | @layout-render / @editor-uikit | 已确认并落地（自动回退 + 遥测记录） |
| 并发排版调度器默认最大并发度上限 | 假设 `min(max(ProcessInfo.processInfo.activeProcessorCount - 1, 1), 4)`，与主线程竞争更低；备选按 `QoS` 分池（交互 `.userInitiated` 独立于预取 `.utility`） | @layout-render | 已确认并落地（默认 1–4 并发） |
| 瓦片绘制是否默认支持 `P3` 广色域 (`16bpc`) | 假设默认 `standard` (`8bpc` / `4 B/px`) 以控制半数显存，仅当宿主显式设置 `prefersExtendedRange = true` 时按像素预算加倍扣费 | @layout-render / @editor-uikit | 已确认并落地（默认 `8bpc`） |

**TODO（技术评审会议上记录的待办事项）：**

| TODO | 修改方案 | 确认人 | 结论 |
| --- | --- | --- | --- |
| 待评审后补充 | 初稿阶段暂无评审会待办 | @layout-render | 暂无 |

---

## 2. 背景与问题

- **一句话背景与核心问题**：BSText 2.x 虽已完成 P0 止血与 CoreText 侧表零泄漏（commit `aa40266`），但排版渲染内核仍建立在 2015 年 YYText 的可变 `NSObject` 引用模型、全量 `CTFramesetter` 重排、单张全尺寸离屏位图与静态 GCD 队列之上，无法满足 Swift 6 严格并发、万字长文流畅编辑以及 120Hz ProMotion 高清渲染要求。
- **系统现状与约束表**（均核实自 commit `aa40266` 源码）：

| 现状 / 既有实现 | 对本需求的影响与约束 |
| --- | --- |
| `TextLayout` 3 文件共 **4,130 行**（`TextLayout.swift` 933L、`TextLayout+Geometry.swift` 1,737L、`TextLayout+Drawing.swift` 1,460L），加 `TextLayoutCache.swift` 303L、`TextLine.swift` 283L、`TextContainer.swift` 482L | 文件与状态高度耦合，`TextLayout` 含 5 个 `lazy var`（`TextLayout.swift:54,60,62,68,82`），对外暴露可变 `TextLine`、`TextContainer` 与 `[NSValue]` 装箱数组（`attachmentRanges`/`attachmentRects`），阻断 Swift 6 无 `@unchecked Sendable` 迁移 |
| 2.x 已实现 `sanitizeForCoreText(_:)` 与 `BSTextAttachmentIndex` 侧表（`TextLayout.swift:300-369`、`TextLine.swift:11,152-208`）规避 iOS 26.5 CoreText 缓存强持有 `UIView`/`TextHighlight` 闭包 | 3.0 必须继承该侧表隔离原则，使进入 `CTTypesetter`/`CTLine` 的属性字典始终不含视图引用与交互闭包 |
| `BSTextView._updateLayout()`（`BSText/Component/BSTextView+Interaction.swift:39-78`）每次按键均 `mutableCopy()` 全文并执行 `TextLayout(container:text:)` 全量重排 | 万字文档编辑呈 $O(N)$ 耗时与内存抖动，按键输入易掉出 8.33 ms（120Hz）帧预算 |
| `TextAsyncLayer.clampedRenderScale`（`BSText/Utility/TextAsyncLayer.swift:76-81,190,254`）对超过 `maxDimension = 8_192 px` 或 `maxPixels = 16_777_216 px` 的视图等比降低 `format.scale` | 虽防住了 280.8 MB/561.6 MB 瞬时 OOM（如 `390 × 20_000 pt @3x`），但长图文缩放后文字发糊，属于临时止血而非终局方案 |
| `RenderQueueSelector`（`TextAsyncLayer.swift:12-36`）维护 4 条 `.userInitiated` 串行 GCD 队列轮询分发；`TextTransaction`（`TextTransaction.swift:12-49`）挂载主 RunLoop `beforeWaiting \| exit`（`order = 0`） | 与 Swift Concurrency 协作线程池混用产生线程过度订阅与队列头阻塞（重渲染拖慢短 Cell），且 `order = 0` 早于 CA 提交、与 SwiftUI / 120Hz ProMotion 帧节奏失配 |
| `TextUtilities.ScreenScaleStore`（`TextUtilities.swift:691-744`）维护进程级单一标量 `scale`；冷后台未初始化前返回 `1.0` | 多屏 / iPad Stage Manager / 外接屏下不同 `displayScale` 互相覆盖失真，后台 `layoutAsync` 默认参数易错误量化 |
| `BSTextLayoutCache`（`TextLayoutCache.swift:155,190-217`）默认 `maxCharacterLength = 6_000`、`totalCostLimit = 50_000`、`countLimit = 500`，底层为 `NSCache`（仅对象引用级、无确定性 LRU 字节预算） | 缺乏按字节精确计费与跨线程可观测命中率，且无法复用未改动段落 Fragment |
| `BSTextDefaultImageLoader`（`BSTextImageLoader.swift:119-166,228-229`）已补齐 `maxAnimatedFrames = 60`、`maxAnimatedPixelSize = 1024`、`scale` 缓存键、EXIF 方向与在途请求合并 | 3.0 直接复用该图片管线接口，仅补齐与瓦片渲染取消令牌的联动，不重复造轮子 |
| 6-Target 工具链已确定为 `swift-tools-version: 6.0`、`.swiftLanguageMode(.v6)`、最低 `iOS 16.0+`；核心层 `BSTextCore` 要求零 `UIKit` 依赖 | `BSTextCore` 内排版快照、度量上下文与缓存 Key 必须仅依赖 `Foundation`、`CoreText`、`CoreGraphics`，确保 `APPLICATION_EXTENSION_API_ONLY=YES` 与未来跨平台可用 |

### 开源标杆核心能力对标

| 维度 | BSText 2.x（`aa40266`） | 美团 `MPITextKit` | Apple `TextKit 2` | `Runestone` | **BSText 3.0（本方案）** |
| --- | --- | --- | --- | --- | --- |
| **排版产物模型** | `TextLayout: NSObject`（5 `lazy var` + `[NSValue]` 装箱） | 不可变 `MPITextRenderer` + `MPITextRenderAttributes` | `NSTextLayoutFragment` 按段不可变产出 | 后台 Tree-sitter + 不可变行度量快照 | `BSLayoutSnapshot`（`Sendable` CoW `struct` + 紧凑值数组 + 侧表索引） |
| **增量排版粒度** | 整篇全文 `CTFramesetter` 重建 $O(N)$ | 单控件级 `Renderer` 复用，无段落增量 | 段落级 `NSTextLayoutFragment` 懒生成 | 可见区域 + 脏行/语法块增量重排 | 段落级 `BSParagraphFragment` 增量重排 + 后续段 Y 平移（特殊形状自动回退） |
| **长图文渲染显存** | 单张离屏位图 + 超限降采样变糊 | 单控件离屏渲染 | 视口驱动 `NSTextViewportLayoutController` 复用 Fragment Layer | 视口可见行复用 Layer/Tile | 双模渲染：阈值内单图极速；超阈值自动切换 **Viewport 条带瓦片**（100% 原生清晰度） |
| **并发与调度模型** | 4 队列 GCD 轮询 + RunLoop `order = 0` 事务 | 主/后台显式派发渲染 | 主线程布局控制器协作 | 后台串行工作流 + 主线程应用快照 | Swift Structured Concurrency 有界优先级调度器 + 协作取消直通绘制循环 |
| **命中测试与空间索引** | `lineRowsEdge` 二分 + 线性遍历 Run/字符 | 基于 TextKit 1 封装 | 片段级命中测试 | 行数组二分 + 列偏移计算 | 段落二分 + 行二分 $O(\log P + \log L_p + R)$，零 `NSValue` 拆箱 |

---

## 3. 目标与非目标

### 3.1 目标

1. **真不可变排版快照（`BSTextCore`）**：交付零 `lazy var`、零 `[NSValue]` 装箱、纯值语义的 `BSLayoutSnapshot`、`BSParagraphFragment`、`BSLineFragment`、`BSGlyphRunMetrics`、`BSAttachmentPlacement`、`BSHighlightRegion` 及显式 `BSTextRenderContext`，并让几何命中查询在任意线程安全运行且无 `@MainActor` 误隔离。
2. **段落级增量排版引擎（`BSTextCore` + `BSTextEditor`）**：针对万字以上富文本文档的常规单段插入/删除/样式修改，仅重排脏段落并平移后续未变段落纵坐标，使 10,000+ 字文档单次按键排版耗时在主/后台目标上达到稳定 $O(\text{脏段长度} + P)$（具体阈值纳入压测基准）。
3. **双模异步高清渲染管线（`BSTextRender`）**：对普通尺寸文本维持单张离屏位图零分块开销；对超大长图文（如 `390 × 20_000 pt @3x`）自动切换至视口驱动条带瓦片渲染（Viewport Tiled Renderer），保持 100% `@3x` 清晰度、零降采样发糊，并将单容器常驻瓦片显存严格控制在 `32 MB` 预算内（全局可配置）。
4. **现代有界并发执行器与帧节奏对齐（`BSTextRender`）**：废弃 `RenderQueueSelector` 与 `TextTransaction` RunLoop observer，以 Swift Structured Concurrency 有界优先级调度器 + 协作取消令牌 `BSRenderTaskToken` 统一驱动排版与绘制，结合 `CADisplayLink`（支持 120Hz ProMotion `preferredFrameRateRange`）合并高频刷新。
5. **平滑兼容层（`BSTextCompat`）**：保留 2.x `TextLayout`、`TextContainer`、`TextLine`、`TextAsyncLayer` 对外投影接口，确保现有调用方无需一次性重写即可升级验证。

### 3.2 非目标

1. **不自研文本塑形（Shaping）引擎**：继续复用 Apple CoreText `CTTypesetter` / `CTLine` 完成字体回退、连字、BiDi 双向排布与复杂脚本（阿语/泰文/印地文）塑形。
2. **不做非矩形/排除路径的跨段局部增量重排**：3.0 中 `path != nil`、`!exclusionPaths.isEmpty` 或 `isVerticalForm == true` 自动回退整容器排版路径。
3. **不重构属性数据模型与文档协议本身**：值类型 `BSTextAttributes`、`BSAttachmentSpec`、`BSHighlightSpec` 与 `BSTextDocument: Codable` 由兄弟 RFC-02 定义，本 RFC 仅消费其不可变契约。
4. **不修改编辑器输入交互与菜单体系**：`UITextInteraction` / `UIEditMenuInteraction` / `UIKeyboardLayoutGuide` 迁移由兄弟 RFC-04 负责。
5. **不重做图片解码管线**：直接复用 `aa40266` 中已完善的 `BSTextImageLoader` 与 `BSTextDefaultImageLoader`（含 `maxAnimatedPixelSize` 与请求合并）。
6. **不做持久化磁盘排版缓存**：排版快照仅驻留进程内存 LRU 缓存，跨启动持久化由文档协议（RFC-02）承载。

---

## 4. 方案设计

### 4.1 核心流程与时序

#### 架构分层与双模渲染主路径

```mermaid
flowchart TD
    A["输入: BSTextDocument / BSAttributedStorage + BSContainerSpec + BSTextRenderContext"] --> B{"是否矩形水平排版?\n(path == nil && exclusionPaths.isEmpty && !isVerticalForm)"}
    B -- "是" --> C["BSParagraphLayoutEngine\n(按段落边界切分 + 复用未脏 BSParagraphFragment)"]
    B -- "否 (特殊路径/竖排)" --> D["Fallback: Whole-Container CTFramesetter\n(复用 sanitizeForCoreText 侧表隔离)"]
    C --> E["装配真不可变 BSLayoutSnapshot\n(CoW 值类型 + 空间索引 + 侧表 Placements/Regions)"]
    D --> E
    E --> F{"尺寸是否超出单图预算?\n(maxSide > 8192 px || pixels > 16_777_216 px)"}
    F -- "否 (Fast Path)" --> G["Single Backing Store Renderer\n(1x 原生 scale 离屏位图)"]
    F -- "是 (Tiled Path)" --> H["BSViewportTiledRenderer\n(容器宽 x 256pt 条带瓦片 + 1x 预渲染边距)"]
    G --> I["BSBoundedRenderExecutor\n(Swift Concurrency 有界优先级 + 协作取消)"]
    H --> I
    I --> J{"绘制前/每行/每 Run\nTask.isCancelled?"}
    J -- "是" --> K["立即丢弃当前位图, 不回写主线程"]
    J -- "否" --> L["BSDisplayCommitCoordinator\n(对齐 120Hz ProMotion 提交 CALayer.contents / 瓦片层)"]
```

#### 编辑触发增量排版与视口瓦片滚动时序

```mermaid
sequenceDiagram
    participant Ed as "BSTextEditor / BSLabelView"
    participant Eng as "BSParagraphLayoutEngine"
    participant Exec as "BSBoundedRenderExecutor"
    participant Cache as "BSTiledBitmapCache (LRU)"
    participant View as "BSViewportRenderHost (MainActor)"

    Ed->>Eng: "提交 EditDelta (range, newLength, prevSnapshot, metrics)"
    Eng->>Eng: "定位脏段落区间 [pStart..pEnd], 其余段复用并计算 Y delta"
    Eng-->>Exec: "产出新 BSLayoutSnapshot (generation = g+1)"
    View->>Exec: "上报 visibleRect + 1x 预渲染边距, 请求可见瓦片"
    Exec->>Exec: "取消已滚出视口或 generation < g+1 的旧 Task"
    loop "每个缺失瓦片 (按距视口中心近->远优先级排序)"
        Exec->>Cache: "查询 TileKey(snapshotID, bandIndex, scale, colorSpace)"
        alt "缓存未命中"
            Exec->>Exec: "按二分查找仅抽取与 bandRect 相交的 BSParagraphFragment"
            Exec->>Exec: "CoreGraphics 绘制 (每行检查 Task.isCancelled)"
            Exec->>Cache: "写入位图并按字节精确计费触发 LRU 淘汰"
        end
        Exec-->>View: "MainActor 校验 generation 一致后挂载瓦片 CALayer"
    end
```

**读图说明**：
- **事务与原子快照边界**：一次编辑操作产生的 `BSLayoutSnapshot` 通过递增 `snapshotID` / `generation` 原子切换，不存在部分段落已更新、部分段落未更新的中间渲染态；新快照生成前，旧快照仍可安全供命中测试与当前屏幕帧使用。
- **幂等校验点**：渲染提交到 `MainActor` 前同时校验 `task.generation == host.activeGeneration` 与 `bandRect` 仍处于 `visibleRect + prefetchMargin` 内，过期任务即使刚完成绘制也不写入图层或污染可见瓦片槽位。
- **协作取消与重试策略**：滚动速度过快或连续快速键入时，通过 `BSRenderTaskToken` / `Task.cancel()` 即刻取消旧任务（取消检查穿透至段落、行、Run 级循环）；单瓦片绘制异常（如内存分配失败）按「释放 LRU 缓存 50% 后重试 1 次」处理，仍失败则跳过本帧并标记该瓦片脏待下次滚动重绘，绝不阻塞主线程或触发进程崩溃。
- **无外部数据库事务**：本引擎为纯端内内存计算，不涉及数据库事务与分布式重试。

#### 核心数据结构设计（`BSTextCore`，零 `UIKit` 依赖）

1. **显式度量上下文 `BSTextRenderContext`（废除 `ScreenScaleStore`）**

```swift
public struct BSTextRenderContext: Hashable, Sendable {
    public let displayScale: CGFloat          // 显式来自 view.traitCollection.displayScale，严禁读全局单例
    public let layoutDirection: BSLayoutDirection // .leftToRight / .rightToLeft
    public let dynamicTypeScale: CGFloat      // 或 contentSizeCategory 标识符
    public let pixelSnapPolicy: BSPixelSnapPolicy // .nearestPixel / .halfPixelStroke / .none
    public let prefersExtendedRange: Bool     // false = 8bpc (4B/px); true = 16bpc (8B/px)
}
```

   - **像素对齐规则**：所有 `pixelRound` / `pixelHalf` / `pixelFloor` / `pixelCeil` 函数均改为接收显式 `displayScale`，彻底消除冷后台读到 `1.0` 和 iPad 多屏互相覆盖问题。

2. **真不可变快照 `BSLayoutSnapshot`（淘汰 5 个 `lazy var` 与 `[NSValue]`）**

```swift
public struct BSLayoutSnapshot: Sendable {
    public let id: UInt64
    public let container: BSContainerSpec
    public let metrics: BSTextRenderContext
    public let paragraphs: [BSParagraphFragment]   // CoW 数组；增量编辑时复用未脏元素（共享底层引用零拷贝）
    public let textBoundingRect: CGRect
    public let textBoundingSize: CGSize
    public let visibleRange: NSRange
    public let rowCount: Int
    public let needTruncation: Bool
    public let truncatedLine: BSLineFragment?
    public let drawFlags: BSLayoutDrawFlags        // OptionSet 位域取代 10 个独立 Bool 属性
    // 紧凑侧表（纯值类型，零 NSValue 装箱）
    public let attachments: [BSAttachmentPlacement]
    public let highlights: [BSHighlightRegion]
}

public struct BSParagraphFragment: Sendable {
    public let paragraphIndex: Int
    public let stringRange: NSRange                // 全文 UTF-16 范围
    public let originY: CGFloat                    // 相对容器内容区顶部（未脏段增量更新时仅 O(1) 平移此值）
    public let height: CGFloat
    public let lines: [BSLineFragment]
    public let contentFingerprint: UInt64          // 段落文本 + 样式指纹，用于精确复用判定
    internal let typesetter: BSImmutableCTTypesetter?
}

public struct BSLineFragment: Sendable {
    public let lineIndex: Int
    public let rowIndex: Int
    public let stringRange: NSRange
    public let baselinePosition: CGPoint           // 相对所在段落局部坐标（originY == 0），平移段无需重建行！
    public let ascent: CGFloat
    public let descent: CGFloat
    public let leading: CGFloat
    public let width: CGFloat
    public let trailingWhitespaceWidth: CGFloat
    public let bounds: CGRect                      // 相对段落局部坐标
    public let runMetrics: [BSGlyphRunMetrics]
    internal let ctLine: BSImmutableCTLine         // 不可变 CoreText 句柄（不含 UIView / 闭包）
}

public struct BSAttachmentPlacement: Sendable {
    public let id: BSAttachmentID
    public let stringRange: NSRange
    public let rect: CGRect                        // 容器绝对坐标（读取时按段落 originY 合成或构建期写入）
    public let spec: BSAttachmentSpec              // 来自 RFC-02 的纯数据描述符
}

public struct BSHighlightRegion: Sendable {
    public let stringRange: NSRange
    public let spec: BSHighlightSpec               // 来自 RFC-02（Tag/URL/Sendable 载荷，无闭包）
    public let visualRects: [CGRect]               // 预先切分好的 BiDi 视觉矩形段
}
```

   - **局部坐标隔离**：`BSLineFragment.baselinePosition` 与 `bounds` 相对于所属 `BSParagraphFragment` 局部原点存储。当第 2 段增删一行导致第 3～N 段下移时，第 3～N 段**无需重新构建 `BSLineFragment` 或 `CTLine`**，仅创建轻量包装新 `originY` 的 `BSParagraphFragment`（复用原 `lines` CoW 引用与 `typesetter`），实现真正的零重排纵向平移。
   - **空间索引与命中复杂度**：命中测试 `(x, y)` 先对 `paragraphs` 按 `[originY, originY + height]` 二分定位段落 $O(\log P)$，再对段内 `lines` 按局部 `y` 二分定位行 $O(\log L_p)$，最后仅检查该行 `runMetrics`（$O(R)$），总体 $O(\log P + \log L_p + R)$，并彻底支持非主线程并发查询（消除 2.x `TextLayout+Geometry.swift` 误标 `@MainActor` 问题）。
   - **CoreText 侧表延续**：继承 2.x `aa40266` 已实测验证零泄漏的 `BSTextAttachmentIndex` 机制，所有进入 `CTTypesetterCreateWithAttributedString` / `CTLineCreateWithAttributedString` 的属性字典均剥离 `UIView`/`CALayer` 与交互载荷，并统一用 `Unmanaged.fromOpaque(...).takeUnretainedValue()` 替换 `unsafeBitCast(CFArrayGetValueAtIndex(...))` 杜绝 CF 桥接 UB。

#### 段落级增量排版引擎规则

1. **段落切分**：按 Unicode 标准行/段分隔符（`\n`、`\r\n`、`\r`、`\u{2029}`；`\u{2028}` 软换行归属同一逻辑段落）建立段落索引。
2. **脏区间定位与重排**：给定 `EditDelta(oldRange, newLength)`：
   - 仅定位受影响段落 `[pStart...pEnd]`；若编辑删除/插入换行符导致段落数变化，仅重建被合并或拆分的那一段，不波及两端未变段；
   - 对每个脏段，使用 `CTTypesetterCreateWithAttributedString` 逐行调用 `CTTypesetterSuggestLineBreak` 与 `CTTypesetterCreateLine` 断行；
   - **跨段属性联动保护**：若段落带有 `textBlockBorder`（代码块背景跨段合并），向前/向后扩展脏范围至连续相同 `textBlockBorder` 的段首/段尾；
   - **最大行数截断联动**：若 `maximumNumberOfRows > 0`，累积行数一旦触达上限立即停止后续段落排版，仅对最后一行执行已修复的 `.start`/`.middle`/`.end` 唯一省略号截断，并将超出部分 `truncatedLine.bounds` 并入包围盒。
3. **自动回退边界**：当 `container.path != nil`、`!container.exclusionPaths.isEmpty` 或 `container.isVerticalForm == true` 时，自动走整容器 `CTFramesetter` 路径（产出单一容器级 `BSParagraphFragment`），保证复杂图文环绕与竖排 CJK 行为 100% 准确。

#### 双模异步渲染管线与显存预算核算

- **模式切换阈值**（复用 2.x `TextAsyncLayer.clampedRenderScale` 的默认边界常量作为切换线，不再降采样）：
  - **单图极速模式（Fast Single-Backing-Store）**：`pixelWidth <= 8_192 && pixelHeight <= 8_192 && pixelArea <= 16_777_216`。典型 Feed 卡片（如 `390 × 120 pt @3x = 1170 × 360 px ≈ 1.68 MB`）单次绘制直出，零瓦片管理开销。
  - **视口条带瓦片模式（Viewport Tiled Renderer）**：任意一边超过 `8_192 px` 或总像素超过 `16_777_216 px`。
    - **瓦片尺寸**：`tileWidth = containerWidth`（`<= 8_192 px`），`tileHeight = 256 pt`（`768 px @3x`）。
    - **典型长图文显存对比（`390 × 20_000 pt @3x = 1170 × 60_000 px`）**：
      - 2.x 原始无保护：`1170 × 60_000 × 4 B ≈ 280.8 MB`（`16bpc` 达 **561.6 MB**，直接 Jetsam OOM）；
      - 2.x `aa40266` 降采样止血：缩放率降至 `0.1365×`（有效 `scale ≈ 0.41x`），不崩溃但文字严重发糊；
      - 3.0 条带瓦片模式：单片 `1170 × 768 × 4 B ≈ 3.43 MB`（`16bpc` 为 `6.86 MB`）。iPhone 视口（`844 pt`）可视 `4` 片 + 上下预渲染各 `1` 片 = `6` 片，**总活跃显存仅 `20.6 MB`**（即使 `16bpc` 也仅 `41.2 MB`），同时保持 **100% 原始 `@3x` 锐利像素**。
    - **超宽横滑/竖排场景**：若 `containerWidth * displayScale > 2_048 px`（例如宽画布或横排超宽竖排卷轴），瓦片自动切换为 `256 pt × 256 pt` 二维网格分块，避免单条带宽度过大。
    - **绘制裁剪优化**：绘制某条带 `bandRect` 时，仅遍历 `originY + height >= bandRect.minY && originY <= bandRect.maxY` 的相交段落与行（二分查找定位起止段落），不遍历全篇万行。
    - **LRU 淘汰与内存告警响应**：瓦片缓存按真实像素字节 `width * height * bytesPerPixel` 计费（替代 `NSCache` 粗糙 count 估算）；收到 `UIApplication.didReceiveMemoryWarningNotification` 时保留当前 `visibleRect` 正在显示的瓦片，立即清空全部预渲染与离屏历史瓦片。
- **瓦片绘制线程安全与动态颜色**：绘制期统一传入显式 `resolvedTraits` / `BSRenderColorPalette`，`TextDrawShadow` / `TextDrawInnerShadow`（保持 2 层透明层优化）与 `TextDrawDebug`（纯 CoreGraphics / `CTLineDraw`，无 `UIGraphicsPushContext`）全链路零 UIKit 全局栈读写。

#### 现代有界并发执行器与 120Hz ProMotion 调度

- **`BSBoundedRenderExecutor`（替代 `RenderQueueSelector`）**：
  - 使用 Swift `actor` 协调的优先级工作队列（`.userVisible` 高于 `.prefetch` 高于 `.background`），最大并行渲染任务数默认 `min(max(activeProcessorCount - 1, 1), 4)`，避免与主线程争抢最后一个性能核或因 `Task.detached` 造成线程过度订阅。
  - **动态优先级重排与防队头阻塞**：当用户快速滚动或打字时，可见视口新任务直接插队至 `.userVisible` 队首，旧一代/已滚出视口任务被标记取消并从等待队列原地摘除（甚至不占 Worker 槽位），彻底消除 2.x 4 条串行队列 round-robin 的队头阻塞。
  - **无空转主线程回调**：被取消任务不再额外向 `MainActor` 派发空的 `didDisplay(layer, false)` 回调（仅在宿主注册了显式取消观察者时回调）。
- **`BSDisplayCommitCoordinator`（替代 `TextTransaction` RunLoop `order = 0`）**：
  - 由 `@MainActor` 单一合并器管理本帧待提交的布局/瓦片更新集合（以强语义 `ObjectIdentifier` + `weak` 校验清除已释放宿主，消除地址复用幽灵丢单）；
  - 优先对齐 SwiftUI / CoreAnimation 同帧刷新周期，需要连续滚动/渐隐动画时绑定 `CADisplayLink` 并设置 `preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)`，无待提交项时自动 `isPaused = true` 零电量开销。

### 4.2 数据库与存储变更

无数据库表结构变更。本 RFC 涉及两类**进程内内存缓存结构**演进（均不落盘，复用既有有界内存管理思路）：

| 表名 / 存储对象 | 变更类型 | 关键字段、索引与唯一约束 | 业务含义与读写归属 | 迁移、回填与回退兼容 |
| --- | --- | --- | --- | --- |
| `BSLayoutCache`（演进自 `BSTextLayoutCache`） | 内存结构重构 | Key：`BSLayoutCacheKey`（`range` 子串 + `contentFingerprint` + `BSContainerSpec` + `BSTextRenderContext`；不含 `userInterfaceStyle`）；精确字节计费 + 双向链表 LRU（默认 `maxCharacterLength = 6_000`、总字节上限 `16 MB`、条目上限 `500`） | `BSTextCore` 归属；读写纯 `BSLayoutSnapshot`（不含 `UIView`/`CALayer` 或闭包）。不复用 `NSCache` 的原因：`NSCache` 无确定性字节淘汰与命中率统计，无法满足长文/瓦片精准显存封顶 | 纯内存缓存无迁移/回填；`BSTextCompat` 中 `BSTextLayoutCache` 转发至新缓存或保留独立开关 |
| `BSTiledBitmapCache`（新建） | 新建内存缓存 | Key：`BSTileKey(snapshotID: UInt64, column: Int, row: Int, scaleQuantized: Int, extendedRange: Bool)`；Value：`CGImage` + 字节成本（`w * h * bpp`）；全局上限 `64 MB` / 单容器上限 `32 MB` | `BSTextRender` 归属；仅服务视口条带瓦片模式，与图片缓存 `BSTextDefaultImageLoader`（不同生命周期与 Key 粒度）隔离 | 纯内存，回滚/关闭瓦片开关后直接清空且零残留 |

### 4.3 配置、开关与关键规则

| 配置 / 开关项 | 默认值 | 归属 | 关闭态 / 阈值行为 |
| --- | --- | --- | --- |
| `BSRenderConfiguration.enableViewportTiling` | `true`（灰度期可动态置 `false`） | `BSTextRender` | 关闭时回退 2.x 单图极速渲染 + `clampedRenderScale` 降采样止血，确保瞬时可回退 |
| `BSRenderConfiguration.singleBitmapMaxDimension` | `8_192` px | `BSTextRender` | 任意边超过该值自动切入视口瓦片模式 |
| `BSRenderConfiguration.singleBitmapMaxPixels` | `16_777_216` px | `BSTextRender` | 总像素超过该值自动切入视口瓦片模式 |
| `BSRenderConfiguration.tileBandHeightPoints` | `256` pt | `BSTextRender` | 垂直条带瓦片高度；超宽场景（`> 2_048 px`）自动切 `256 × 256 pt` 二维瓦片 |
| `BSRenderConfiguration.tilePrefetchBands` | `1`（上下各 1 条带） | `BSTextRender` | 设为 `0` 时仅渲染可见区，降低峰值显存约 33% |
| `BSRenderConfiguration.maxConcurrentRenderTasks` | `min(max(cpuCount - 1, 1), 4)` | `BSTextRender` | 限制后台排版与位图绘制并发上限 |
| `BSLayoutConfiguration.enableParagraphIncrementalLayout` | `true` | `BSTextCore` | 关闭时回退整容器 `CTFramesetter` 路径（用于故障定位与 A/B 基准对比） |
| `BSRenderConfiguration.globalTileCacheByteLimit` | `64 * 1024 * 1024`（64 MB） | `BSTextRender` | 收到系统内存告警时保留可视区瓦片并驱逐其余全部条目 |
| `BSRenderConfiguration.prefersExtendedRange` | `false`（`8bpc` / `4 B/px`） | `BSTextRender` | 显式开启时支持 P3 `16bpc`，瓦片缓存按 `8 B/px` 双倍计费 |

### 4.4 向后兼容

- **客户端与 API 兼容**：
  - `BSTextCore` 与 `BSTextRender` 提供全新 3.0 Swift-native API（`BSLayoutSnapshot`、`BSContainerSpec`、`BSTextRenderContext`、`BSParagraphLayoutEngine`、`BSViewportTiledRenderer`）。
  - `BSTextCompat` 保留 2.x 公开类名与签名（`TextLayout`、`TextContainer`、`TextLine`、`TextAsyncLayer`、`TextTransaction`、`BSTextLayoutCache`）：内部逐步委派给 3.0 引擎，并将 `BSLayoutSnapshot` 的 `[BSLineFragment]` / `[BSAttachmentPlacement]` 投影回只读兼容属性（包括必要时的 `[NSValue]` 桥接），保证旧业务代码平滑升级。
- **数据与运行态兼容**：
  - 本方案不修改 `BSTextDocument` 或归档格式；`BSTextCompat` 中对旧 `TextLayout` 的 `NSSecureCoding` 反序列化保持单向可读，反序列化后内部转为不可变快照。
  - `TextLayoutCache` 延续忽略 `userInterfaceStyle` 的优化（暗黑切换共享缓存，颜色在绘制期解析），并保留 `truncationToken` 完整判等与超长切片拦截策略（防止 2.x 缓存投毒回归）。
  - `BSTextRenderContext` 默认从宿主视图 `traitCollection.displayScale` 显式注入；仅在 `BSTextCompat` 无视图上下文旧重载中安全读取主线程缓存 scale（若未初始化且在后台，记录诊断警告并显式使用传入值）。

### 4.5 中间件相关改动

**无变更**。BSText 为纯端内富文本 SDK，不涉及 RabbitMQ、Temporal 或 Redis 等服务端中间件。本方案涉及的调度器（`BSBoundedRenderExecutor`）、刷新合并器（`BSDisplayCommitCoordinator`）与 LRU 缓存（`BSLayoutCache`、`BSTiledBitmapCache`）均为进程内 Swift 组件，其并发上限、优先级、字节预算与取消语义已在 `4.1` 与 `4.3` 定义。

### 4.6 业务埋点（可选）

**不涉及**。底层渲染内核属于通用基础设施库，严禁内置第三方分析 SDK（如 PostHog）或采集任何文本正文内容；仅提供可选的 `BSRenderTelemetrySink` 协议供宿主 App 按需接入纯数值性能指标（见第 `7` 节）。

---

## 5. 测试与验证

| 验证层级 | 重点验证场景与副作用隔离 |
| --- | --- |
| 服务 / 逻辑自测（`BSTextCore` + `BSTextRender` 单元测试） | 1. 段落增量引擎与全量 `CTFramesetter` 逐行逐字形 `bounds`、`baselinePosition`、`range` 对齐测试（覆盖普通段落、空行、跨段 `textBlockBorder`、插入/删除换行拆分合并、`.start`/`.middle`/`.end` 唯一省略号截断、首行空 run 不污染原点）；<br>2. BiDi 阿语+英文混排多段 `selectionRects` 与 ZWJ/肤色/国旗 Emoji 光标不劈裂测试；<br>3. `BSTextRenderContext` 多 scale（`1x`/`2x`/`3x`）隔离测试与 `BSLayoutCache` 防投毒（`truncationToken` 样式区分、长文小切片拒入）；<br>4. Swift 6 `-strict-concurrency=complete` + **Thread Sanitizer** 全量并发压测（多线程同时读写缓存、创建/销毁 `BSLayoutSnapshot`、高频取消 `BSBoundedRenderExecutor` 任务，要求 0 TSan race、0 MTC/TPC 报警）；<br>5. 瓦片坐标切片完整性测试（用确定性离屏 `CGContext` 拼接全量条带与单图渲染逐像素比对，偏差为 0）。 |
| 端内 / UI 验证（`BSTextRender` + `BSTextEditor` + `BSTextSwiftUI`） | 1. 模拟器加载 `390 × 20_000 pt @3x` 长图文（开启 `enableViewportTiling = true`）：检查任意滚动位置文字像素与 `@3x` 单图一致无模糊，监控进程常驻内存增量 `<= 32 MB`；<br>2. 10,000+ 字文档连续输入 100 次按键与回车换行，验证 `BSTextView` 光标/选区/滚动位置准确无闪烁，且通过 Instruments / Signpost 对比增量 vs 全量排版耗时；<br>3. 模拟内存告警（`didReceiveMemoryWarningNotification`）验证可视区不闪白且离屏瓦片字节数立即下降；<br>4. 验证 `iPad` 外接屏/不同 `displayScale` trait 变化时瓦片清晰度自动刷新；<br>5. 关闭开关 `enableViewportTiling = false` 与 `enableParagraphIncrementalLayout = false` 时行为平滑回退且像素正确。 |
| 端到端 / Staging 联调 | 不适用（独立开源 SDK，以 SPM 全量测试 + TSan + Framework 工程 MTC 测试 + `APPLICATION_EXTENSION_API_ONLY=YES` 构建 + 基准测试与 Snapshot 黄金图测试替代服务端 Staging 联调）。 |

**验收标准**（严格按“前置条件 + 操作/输入 + 可观察结果”判定）：

- 当 `enableParagraphIncrementalLayout = true` 且加载包含 200 段（约 12,000 字）纯水平矩形文档时，执行单段中插入 5 个字符（不跨段换行），观察到：仅 `1` 个 `BSParagraphFragment` 触发 `CTTypesetter` 重排，后续段落 `lines` 引用保持同一 CoW 存储（零重新断行）且 `originY` 精确平移，最终所有行矩形与全量重排结果误差 `<= 0.01 pt`。
- 当容器为 `390 × 20_000 pt`、`displayScale = 3.0`、`enableViewportTiling = true` 时，执行从顶部快速滚动到底部再回到中部，观察到：瓦片渲染有效 `scale == 3.0`（零降采样模糊），`BSTiledBitmapCache` 当前总字节数始终 `<= 64 MB`（单容器 `<= 32 MB`），快速滑过的中间不可见条带在出屏后被协作取消且未挂载至图层树，进程无 OOM / 无闪退。
- 当同时并发发起 200 个 `BSBoundedRenderExecutor` 排版与绘图任务并随机取消其中 100 个，运行在 `-enableThreadSanitizer YES` 与 `.swiftLanguageMode(.v6)` 下时，观察到：0 编译错误、0 TSan 数据竞争、0 主线程检查器报警、0 后台线程 `UIView`/`CALayer` `deinit`。
- 当 `container.path != nil` 或 `!container.exclusionPaths.isEmpty` 或 `container.isVerticalForm == true` 时，执行任意编辑触发排版，观察到：引擎自动走整容器 `CTFramesetter` 回退路径，产物与 2.x 基线逐行对齐。
- 当 `enableViewportTiling = false` 时，渲染 `390 × 20_000 pt @3x` 长图文，观察到：自动回退至单图极速模式 + `clampedRenderScale` 保护，无崩溃且像素不超过 `16_777_216 px`。
- 当收到 `UIApplication.didReceiveMemoryWarningNotification` 且当前有 12 个已缓存瓦片（可视区 4 个、离屏 8 个）时，观察到：8 个离屏瓦片被立即驱逐，4 个可视区瓦片保留且界面无瞬时白屏。

---

## 6. 发布顺序与回滚方案

- **发布顺序**（按依赖由底向上推进，支持分阶段 PR 合入与灰度）：
  1. **阶段 A — `BSTextCore` 真不可变内核落地**：新增 `BSTextRenderContext`、`BSLayoutSnapshot`、`BSLineFragment`、`BSParagraphFragment`、`BSLayoutCache`（含字节 LRU），保持 2.x `TextLayout` 并存不受影响；完成 `BSTextCore` Swift 6 + TSan + 像素对齐单测。
  2. **阶段 B — `BSParagraphLayoutEngine` 接入与基准门禁**：接入段落级增量排版引擎与全量回退开关 `enableParagraphIncrementalLayout`；在 CI 增加 12k 字文档增量排版基准阈值（`.xcbaseline` 或显式断言）。
  3. **阶段 C — `BSTextRender` 双模渲染与并发执行器上线**：交付 `BSBoundedRenderExecutor`、`BSViewportTiledRenderer`、`BSTiledBitmapCache`、`BSDisplayCommitCoordinator`，开关 `enableViewportTiling` 先在内部 Demo 与压测验收通过后设默认 `true`。
  4. **阶段 D — `BSTextEditor` / `BSTextSwiftUI` / `BSTextCompat` 切换**：`BSLabel`、`BSTextView`、`BSLabelView` 接入 3.0 管线，`BSTextCompat` 投影旧版只读 `TextLayout` 壳；运行全量门禁（SPM、TSan、Framework MTC、`APPLICATION_EXTENSION_API_ONLY=YES`、Snapshot 黄金图）。
- **回滚与止损方案**：
  - 线上若发现瓦片缝隙/闪烁/异常显存上涨：宿主可在运行期将 `BSRenderConfiguration.enableViewportTiling = false`，秒级切回单图模式 + `clampedRenderScale` 降采样安全路径，并清空 `BSTiledBitmapCache`。
  - 若发现某类极端脚本或属性在段落增量重排下出现换行偏差：将 `BSLayoutConfiguration.enableParagraphIncrementalLayout = false`，秒级回退整容器 `CTFramesetter` 路径，零数据破坏。
  - 若需整体回退至 2.x 行为，依赖 `BSTextCompat` 兼容层或直接回滚 SDK 包版本（无任何持久化存储结构变更，回滚零脏数据）。

---

## 7. 可观测性与运维

本 SDK 保持零第三方依赖与隐私安全，不内置外部上报后台；通过可选轻量协议 `BSRenderTelemetrySink`（默认 `nil` 零开销）与 `os.signpost`（`OSSignposter`，iOS 15.0+ 原生）输出纯数值运行指标供宿主 App 与开发期 Instruments 排查：

| 类别 | 指标 / 日志 / 入口 | 用途、告警阈值与处理方式 |
| --- | --- | --- |
| 技术指标与告警（`os.signpost` + `BSRenderTelemetrySink`） | 1. `layout.paragraph.dirtyCount` / `layout.paragraph.durationMs`<br>2. `render.mode`（`single` / `tiled`）与 `render.tile.durationMs`<br>3. `render.tile.cancelledCount` / `cache.tile.bytes` / `cache.layout.hitRate`<br>4. `render.executor.queueDepth` | 供宿主接入自身监控与 CI 基准：单段增量排版 P95 目标 `< 2 ms`、单条带瓦片绘制 P95 目标 `< 4 ms`（留足 120Hz `8.33 ms` 帧预算）；若 `cache.tile.bytes` 持续高于预算或 `render.executor.queueDepth > 32`，排查是否未及时取消离屏任务或 `tilePrefetchBands` 过大 |
| 结构化日志（`os.Logger`，子系统 `com.BlueSky.BSText.Render`） | 统一事件码前缀：`BSTEXT_LAYOUT_FALLBACK`（回退整容器原因枚举）、`BSTEXT_TILE_OOM_RETRY`（单瓦片分配失败驱逐重试）、`BSTEXT_SCALE_UNSPECIFIED`（兼容层未显式传入 `displayScale`） | 严禁打印任何文本内容、URL、附件数据或用户标识，仅记录枚举原因、字符数、像素宽高、`snapshotID` 与耗时，供线上排障定位 |
| 业务埋点 | 不涉及（对应 `4.6`） | 基础设施库不产生业务埋点，不采集敏感正文 |
| 运维 / 补偿入口 | `BSLayoutCache.shared.removeAll()`、`BSTiledBitmapCache.shared.purgeOffscreen()`、`BSRenderConfiguration` 运行期开关 | 宿主在低内存、退出重内容页或灰度异常时可直接调用清理或关闭开关降级；无需人工脚本或生产库介入 |
