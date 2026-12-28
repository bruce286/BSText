# BSText 3.0 RFC-02：纯值类型属性模型、Swift 6 严格并发（清零 `@unchecked Sendable`）与 Codable 文档协议技术方案

| 关联 Issue | BSTEXT-3.0-RFC-02 | 方案状态 | 已落地验证（M2 完成） |
| --- | --- | --- | --- |
| **负责人** | @attr-dsl | **涉及端** | iOS（Swift Package：`BSTextCore` / `BSTextRender` / `BSTextEditor` / `BSTextSwiftUI` / `BSTextYYImage` / `BSTextCompat`） |
| **PRD 链接** | 不适用（基础库 3.0 架构演进 RFC） | **设计稿** | 不适用 |

---

## 1. 摘要

- **核心结论**：本方案将 BSText 的属性数据模型从 2.x 混杂可变 `NSObject` 引用类、`NSKeyedArchiver` 二进制归档与非 `@Sendable` 内联闭包的双轨结构，彻底重构为单一权威的不可变值类型体系（`BSTextAttributes` + `BS*Spec`），全面启用 `swift-tools-version: 6.0` 与 `.swiftLanguageMode(.v6)`，将生产代码中实测存在的 **45 处 `@unchecked Sendable`** 与 **12 处 `nonisolated(unsafe)`** 全部清零。同时引入原生 `Foundation.AttributedString` `AttributeScope` 集成与跨端可 JSON 持久化的 `BSTextDocument: Codable, Sendable` 协议，并把交互回调（`BSHighlightAction`）与视图附件实例（`BSAttachmentViewProvider`）完全剥离出文档数据层。本期覆盖 `BSTextCore`、`BSTextRender`、`BSTextEditor`、`BSTextSwiftUI`、`BSTextYYImage` 与只读迁移层 `BSTextCompat`，不涉及 Android/Web 渲染端，也不支持 3.0 写入数据逆向回退为 2.x `TextArchiver` 二进制格式。

**待确认事项（定稿前清零或明确假设）：**

| 待确认问题 | 当前假设 / 备选方案 | 确认人 | 结论 |
| --- | --- | --- | --- |
| `BSTextCompat` 对 2.x `TextArchiver` 数据的支持周期与是否保留运行时 `NSKeyedUnarchiver` | 默认在 3.0.x 保留只读单向导入（`requiresSecureCoding = true` + 严格白名单），计划 3.2 移除 | @架构负责人 | 已确认并落地（`BSTextLegacyMigrator`） |
| `BSColorValue` 对 iOS 动态语义色（`UIColor.label` / `systemBlue`）的序列化编码方式 | 默认使用开放字符串 `semanticToken` + 浅/深色 `sRGBA` 回退双写，备选仅存 `sRGBA` | @设计系统 / @iOS | 已确认并落地（双写方案） |
| `BSTextDocument` 顶层容器是否需要携带内联字体字重/样式表（Font Registry）以跨端对齐排版 | 默认仅存 `family` / `size` / `weight` / `traits` / `textStyle`，不嵌入二进制字体文件 | @iOS / @服务端 | 已确认并落地（仅存 `BSFontSpec`） |
| `BSAttachmentID` 的默认底层类型选用 `String` 还是 `UUID` | 默认采用 `struct BSAttachmentID: RawRepresentable, Hashable, Codable, Sendable { let rawValue: String }` 以兼容业务服务端字符串 ID | @iOS / @服务端 | 已确认并落地（`String`） |

**TODO（技术评审会议上记录的待办事项）：**

| TODO | 修改方案 | 确认人 | 结论 |
| --- | --- | --- | --- |
| 待评审后补充 | 暂无 | @iOS | 待处理 |

---

## 2. 背景与问题

- **一句话背景与核心问题**：BSText 2.x 在保持 ObjC/YYText 兼容的前提下局部修补了 `NSSecureCoding`、值判等和 `DSL/` 封装，但底层仍依赖可变引用模型与假并发安全标注，既违反 `NSAttributeDictionary` 不变量引发跨串状态篡改风险，又因内嵌非 `@Sendable` 闭包和 `UIView` 实例导致泄漏、无法跨线程传递且无法安全序列化。
- **系统现状与约束表**（基于 commit `aa40266` 只读核查）：

| 现状 / 既有实现 | 对本需求的影响与约束 |
| --- | --- |
| 全仓生产代码 **43 文件 / 25,218 行**（单 Target 40 文件 / 24,368 行；另 `BSTextSwiftUI` 760 行 + `Adapters` 90 行），含 **672 处 `@objc`**、**41 处 `: NSObject`** | 3.0 拆分为 6 个独立 Target（`BSTextCore`、`BSTextRender`、`BSTextEditor`、`BSTextSwiftUI`、`BSTextYYImage`、`BSTextCompat`），历史 ObjC/YYText API 必须隔离进 `BSTextCompat`，Core 层禁止引入 UIKit 视图状态 |
| 实测存在 **45 处 `@unchecked Sendable`** 与 **12 处 `nonisolated(unsafe)`**（分布于 `TextAttribute.swift`、`TextLayout.swift`、`BSTextImageLoader.swift`、`BSLabel.swift`、`BSTextView.swift` 等） | 无法真正通过 Swift 6 编译器数据竞争检查；3.0 以 `.swiftLanguageMode(.v6)` 为硬性编译门禁，最低部署目标提升至 `iOS 16.0+` |
| 2.x 在 `TextAttribute.swift` 中为 `TextBackedString`/`TextBinding`/`TextShadow`/`TextDecoration`/`TextBorder` 实现了基于值的 `isEqual(_:)` 与 `hash`，但这些类仍拥有公开可变 `var` 属性 | **根因 1（跨串篡改炸弹）**：Foundation `NSAttributeDictionary` 会按 `isEqual`/`hash` 对属性值执行 interning 去重合并。两个独立区间或两个独立 `NSAttributedString` 只要存入值相等的可变 `TextBorder`/`TextShadow`，底层就可能共享同一对象指针，修改一处会静默篡改另一处 |
| `TextHighlight`（`TextAttribute.swift:883-908`）内嵌非 `@Sendable` 闭包 `tapAction`/`longPressAction`；`TextAttachment` 直接持有 `UIView`/`CALayer` | **根因 2（泄漏与不可序列化）**：闭包隐式强捕获 `UIViewController` 或 Cell 引发循环引用与跨线程析构崩溃；CoreText 内部属性字典缓存强持有 `TextHighlight`/`TextAttachment`（iOS 26.5 实测确认）；归档与剪贴板必须静默丢弃闭包和视图 |
| `BSTextStyles.swift` 虽引入值类型 DTO，但 `BSTextBuilderSpan` 在链式调用阶段就调用 `toText*()` 提前分配可变引用对象；`BSTextAttributedStringBridge.swift` 仅覆盖 14 个 UIKit 标准键 | 新旧两套模型双轨割裂，`AttributedString` 与 `NSAttributedString` 双向转换仍依赖有损过滤与降级报告，无法作为统一的持久化与跨端传输模型 |
| `TextArchiver.swift` 基于 `NSKeyedArchiver` 二进制归档，依赖 45 个白名单类和历史 Swift 私有 mangled 类名别名 | 归档格式耦合 Apple ObjC 类名与运行期版本，Android/Web/服务端均无法读写，且存在历史反序列化维护负担 |
| `Package.swift` 当前为 `swift-tools-version: 5.9`、`.iOS(.v13)`，实验性开启 `StrictConcurrency` | 升级至 `swift-tools-version: 6.0`、`.swiftLanguageMode(.v6)`、`.iOS(.v16)` 后可直接使用 `os.OSAllocatedUnfairLock`，iOS 18+ 通过 `#available` 渐进启用 `Synchronization.Mutex` / `Atomic` |

---

## 3. 目标与非目标

### 3.1 目标

1. **单一权威纯值类型属性模型**：开发者在 `BSTextCore` 中仅通过不可变 CoW `Sendable` 结构体（`BSTextAttributes`、`BSBorderStyle`、`BSShadowStyle`、`BSDecorationStyle`、`BSRubySpec`、`BSAttachmentSpec`、`BSHighlightSpec`、`BSHighlightAction`）描述全部富文本样式与语义交互，彻底消除双轨 DTO 与 `NSAttributeDictionary` 可变对象 interning 篡改风险。
2. **Swift 6 严格并发零豁免**：全仓生产代码（含 6 个 Target）在 `swift-tools-version: 6.0` + `.swiftLanguageMode(.v6)` 下零警告编译，实测 **45 处 `@unchecked Sendable` → 0 处**，**12 处 `nonisolated(unsafe)` → 0 处**。
3. **交互行为与视图实例化彻底外置**：高亮点击改为纯数据 `BSHighlightAction`（URL / 强类型路由 Tag / `Sendable` 载荷），由视图层统一 `onAction` 分发；附件在文档内仅保存 `BSAttachmentSpec` 与强类型 `BSAttachmentID`，运行时视图由 `@MainActor` `BSAttachmentViewProvider` 注册表按需创建与回收，实现零闭包捕获泄漏。
4. **原生 `Foundation.AttributedString` 深度集成**：提供 `AttributeScopes.BSTextAttributes`，支持在 `AttributedString` 上原生读写边框、多级阴影、自定义装饰线、Ruby 注音、绑定、附件描述符、语义高亮与行级方向属性，零有损过滤。
5. **跨端可持久化 `BSTextDocument` 协议**：提供带显式 Schema 版本号（`schemaVersion: Int`）的 `BSTextDocument: Codable, Sendable, Equatable, Hashable`，支持 JSON 序列化/反序列化，并对未来版本的未知属性/Action/附件类型实施“读宽写严”安全降级。
6. **存量 2.x 数据单向只读迁移**：在 `BSTextCompat` 中提供 `BSTextLegacyMigrator.importArchivedData(_:)`，安全只读解档 2.x `TextArchiver` 二进制数据（`requiresSecureCoding = true` + 严格白名单）并转换为 `BSTextDocument`，输出未迁移项诊断报告。

### 3.2 非目标

1. 不在 `BSTextCore` 或 `BSTextDocument` 中支持序列化闭包、任意 `UIView`/`CALayer` 实例或不可移植的 `CTRunDelegate` 函数指针。
2. 不提供将 3.0 `BSTextDocument` 逆向导出为 2.x `TextArchiver` 二进制归档的能力。
3. 不改变 `BSTextRender` 的排版算法与瓦片渲染细节（由 RFC-03 负责）及 `BSTextEditor` 的原生输入交互细节（由 RFC-04 负责）。
4. 不在 3.0 主库（`BSTextCore` / `BSTextRender`）中保留 `@objc` 属性模型类或 `NSAttributedString` 全局 `bs_*` 扩展；所有 ObjC 兼容面仅收敛在独立可选的 `BSTextCompat` Target。

---

## 4. 方案设计

### 4.1 核心流程与时序

#### 4.1.1 写入、并发排版与交互分发主路径

```mermaid
flowchart TD
    A["输入源: DSL / AttributedString / JSON / 2.x 归档"] --> B{"输入类型判定"}
    B -->|"DSL / AttributedString"| C["构建不可变 BSTextDocument (pure Sendable)"]
    B -->|"JSON Data"| D["JSONDecoder 解码 + Schema 校验与读宽降级"]
    B -->|"2.x TextArchiver Data"| E["BSTextCompat 安全只读解档 + 转换诊断"]
    D --> C
    E --> C
    C --> F["BSTextCore: 值类型 runs + BSAttachmentSpec + BSHighlightSpec"]
    F --> G["后台 Task: 生成 BSLayoutSnapshot (侧表分离, 零 UIView/闭包)"]
    G --> H["@MainActor 渲染层: BSAttachmentViewProvider 按 BSAttachmentID 挂载视图"]
    H --> I["用户点击命中 BSHighlightRegion"]
    I --> J["@MainActor 分发 BSHighlightAction (URL / RouteTag / Payload)"]
```

#### 4.1.2 交互回调与附件视图生命周期时序

```mermaid
sequenceDiagram
    participant App as App / ViewController
    participant Doc as BSTextDocument (Sendable)
    participant Render as BSLayoutEngine (后台并发域)
    participant View as BSLabel / BSLabelView (@MainActor)
    participant Prov as BSAttachmentViewProvider (@MainActor)

    App->>Doc: 创建文档 (含 BSAttachmentID + BSHighlightAction)
    Doc->>Render: 零拷贝值传递 (Swift CoW, 零 Box)
    Render-->>View: 返回不可变 BSLayoutSnapshot (含附件位置与高亮区域侧表)
    View->>Prov: resolveView(for: BSAttachmentSpec)
    Prov-->>View: 返回并复用 UIView (按 ID 池化)
    View->>App: 用户点击高亮 → 触发 onAction(BSHighlightAction, BSHighlightContext)
    App->>App: 路由跳转 (文档未持有 self 或闭包, 销毁即零泄漏)
```

- **读图说明**：
  - **数据与运行时边界**：`BSTextDocument` 内部所有字段均为不可变 `Sendable` 值类型，后台排版域无需加锁或包装任何 `Unchecked*Box`。运行时视图实例和业务路由闭包永远停留在 `@MainActor` 视图宿主侧，从根源阻断 CoreText 缓存持有业务对象。
  - **幂等与降级校验点**：外部 JSON 仅在解码边界执行一次 Schema 版本、区间越界（UTF-16 / `Unicode.Scalar` 边界）与未知类型降级校验；内部排版与渲染全流程依赖强类型不变量流转，不重复做防御性判断。
  - **取消规则**：后台排版任务通过 Swift Structured Concurrency `Task` 协作取消；视图销毁时 `@MainActor` 自动回收 `BSAttachmentViewProvider` 持有的复用池视图，文档自身不涉及任何析构线程约束。

### 4.2 数据库与存储变更

BSText 为客户端基础库，不直接操作服务端关系型数据库；本节定义其本地/跨端持久化文档协议 **`BSTextDocument`（Schema v1）** 及对 2.x 本地缓存数据的迁移策略。**不复用 2.x `TextArchiver` 二进制归档格式的原因**：`NSKeyedArchiver` 强绑定 Apple ObjC 类名、白名单与 Swift mangled 符号，无法跨端（Android/Web/服务端）解析，也无法对未来版本新增的枚举值/属性键实现无损读宽降级。

| 存储对象 | 变更类型 | 关键字段、索引与约束 | 业务含义与读写归属 | 迁移、回填与回退兼容 |
| --- | --- | --- | --- | --- |
| `BSTextDocument` (JSON Schema v1) | 新建协议（`Codable, Sendable`） | `schemaVersion: Int`（当前 `1`）、`plainText: String`、`runs: [BSTextDocumentRun]`（按 UTF-16 `location`/`length` 严格递增且不越界）、`attachments: [BSAttachmentID: BSAttachmentSpec]`、`unknownExtensions: [String: BSJSONValue]` | 归属 `BSTextCore` 读写；承载纯数据富文本内容、样式、语义高亮与附件描述符，不含运行时闭包与视图实例 | 读端接受 `schemaVersion <= 1` 或更高版本（未知字段写入 `unknownExtensions` 透传保留，未知属性键安全忽略并记录诊断）；写端固定输出 `schemaVersion = 1` 与已知合法字段（读宽写严）。不支持逆向导出为 2.x 二进制格式 |
| `BSTextDocumentRun` | 新建子结构 | `range: BSTextUTF16Range`、`attributes: BSTextAttributes`（全部可选字段缺省省略，不序列化 `null`） | 描述单一连续样式区间；相同样式相邻 Run 在编码边界自动合并减小体积 | 解码边界一次校验 `location >= 0 && length > 0 && location + length <= plainText.utf16.count`；越界 Run 丢弃并记入解码报告 |
| `BSAttachmentSpec` | 新建子结构 | `id: BSAttachmentID`、`kind: BSAttachmentKind`（开放字符串：`"image"` / `"symbol"` / `"badge"` / `"remoteImage"` / `"customView"` / 未知字符串）、`size: BSSize`、`alignment: BSVerticalAlignment`、`contentMode: BSContentMode`、`insets: BSEdgeInsets`、`backedText: String?`、`deleteConfirm: Bool`、`payload: [String: BSJSONValue]` | 纯数据附件描述；`remoteImage` 存 `url` 与占位尺寸，`symbol` 存 SF Symbol 名与 tint，`customView` 仅存业务类型 ID 与参数 | 遇到未知 `kind` 时解码为 `.unknown(rawKind, payload)`，渲染端按 `size` 占位或回退展示 `backedText`，不抛错崩溃 |
| `BSHighlightSpec` / `BSHighlightAction` | 新建子结构 | `pressedStyle: BSHighlightVisualStyle?`、`action: BSHighlightAction`（开放式 tagged union：`url(URL)` / `route(tag: String, params: [String: BSJSONValue])` / `entity(kind: String, value: String)` / `unknown(type: String, payload: BSJSONValue)`）、`accessibilityLabel: String?` | 替代 2.x `TextHighlight`（移除 `tapAction`/`longPressAction` 闭包与无约束 `NSDictionary`） | 遇到未知 `action.type` 时解码为 `.unknown`，点击时安全透传给宿主默认处理器或忽略 |
| 2.x `TextArchiver` 二进制缓存 | 单向只读迁移 | 无格式变更；通过 `BSTextCompat.BSTextLegacyMigrator.importArchivedData(_:)` 读取 | 仅归属 `BSTextCompat`（只读导入），业务方按需在读取旧缓存时懒迁移并回写为 `BSTextDocument` JSON | 开启 `requiresSecureCoding = true` 与严格白名单；可无损迁移文本、字体、颜色、边框、阴影、装饰线、Ruby、附件尺寸与 `userInfo` 中的 URL；闭包与 `UIView`/`CALayer` 记录进 `migrationReport.droppedItems` 不阻断导入 |

#### 核心值类型模型定义（`BSTextCore`）

```swift
public struct BSColorValue: Codable, Hashable, Sendable {
    public struct RGBA: Codable, Hashable, Sendable {
        public var r: Double, g: Double, b: Double, a: Double
    }
    public var light: RGBA
    public var dark: RGBA?
    public var semanticToken: String? // 例如 "label", "secondaryLabel", "systemBlue"
}

public struct BSShadowStyle: Codable, Hashable, Sendable {
    public var color: BSColorValue?
    public var offset: BSSize
    public var radius: Double
    public var blendMode: BSBlendMode
    public var subShadows: [BSShadowStyle] // 支持真递归链，避免 2.x 树压平 Bug
}

public enum BSLineThickness: String, Codable, Hashable, Sendable {
    case none, single, thick, double
}

public enum BSLinePattern: String, Codable, Hashable, Sendable {
    case solid, dot, dash, dashDot, dashDotDot, circleDot
}

public struct BSLineStyle: Codable, Hashable, Sendable {
    public var thickness: BSLineThickness
    public var pattern: BSLinePattern
}

public struct BSDecorationStyle: Codable, Hashable, Sendable {
    public var lineStyle: BSLineStyle
    public var width: Double?
    public var color: BSColorValue?
    public var shadow: BSShadowStyle?
}

public struct BSBorderStyle: Codable, Hashable, Sendable {
    public var lineStyle: BSLineStyle
    public var strokeWidth: Double
    public var strokeColor: BSColorValue?
    public var fillColor: BSColorValue?
    public var cornerRadius: Double
    public var insets: BSEdgeInsets
    public var lineJoin: BSLineJoin
    public var shadow: BSShadowStyle?
}

public struct BSRubySpec: Codable, Hashable, Sendable {
    public var alignment: BSRubyAlignment
    public var overhang: BSRubyOverhang
    public var sizeFactor: Double
    public var textBefore: String?
    public var textAfter: String?
    public var textInterCharacter: String?
    public var textInline: String?
}

public struct BSTextAttributes: Codable, Hashable, Sendable {
    public var font: BSFontSpec?
    public var foregroundColor: BSColorValue?
    public var backgroundColor: BSColorValue?
    public var kern: Double?
    public var baselineOffset: Double?
    public var strokeColor: BSColorValue?
    public var strokeWidth: Double?
    public var paragraphStyle: BSParagraphSpec?
    public var shadow: BSShadowStyle?
    public var innerShadow: BSShadowStyle?
    public var underline: BSDecorationStyle?
    public var strikethrough: BSDecorationStyle?
    public var border: BSBorderStyle?
    public var backgroundBorder: BSBorderStyle?
    public var blockBorder: BSBorderStyle?
    public var ruby: BSRubySpec?
    public var binding: BSBindingSpec?
    public var backedString: String?
    public var attachmentID: BSAttachmentID?
    public var highlight: BSHighlightSpec?
    public var glyphTransform: BSAffineTransform?
}
```

> 设计要点：所有样式结构均为不可变值类型（CoW 数组/字符串承载递归字段），天然满足 `Equatable`、`Hashable`、`Codable`、`Sendable`，从根本上杜绝 `NSAttributeDictionary` 对可变对象 interning 的跨串篡改风险。

#### `Foundation.AttributedString` 原生 `AttributeScope` 定义

```swift
public extension AttributeScopes {
    struct BSTextAttributes: AttributeScope {
        public let border: BSBorderAttribute
        public let backgroundBorder: BSBackgroundBorderAttribute
        public let blockBorder: BSBlockBorderAttribute
        public let shadow: BSShadowAttribute
        public let innerShadow: BSInnerShadowAttribute
        public let underline: BSUnderlineAttribute
        public let strikethrough: BSStrikethroughAttribute
        public let ruby: BSRubyAttribute
        public let binding: BSBindingAttribute
        public let backedString: BSBackedStringAttribute
        public let attachment: BSAttachmentAttribute
        public let highlight: BSHighlightAttribute
        public let glyphTransform: BSGlyphTransformAttribute
        public let uiKit: UIKitAttributes
        public let foundation: FoundationAttributes
    }
    var bsText: BSTextAttributes.Type { BSTextAttributes.self }
}
```

同时扩展 `AttributeDynamicLookup` 提供 `attr.bsBorder`、`attr.bsHighlight`、`attr.bsAttachment` 等原生动态下标，开发者可直接利用 `AttributedString` + `BSTextDocument` 双向无损互转（不再受 2.x 14 键白名单限制）。

### 4.3 配置、开关与关键规则

#### 4.3.1 编译配置与渐进并发原语

| 配置项 | 值 / 默认值 | 关闭态 / 低版本行为 |
| --- | --- | --- |
| `swift-tools-version` | `6.0` | 无回退（3.0 基线要求） |
| `.swiftLanguageMode(.v6)` | 全 6 个 Target 强制开启 | 不允许新增 `@unchecked Sendable` 或 `nonisolated(unsafe)` |
| 最低部署平台 | `iOS 16.0` | 锁原语默认使用 `os.OSAllocatedUnfairLock<State>`（零 `@unchecked Sendable`） |
| iOS 18+ 渐进增强 | `#available(iOS 18.0, *)` 内部锁与计数器优先使用 `Synchronization.Mutex<State>` / `Synchronization.Atomic<Int>` | iOS 16–17 自动编译/运行 `OSAllocatedUnfairLock` 分支，对外 API 语义完全一致 |
| `BSTextDocument.encoder` 默认策略 | 省略 `nil` 字段、保留未知扩展透传 | 严禁输出 `null` 占键以防旧端解码差异 |

#### 4.3.2 45 处 `@unchecked Sendable` 全量清零处置表（commit `aa40266` 实测对账）

经 `git grep -n "@unchecked Sendable" BSText/` 实测共 **45 处**，按四类彻底清零：**Bucket A 转纯值类型 `Sendable`（20 处）+ Bucket B 收敛至 `@MainActor`（9 处）+ Bucket C 改用 `OSAllocatedUnfairLock` / `Mutex` / `actor`（9 处）+ Bucket D 随重构直接删除（7 处）= 45 处**。

| 处置分类 | 数量 | 具体位置（`路径:行号` 与类型名） | 3.0 替代方案 |
| --- | --- | --- | --- |
| **A. 转纯不可变 `Sendable` 值类型** | 20 | `BSText/Component/BSTextUndoManager.swift:12` `BSTextUndoDelta`；`BSText/Component/TextContainer.swift:57` `TextContainer`；`BSText/Component/TextDebugOption.swift:35` `TextDebugOption`；`BSText/Component/TextLayout.swift:45` `TextLayout`；`BSText/Component/TextLine.swift:16` `TextLine`；`BSText/DSL/BSTextStyles.swift:11,81,119` `BSTextShadowStyle`/`BSTextDecorationStyle`/`BSTextBorderStyle`；`BSText/String/TextRubyAnnotation.swift:22` `TextRubyAnnotation`；`BSText/String/TextRunDelegate.swift:40` `TextRunDelegate`；`BSText/Utility/BSTextImageLoader.swift:28` `BSTextLoadedImage`；`BSText/Utility/TextAsyncLayer.swift:296,301` `UncheckedColorBox`/`DisplayTaskSnapshot`；`BSText/Utility/TextAttribute.swift:261,322,383,518,647,800,883` `TextBackedString`/`TextBinding`/`TextShadow`/`TextDecoration`/`TextBorder`/`TextAttachment`/`TextHighlight` | 全部重构为 `struct`/`enum` 并用 `BSColorValue`/`CGColor`/`CGImage`/纯数据描述符取代 UIKit 可变引用字段；历史类迁入 `BSTextCompat` 仅作主线程/只读转换 |
| **B. 收敛至 `@MainActor` UI 层** | 9 | `BSText/BSLabel.swift:1190,1195,1738` `ReleaseBox`/`LayoutReleaseBox`/`AsyncDisplayLayoutBox`；`BSText/BSTextView.swift:2150` `UncheckedEffectViewsBox`；`BSText/DSL/BSTextAttachmentFactory.swift:170` `UncheckedAsyncImageViewBox`；`BSText/DSL/BSTextBuilder.swift:725` `UncheckedBSLabelBox`；`BSText/Utility/TextAsyncLayer.swift:291,314` `UncheckedLayerBox`/`TextAsyncLayerDisplayTask`；`BSText/Utility/WeakTimerProxy.swift:13` `WeakTimerProxy` | `BSLayoutSnapshot` 彻底不含 UIKit 视图引用，异步提交直接通过 `Task { @MainActor [weak self] in ... }` 隔离传递；定时器迁移至 `@MainActor` `Task.sleep` |
| **C. 显式安全锁或 `actor` 封装** | 9 | `BSText/Component/TextDebugOption.swift:28` `DebugOptionStore`；`BSText/Component/TextLayoutCache.swift:151` `BSTextLayoutCache`；`BSText/String/TextArchiver.swift:72` `AllowedClassRegistry`；`BSText/String/TextRunDelegate.swift:12` `ActiveRunDelegateBufferRegistry`；`BSText/Utility/BSTextImageLoader.swift:17,93,115,403` `URLSessionLoadTask`/`CoalescedImageLoadHandle`/`BSTextDefaultImageLoader`/`BSTextImagePipeline`；`BSText/Utility/TextAsyncLayer.swift:349` `TextSentinel` | iOS 16+ 使用 `os.OSAllocatedUnfairLock<State>`（iOS 18+ `#available` 切换 `Synchronization.Mutex` / `Atomic<Int>`）或 `actor`（`BSTextDefaultImageLoader`、`BSTextLayoutCache`），彻底消除手写 `NSLock` + `@unchecked Sendable` |
| **D. 随 3.0 架构重构直接淘汰** | 7 | `BSText/Component/TextLayout.swift:11,18` `UncheckedAttributedStringBox`/`UncheckedMainThreadReleaseBox`；`BSText/String/TextParser.swift:11` `UncheckedMutableAttributedStringBox`；`BSText/Utility/TextAsyncLayer.swift:12,306` `RenderQueueSelector`/`UncheckedImageBox`；`BSText/Utility/TextTransaction.swift:47` `TextTransaction`；`BSText/Utility/TextUtilities.swift:691` `ScreenScaleStore` | 由不可变 `BSTextDocument`、RFC-03 `BSTextRenderContext`、Structured Concurrency 有界执行器与 `CGImage`（天然 `Sendable`）直接取代，整类删除 |

#### 4.3.3 12 处 `nonisolated(unsafe)` 全量清零处置表（commit `aa40266` 实测对账）

经 `git grep -n "nonisolated(unsafe)" BSText/` 实测共 **12 处**，按两类彻底清零：**归 `@MainActor`（10 处）+ 转只读 `CharacterSet` 常量（2 处）= 12 处**。

| 处置分类 | 数量 | 具体位置（`路径:行号` 与成员名） | 3.0 替代方案 |
| --- | --- | --- | --- |
| **归 `@MainActor` 隔离并移除标注** | 10 | `BSText/BSLabel.swift:798` `longPressTimer`；`BSText/BSTextView.swift:868,869,870,885,886,889` `_selectionView`/`_magnifierCaret`/`_magnifierRanged`/`_longPressTimer`/`_autoScrollTimer`/`_selectionDotFixTimer`；`BSText/Component/TextKeyboardManager.swift:17` `keyboardView`；`BSText/Component/TextSelectionView.swift:244,245` `caretTimer`/`blinkStartWorkItem` | 全部 UI 与定时器状态归入 `@MainActor` 控制器/视图，定时器统一用 `Task<Void, Never>?` 在 `deinit` 或失活时 `cancel()` |
| **转为只读不可变 `Sendable` 常量** | 2 | `BSText/Utility/TextUtilities.swift:242` `textVerticalFormRotateCharacterSet`；`BSText/Utility/TextUtilities.swift:366` `textVerticalFormRotateAndMoveCharacterSet` | 将 `NSMutableCharacterSet` / `NSCharacterSet` 改为 Swift 原生不可变 `static let ...: CharacterSet`（值类型、天然 `Sendable`） |

#### 4.3.4 附件侧表与交互外置规则

- `BSAttachmentViewProvider`（`@MainActor` 协议）提供 `func makeView(for spec: BSAttachmentSpec) -> UIView`、`func updateView(_ view: UIView, for spec: BSAttachmentSpec)` 与 `func recycleView(_ view: UIView, for id: BSAttachmentID)`；宿主视图（`BSLabel` / `BSLabelView`）按 `BSAttachmentID` 复用视图实例，严禁向 `BSTextDocument` 写回视图引用。
- 交互回调统一由宿主视图上的 `onAction: ((BSHighlightAction, BSHighlightContext) -> Void)?` 处理；`BSHighlightContext` 仅携带不可变值（`documentRange`、`rect`、`substring`、`userInfo: [String: BSJSONValue]?`），不再持有强引用 `UIView`（避免异步回调泄漏）。

### 4.4 向后兼容

- **API 与 Target 分层兼容**：现有使用 `BSLabel`、`TextHighlight`、`TextBorder`、ObjC `@objc` 接口及 `NSAttributedString.bs_*` 的业务方，可在升级期额外依赖 `BSTextCompat` Target 平滑编译；新业务直接依赖 `BSTextCore` + `BSTextRender` + `BSTextSwiftUI`。
- **协议与跨版本数据兼容**：`BSTextDocument` 采用“读宽写严”：开放字符串字段（`BSAttachmentKind`、`BSHighlightAction.type`、`BSColorValue.semanticToken`）与 `unknownExtensions` 确保老客户端遇到新服务端下发字段时安全降级、不崩溃、不丢数据。
- **存量 2.x 归档迁移**：`BSTextCompat.BSTextLegacyMigrator` 单向读取历史 `TextArchiver` 二进制数据，严格开启 `requiresSecureCoding = true` 并使用显式白名单，无需停机批量刷缓存；业务在读取旧缓存命中时懒迁移回写 `BSTextDocument` JSON。
- **Swift 并发与系统版本兼容**：统一最低要求 `iOS 16.0+`；所有涉及 `Synchronization.Mutex`/`Atomic` 的代码均通过 `#available(iOS 18.0, *)` 条件封装在内部锁原语中，对调用方零版本分支心智负担。

### 4.5 中间件相关改动

无变更。BSText 为纯客户端富文本与编辑器 SDK，不涉及 RabbitMQ、Temporal、Redis 等服务端中间件资源。

### 4.6 业务埋点（可选）

不涉及。BSText 为通用基础库，不内置业务埋点上报；宿主 App 可在自身的 `onAction` 回调中按自身隐私规范上报点击事件（遵循仅传 `route.tag` 等非正文维度、不传文本内容的原则）。

---

## 5. 测试与验证

| 验证层级 | 重点验证场景与副作用隔离 |
| --- | --- |
| Swift 6 静态与编译门禁 | 6 个 Target 在 `swift-tools-version: 6.0` + `.swiftLanguageMode(.v6)` 下完整编译零警告；CI 静态脚本校验 `BSTextCore`/`BSTextRender`/`BSTextEditor`/`BSTextSwiftUI`/`BSTextYYImage` 生产代码中 `@unchecked Sendable` 与 `nonisolated(unsafe)` 命中数均为 `0` |
| 核心模型与并发单测（`BSTextTests`） | ① 属性值拷贝隔离测试（分支修改 `BSBorderStyle`/`BSShadowStyle`/多级 `subShadows` 不互相污染）；② 并发压力测试（TSan 下 100 并发任务读写 `BSTextDocument`、`BSTextLayoutCache`、`BSTextDefaultImageLoader` 零数据竞争）；③ `BSAttachmentViewProvider` + `BSHighlightAction` 销毁零泄漏断言（`weak` 引用回收为 `nil`）；④ `AttributedString` `AttributeScope.BSTextAttributes` 13 个自定义属性往返零丢失 |
| 序列化与兼容单测 | ① `BSTextDocument` JSON 编码/解码往返字节等价、越界 Run 边界拒绝；② 注入未来 `schemaVersion: 2` 及未知 `attachment.kind`、`action.type`、`attributes` 键的读宽透传与占位降级；③ `BSTextCompat.BSTextLegacyMigrator` 导入 2.x `TextArchiver` 二进制 fixture（含 `CGColor`/`CGImage`/`CTRubyAnnotation`/`TextBorder`/`TextHighlight`），核验数据保真与闭包丢弃报告 |
| App Extension 与 UI/SwiftUI 验证 | `APPLICATION_EXTENSION_API_ONLY=YES` 编译通过；iOS 16 与 iOS 18+ 双系统模拟器运行全量测试（覆盖 `OSAllocatedUnfairLock` 与 `Synchronization.Mutex` 双分支），不依赖真实网络（通过 `URLProtocol` 桩隔离远程图片加载） |

**验收标准**（前置条件 + 操作/输入 + 可观察结果）：
- 当在 `swift-tools-version: 6.0` 与 `.swiftLanguageMode(.v6)` 下构建全部 6 个 Target 并运行静态扫描时，执行 `xcodebuild test` 与 `git grep -nE "@unchecked Sendable|nonisolated\(unsafe\)"` 后，观察到全部编译与单测通过且生产目录命中数为 **0**。
- 当两个独立 `AttributedString` 区间赋予值完全相等的 `BSBorderStyle` 且其中一个区间随后替换为新边框色时，读取另一个区间边框属性，观察到其边框色保持原值不变（消除 `NSAttributeDictionary` 可变 interning 篡改）。
- 当构造包含 1 个 `BSAttachmentID`（绑定测试 `UIView`）和 1 个 `BSHighlightAction.route`（宿主控制器 `weak` 引用）的 `BSTextDocument` 完成排版渲染并销毁宿主视图与控制器后，观察到 `weak` 控制器与 `weak` 附件视图均立即释放为 `nil`。
- 当向 `JSONDecoder` 传入 `schemaVersion: 2` 且含未知 `attachment.kind = "lottie"`、`action.type = "miniapp"` 的 JSON 数据时，解码完成 `BSTextDocument`，观察到不抛异常、已知样式完整保留、未知扩展保存在 `unknownExtensions` 且附件渲染为占位尺寸或 `backedText`。
- 当向 `BSTextLegacyMigrator.importArchivedData(_:)` 传入 2.x `TextArchiver` 生成的包含 `TextHighlight(tapAction:)` 与 `TextRubyAnnotation` 的二进制数据时，执行导入后观察到文本、Ruby、高亮颜色完整还原为 `BSTextDocument`，且 `migrationReport.droppedItems` 准确记录丢失的闭包动作。

---

## 6. 发布顺序与回滚方案

- **发布顺序（分阶段渐进迁移，避免大爆炸切换）**：
  1. **阶段 A（3.0 Alpha — `BSTextCore` + `BSTextDocument` 落地）**：上线 6-Target SPM/Framework 骨架、`BSTextAttributes` 值模型、`AttributeScope.BSTextAttributes` 与 `BSTextDocument` JSON 编解码，静态门禁清零 `BSTextCore` 全部 `@unchecked Sendable`。
  2. **阶段 B（3.0 Beta — 渲染/交互/图片管线解耦）**：配合 RFC-03/RFC-04 将 `BSAttachmentViewProvider` 与 `BSHighlightAction` 接入 `BSTextRender` / `BSTextEditor` / `BSTextSwiftUI`，用 `OSAllocatedUnfairLock` / `Mutex` 清零剩余锁与 `@MainActor` 标注。
  3. **阶段 C（3.0 RC — `BSTextCompat` 与 2.x 只读迁移就绪）**：独立发布 `BSTextCompat` 与 `BSTextLegacyMigrator`，完成 iOS 16/18 双版本矩阵 + TSan + App Extension 验收。
  4. **阶段 D（3.0 GA — 业务灰度接入）**：宿主 App 通过自身业务开关逐步将新页面切换至 `BSTextDocument` 与 `BSTextCore`，旧缓存读取时懒迁移回写；待旧版归档流量降至阈值后在 3.2 评估下线 `BSTextCompat`。
- **回滚与止损方案**：
  - 宿主 App 若在新链路遇到渲染/迁移异常，可直接将业务侧功能开关切回 2.x 依赖分支或 `BSTextCompat` 视图；因 3.0 懒迁移期间建议保留原 2.x 缓存键或先双读校验（不破坏性覆盖未验证旧键），回退后可立即恢复正常读取。
  - 若某批服务端下发的 `BSTextDocument` 包含异常扩展字段，凭借 `unknownExtensions` 与安全降级策略，客户端不会崩溃，服务端修正下发载荷即可恢复。

---

## 7. 可观测性与运维

| 类别 | 指标 / 日志 / 入口 | 用途、告警阈值与处理方式 |
| --- | --- | --- |
| 技术指标与诊断钩子 | `BSTextDiagnostics`（可注入回调，不绑定三方监控 SDK）暴露 `documentDecodeDurationMs`、`legacyMigrationDroppedCount`、`unknownSchemaElementCount` | 宿主 App 可转发至自有 APM；当 `unknownSchemaElementCount` 突增说明服务端已下发新版本特性需推进端上升级 |
| 结构化日志 / 错误类型 | 统一强类型错误枚举 `BSTextDocumentError`（含 `unsupportedRange`、`invalidUTF16Boundary`、`corruptedArchive`、`unallowedArchiveClass`），仅含区间偏移、Schema 版本号与属性键名 | 严禁打印 `plainText`、`backedText`、`userInfo` 或 `URL` 查询参数，防止记录用户隐私正文；排查反序列化失败时仅按错误码与 `schemaVersion` 定位 |
| 业务埋点 | 不涉及（对应 4.6，通用基础库不内置业务埋点） | 业务点击与曝光转化由宿主 App 在 `onAction` 回调中自行上报 |
| 运维 / 补偿入口 | `BSTextCompat.BSTextLegacyMigrator` 提供批处理 dry-run 报告接口（`BSTextMigrationReport`） | 宿主 App 升级前可在测试/灰度阶段抽样回放存量 2.x 缓存归档，预先统计可迁移率与丢失字段分布 |
