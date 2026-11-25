# yuku 原生性能分析与 moonbit-ts 规划

> 日期：2026-11-21。交付范围：以 MoonBit 编写、通过 `moon build --target native` 构建的原生库与命令行工具。
> 本文是总体设计与性能目标；实施已开始，当前能力和实际验收以 PROGRESS.md 及 docs/evidence 为准。

实施入口：[IMPLEMENTATION.md](IMPLEMENTATION.md)；实际进度：[PROGRESS.md](PROGRESS.md)。P0/P1、Windows G0/G1与P2前42/47子项及P2-01～P2-06父项已验收。完整regexp/literal、strict/parameter/context局部义务及恢复/缺失节点通过；P2-07.02修复诊断根无声打印与同位置params不稳定排序，839双模式/459包/26native链、2589规则回归/1858span、80missing/owning/112frames/18排列、4ABI/7C、48000同功能raw/729SHA独立验收。原始证据、所有失败、版本差异、页面残留和轮次波动保留；下一P2-07.03整体预算与owning生命周期。后续阶段进入前继续细化，完整P0～P8 goal active。

## 1. 结论与项目定位

yuku 的原生速度来自一组相互配合的设计：**用连续内存与整数索引表达程序，用源文本区间表达大多数文本，用批量缓冲区管理生命周期，让常见词法与语法路径只做必要的工作，然后持续针对真实输入优化热点。** Zig 的底层能力有帮助，但“换一种编译语言”本身不能复制这些收益。

对 moonbit-ts，推荐的路线是：

1. 核心使用纯 MoonBit，唯一交付后端为 `native`，提供 `justjavac/ts` 库和本机 CLI。
2. 优先实现完整、可验证的 JS/TS/JSX/TSX 前端，再实现 TS 转译、完整类型检查、声明输出与项目增量构建。
3. AST、符号表、类型表和控制流图使用索引连接的紧凑缓冲区；各阶段直接共享这些原生数据。
4. 先建立标量实现、功能差分测试与基准，再加入 SIMD、容量调优、类型关系缓存和增量计算。
5. 原生解析、解析加符号分析、转译、完整类型检查分别设性能目标。

用户已明确采用纯 moon native。**npm 发布、Node-API 包装、JS/Wasm 运行包装和跨 JS 边界的 AST 传输不属于本项目架构。** yuku 的二进制传输机制只能解释它的 npm 表现，不能成为 moonbit-ts 的主要优化依据。原生流水线中也不应为模仿传输协议而先序列化、再解码 AST。

这里的 native 指工具自身的执行方式。输入是 JS/TS/JSX/TSX；编译输出包括 JavaScript、source map 和声明文件，分析输出包括诊断、符号和类型信息。

## 2. 分析依据与基准边界

### 2.1 本次检查的版本

| 对象 | 已核对的版本或状态 |
| --- | --- |
| 本地 yuku | `D:/github/yuku`，提交 `f215d1f25322751162ec46219dfde5c7314396c4`，模块版本 0.28.1 [Y15] |
| 公开原生基准仓库 | 提交 `1c33b823ac9e5aa4a6db629b5d62602cd3317750` |
| 该原生基准的 yuku 依赖 | 0.23.0，提交 `bb688a808dcfe6dc55805b03de58090009ef54fb` [B4] |
| 该原生基准的 Oxc / SWC | Oxc 0.102.0；`swc_ecma_parser` 33.0.0，见构建清单 [B5] |
| 本地 MoonBit | moon 0.1.20261118；moonc v0.10.21+dee3bb8d7-nightly |
| 本地 native 构建配置 | dry-run 显示生成 C，使用 MSVC 14.44.35207、`/O2`、系统分配器 |
| moonbit-ts 当前状态 | 模块名 `justjavac/ts`；源码是占位内容；元信息为 Apache-2.0、默认 wasm，需在实施阶段按项目约定调整 |

版本与计时边界很重要：**下面的公开数字属于基准锁定的旧版本，不是本机对 yuku 0.28.1 的实测。** 本次完成的是源码分析、公开基准审计及 MoonBit 工具链核对，没有重跑跨工具性能比赛。[B1][B2][B3]

### 2.2 与本项目相关的原生性能数据

发布方环境为 Apple M3、macOS arm64、16 GB 内存。下表为中位数：

| 输入 / 操作 | yuku | Oxc | SWC | 解读 |
| --- | ---: | ---: | ---: | --- |
| typescript.js，7.83 MB，解析 | 17.61 ms | 24.38 ms | 41.67 ms | Oxc 耗时约为 yuku 的 1.38 倍；SWC 为 2.37 倍 |
| checker.ts，2.95 MB，解析 | 6.09 ms | 7.85 ms | 13.40 ms | Oxc 为 1.29 倍；SWC 为 2.20 倍 |
| lib.dom.d.ts，2.24 MB，解析 | 2.28 ms | 2.33 ms | 4.84 ms | 与 Oxc 的差距很小，不能概括成所有输入都大幅领先 |
| react.js，约 70 KB，解析 | 0.11 ms | 0.16 ms | 0.29 ms | 小文件解析快，但该数字不包含 CLI 启动 |
| typescript.js，解析加语义分析 | 42.62 ms | 54.73 ms | — | Oxc 为 1.28 倍 |
| checker.ts，解析加语义分析 | 15.33 ms | 18.17 ms | — | Oxc 为 1.19 倍 |

这些结果支持“yuku 的原生前端很快”，并不支持“整个 TS 编译器在任何负载下都更快”。

审计基准源码后，有四项必须保留的限定：

- 预热 50 次，计时 300 次；文件预先读入，计时只包围 parse，以及相应的 semantic 调用。
- AST 销毁和外层 arena reset 位于计时区间之外；不包含进程启动、读文件或完整资源释放。
- yuku 外层 arena 在迭代间 `retain_capacity`；Oxc 在每个样本中创建 allocator。分配策略并非完全相同，需要增加一致策略的对照组。
- README 对“分配在计时之外”的描述应以源码为准：解析内部建立节点和扩容的工作仍处于 parse 调用内；外层分配器的准备、复用和销毁另外处理。[B2][B3]

因此，不能直接把 M3 的毫秒数写成 Windows moon native 的承诺，也不能从总耗时推算“SoA 贡献了多少百分比”。

### 2.3 yuku 的语义分析与完整类型检查

本地 `semantic/checker.zig` 主要检查作用域相关的 early errors；`binder.zig` 建立声明、引用、作用域和合并关系。它能处理 TypeScript 的 value/type/namespace 名称空间，但这不等于实现 TypeScript 的完整类型推断、赋值兼容、重载选择和控制流窄化。[Y6][Y7]

本地 codegen 文档的例子会把 `const x: number = 1;` 打印回带类型的源码。它是 AST printer，不能据此认定 yuku 已包含完整 TS→JS lowering。[Y9]

为满足“功能完善”，moonbit-ts 的最终规划包含完整类型检查与声明生成，但将其作为独立阶段和独立验收口径。前端版本可以先用于原生分析、重写与转译；通过类型检查门禁后，才宣称具备对应版本的 TS 编译能力。

## 3. yuku 原生实现为什么快

### 3.1 扁平 AST 与紧凑索引

`Tree` 集中保存 nodes、extras、字符串和诊断；子节点使用 `NodeIndex`，可变长子列表使用 `IndexRange(start, len)` 指向一个统一 extras 数组。[Y1]

这减少了：

- 每个节点和每个子列表的独立堆分配。
- 遍历对象图时的指针追踪与随机内存访问。
- 节点生命周期结束时逐对象释放的工作。

但需要精确理解它的 SoA：`std.MultiArrayList(Node)` 把 `data` 与 `span` 分开，`NodeData` 本身仍是带标签的 union；并非所有节点字段都拆成了独立列。本地静态断言为 `NodeData = 44 B`、`Node = 52 B`。[Y1]

公开 npm 基准文字里的“44 字节传输节点”也不能套到当前版本：本地 `PackedNode` 为标签和 flags 4 B、9 个 u32 槽位 36 B、span 8 B，按字段布局为 **48 B**。内部节点与传输节点是两种结构。[Y10]

迁移重点是连续布局与访问模式；moonbit-ts 应通过原生实测选择布局，而不是复制一个节点尺寸。

### 3.2 生命周期聚合与源文本切片

yuku 每棵树使用 arena，一次 `deinit()` 释放其拥有的内存。大多数字符串只保存源文本的起止偏移；转义解码和合成文本才进入额外字符串池，额外字符串可以去重。[Y1][Y2]

收益来自少分配、少复制、少释放。代价是源文本必须活得足够久，arena 扩容时的旧缓冲区也可能一直占用到树释放。

MoonBit 的对应设计应是少量原始类型数组、文件级所有权和显式缓存生命周期。它不需要照搬 Zig 的手工 arena。

### 3.3 容量预留、scratch 复用与热冷分离

本地 parser 根据源文件长度预估节点和 extras 容量；小于 512,000 字节时节点预估至少 256、约 `source_len / 2`，大文件约 `source_len / 4`。scratch 数组提前预留，结束一个语法片段后只重置长度。[Y3]

正常追加路径使用已有容量；扩容进入 `noinline` 的 cold 函数。extras 对 0～4 个子节点还专门处理，减少小复制的通用开销。[Y1]

这说明 “generous performance engineering” 包括对真实热点做细粒度工程，而不是单纯增加线程。容量策略也有代价：MoonBit 对定长数组的初始化、扩容和物理页触碰方式不同，过量预留可能增加时间与 RSS，比例必须重新测。

### 3.4 常见词法快路径与 SIMD

词法器先处理 ASCII 标识符、常见标点、简单空白和字符串；Unicode、转义和特殊语法进入完整路径。标识符与部分注释、空白扫描一次处理 16 个字节；AArch64 的掩码处理还做了专门适配。[Y4][Y5]

关键词不是反复构造字符串后查通用 Map：源码采用 512 槽的静态完美哈希表，按长度及首、次、尾字节定位，再用短整数比较确认匹配；编译时检测关键词表冲突。[Y11]

这套设计减少逐字节分支和字符串工作，同时保留完整语言语义。SIMD 尾部必须安全处理，ASCII 快路径遇到 Unicode 或转义必须正确回退。

### 3.5 按需工作与轻量回溯

完整 token 数组默认不保存，注释是否收集、是否附着可以选择。作用域分析与 early-error 检查也可分别启用。[Y3][Y6]

TypeScript 的歧义解析用 checkpoint 保存位置、状态和数组长度，失败后回滚；拒绝的推测以“规则、位置、上下文、选项”为键记录，避免重复尝试。[Y3][Y12]

对 moonbit-ts，这意味着 parser、binder、checker 各有清晰的入口，格式化调用无需承担完整类型检查，而 `check` 必须执行完整的必需工作。

### 3.6 符号分析的数据布局与廉价排除

符号和引用连续保存，ID 与 flags 紧凑表示。引用查找预先计算名称哈希；每个作用域维护 64 位名称摘要，某一位不存在时可以跳过该作用域的哈希表查询。命中摘要后仍做完整查找，因此碰撞不会改变结果。[Y7]

分析完成后，使用计数、前缀和与连续引用 ID 数组组织“某符号的所有引用”，避免每个符号单独增长一个引用列表。[Y7]

early-error 检查与符号收集可以共享一次遍历；引用最终解析仍有后续处理。这是有选择地合并工作，并非“一次遍历解决所有语义”。

### 3.7 连续输出与持续回归

printer 使用连续字节输出缓冲区、容量预估、空白延迟处理及快慢路径；source map 按需启用。输出性能与 AST 遍历同样被工程化处理。[Y8][Y9]

仓库还维护原生与包级基准、不同规模的真实源码、差分测试及 fuzz。文档宣称通过 57,000 多个语法测试，这是上游声明；本次没有重新执行验证。[Y13][Y14]

**设计准则：先让数据和工作量正确，再为热点选择更快的实现。**

## 4. moon native 的实施约束

### 4.1 交付与语言基线

| 项目 | 规划 |
| --- | --- |
| 实现 | 核心算法与 CLI 使用 MoonBit；主构建命令为 `moon build --release --target native` |
| 产品 | `justjavac/ts` 原生库、`mbts` 可执行文件、可选原生语言服务器 |
| 系统 | Windows / Linux / macOS；按实际工具链支持验证 x64 / arm64 |
| 初始兼容基线 | ECMA-262 2025 的语法与 early errors；TypeScript 6.0.3；JSX/TSX |
| 新语法 | decorators、using、source-phase/deferred imports 等按固定规范或 TS 版本登记，提案单独开关 |
| 依赖边界 | 核心内存算法与文件系统、进程、watch 服务分离；CLI 直接运行本机程序 |
| 许可与目录 | MIT；源码在 src；examples 提供必要示例；公开文档详细、内部说明简洁 |

TypeScript 6.0.3 是本地 yuku 开发依赖中可核对的参考版本。[Y16] 实施时应同时固定参考编译器、测试语料和配置，不自动跟随 latest。语言兼容与 CLI 选项兼容分别维护矩阵，避免以“能解析常见代码”替代完整性验收。

P2-02.05 将资源管理固定为独立 `ResourceManagement::Tc39V1`，默认 Disabled；[using 合同](docs/RESOURCE_MANAGEMENT.md) 和 third_party/resource_management/manifest.json 保存实际 TC39 草案字节/SHA256/BSD notice。当前显式启用返回能力诊断；grammar 在 P2-03.06、contexts 在 P2-04/P2-05/G2、lowering 在 P5-07、types/lib 在 P6/P7 验收。它不归入默认 ECMA-262 2025 基线。

P1-01 已固定 Unicode 17.0.0 的 ID_Start / ID_Continue 和 Zs 数据、来源、SHA256 与许可；ECMAScript 的 $ / _ / ZWNJ / ZWJ 另行加入，source / defer 保留 proposal 分类。原始数据和生成验证见 docs/evidence/P1-01.md；完整语法兼容仍由对应 parser 门禁关闭。

### 4.2 已确认的 MoonBit 能力与限制

本地查询确认存在 `Array::reserve_capacity`、`FixedArray` 和 `BytesView`。标准库动态 Array 使用带长度的底层缓冲区；容量预留可以避免热循环中的频繁扩容。[M1]

native runtime 有引用计数接口及原始类型数组分配接口。因此，应控制持久对象数量与引用边数，同时检查生成 C 中实际保留的引用计数操作。不能笼统假设所有 struct / enum 都会装箱，也不能假设编译器会自动消除所有临时对象。[M2]

`moonbitlang/core/v128` 已有标准库内部使用案例，但其 README 明确写明 SIMD 函数是实验性的，并隐藏于生成的公共接口；本地 `moon ide doc` 未检索到相关隐藏函数。[M3][M4]

采用方式：

- 标量 scanner 是完整、长期维护的参考实现。
- SIMD 使用锁定工具链中的已验证接口，放在一个独立的内部适配包。
- 首先验证 native 编译、CPU 支持、边界读取及真实输入收益，再启用相应路径。
- 版本升级或不支持的架构使用标量路径；核心公开 API 不暴露实验性 SIMD 类型。

标准库 JSON 词法器自身也区分短串标量和长串 SIMD，并对 native 选择不同阈值。这正说明阈值取决于输入、后端和调用开销，不能机械复制 yuku 的 16 字节策略。[M4]

## 5. 数据布局与生命周期

### 5.1 核心布局：紧凑热数据与冷数据分离

推荐先验证三种原生布局：

| 候选 | 优点 | 必须测量的代价 |
| --- | --- | --- |
| 带类型的 Node / NodeData 数组 | 易读，编译器可能优化部分表示 | 实际节点尺寸、装箱、引用计数和最大 union 负载 |
| 完全 SoA 的原始类型列 | 扫描 kind / flags 时读取少 | 一次访问多个字段需要访问多个数组 |
| 交错热字段 + 独立冷列 | 遍历时常用字段相邻，同时隔离 span | 下标计算、复杂节点负载的间接访问 |

P0-07 已采用第三类的内联紧凑记录表示，见 [ADR-0001](docs/adr/0001-native-ast-layout.md) 与 [实测证据](docs/evidence/P0-07.md)。正式节点采用 Array[HotNode]，每项是 16 B 值记录，span 是独立 Array[Span] 的 8 B 值记录；共享 extras 保存 UInt32 负载。以下同时标出后续待增加的表：

```text
Tree
  source: 文件拥有的 UTF-8 字节
  hot_nodes: Array[HotNode]，每节点 4 个 UInt32 word
    [kind_and_flags, p0, p1, p2]
  spans: Array[Span]，每节点 start / end 两个 Int32
  extras: 子节点 ID 列表和复杂负载记录
  cooked_text: P1-06 的按需 source-local CookedStore；Tree 联调在 P4
  comments / tokens / diagnostics: 按需求存在的附加表

NodeId -> hot_nodes / spans 中的相同槽位
Binary:     p0 = left, p1 = right, p2 = operator
Identifier: p0/p1 = 原始文本区间，语义 NameId 放在分析表
复杂节点:   指向经过 schema 定义的负载记录
子列表:     extras 中的 start / len
```

这种表示的有效节点字段为热记录 16 B、span 8 B，即 **24 B / 节点，加 extras 和其他负载**，已在生成 C 上通过 MSVC ABI 断言。它不等于实际 RSS：数组容量、复杂字段、池、对象头和对齐仍要另外计入。

关键规则：

- ID、区间、操作符和 flags 尽量放入原始类型缓冲区。
- 可变列表集中保存；大量节点不各自拥有一个 Array。
- 参数多的函数、类、类型节点进入独立负载表，避免让每个普通节点承担最大节点尺寸。
- 热循环直接读取缓冲区；对外用带类型的访问函数封装槽位含义。
- P0 schema 集中 kind、typed NodeData、字段和子节点验证；完整 grammar 的 schema 生成与角色规则在 P4-01 扩展，避免偏移分散在各个 pass。
- kind / flags 溢出、空 ID、越界、复杂负载大小全部有显式验证。

### 5.2 文本表示

源文件读入后尽量保持一个 UTF-8 字节缓冲区。标识符、数字、注释、正则和字符串的 raw 部分保存偏移与长度，避免先把每个 token 转成 MoonBit String。

需要区分三种文本：

1. **RawTextRef**：原始源码区间，用于诊断、保持原文与打印。
2. **CookedTextRef**：转义、JSX entity 等解码后的值，按需产生。
3. **NameId**：符号分析所需的规范化标识符，按需 intern。

未经转义的相同拼写可以直接从源字节计算哈希；转义标识符解码后必须与普通拼写绑定到相同 NameId。哈希相同仍检查内容，不能把哈希值当名称本身。

JavaScript 字符串的 UTF-16 code-unit 语义、孤立 surrogate 与源码 UTF-8 合法性分别测试。选择 cooked UTF-16 或经过严格定义的 WTF-8 表示，保留 raw 文本；不能用一次普通 Unicode 解码隐式改变 JS 字符串值。

P1-06 已采用显式 CookedText / Array[UInt16]，single-field tuple 在 native C 消除额外 wrapper，unit buffer 每项 2 B。Token::string_text 按需解码；CookedStore 按 raw span 缓存并对完整 code-unit 内容去重，拥有固定 source generation。默认 scanner / 原型 parse 只验证 raw，不隐含建立 cooked 表；Tree / pass 归属在 P4 联调。决定与实际边界见 [ADR-0002](docs/adr/0002-cooked-utf16.md) 和 [P1-06 证据](docs/evidence/P1-06.md)。

### 5.3 文件级所有权与缓存生命周期

```text
CompilerSession
  项目名称池、模块缓存、类型缓存、WorkerScratch
    |
    +-- FileSnapshot(FileId, Generation)
          source + Tree + Semantic
          可单独失效、释放
```

- AST 以 ID 连接，parent / scope / symbol 信息放在侧表，避免对象引用形成环。
- Tree 保持源文件所有权，轻量视图不单独拥有复制文本。
- 一个 snapshot 发布后只读；修改生成新 generation。
- 对外长期引用包含 FileId / generation，不能把旧 NodeId 套到新树。
- scratch 可以跨文件复用；AST 缓冲区只有在树不再被使用时才能回收复用。
- `reset` 是工作区重置，不是清空仍被项目、语言服务器或调用者持有的 AST。
- 类型、名称和模块缓存都有按代失效、内存预算及淘汰规则，长时间 watch 不无限积累。

这种结构把释放成本集中到少量缓冲区，同时保留 MoonBit 的内存管理与类型安全。

### 5.4 容量策略

先利用已存在的 Array 容量接口，再评估自定义 builder。不要同时新造容器、分配器和 AST 三套机制。

基准记录每文件的节点数、extras 数、增长次数、复制字节及峰值容量。用真实 JS / TS / TSX / d.ts 的分布选择估计值，而不是复用 yuku 的 source_len 比例。

短文件控制固定预留开销；大文件采用有上限的估计和几何增长。需要初始化所有槽位的 FixedArray 与只增长有效长度的 Array 分别测量。文件结束时也不默认复制一遍进行 shrink-to-fit；是否压缩由持有时长和内存预算决定。

单文件字节偏移与数组长度受实际 Int32 索引范围约束。输入长度、节点数量、递归深度和推测次数的限制写入文档，并产生明确诊断；各项上限不能通过整数溢出触发。

## 6. 功能完善的定义

“完整”必须对应固定版本的功能矩阵与测试集合。最终目标包含下表的核心能力；某阶段只实现 parser 时，不能把类型检查列为已完成。

| 能力 | 必须覆盖的内容 | 首次验收阶段 |
| --- | --- | --- |
| 输入格式 | js / jsx / ts / tsx / mjs / cjs / mts / cts / d.ts / d.mts / d.cts；BOM、hashbang、CRLF | P1～P3 |
| JS 语法 | 全部基线表达式、语句、函数、类、模块、解构、模板、正则、async / generator、ASI | P2 |
| JS early errors | strict、重复声明、标签、super、private name、非法 export 等；局部与作用域错误分层检查 | P2 / P4 |
| TS 语法 | 注解、泛型、断言、satisfies、interface、type alias、enum、namespace、声明文件、类型成员 | P3 |
| 复杂类型语法 | conditional、mapped、indexed access、infer、模板字面量类型、import type、const type parameter 等 | P3 |
| JSX / TSX | 元素与 fragment、属性、spread、entity、文本、表达式容器、与泛型语法的歧义 | P3 |
| AST 与编辑 | 稳定 kind / span、注释与 token 选项、遍历、skip / stop、builder、校验、修改后语义失效 | P3 / P4 |
| 符号分析 | scope、声明合并、value/type/namespace 空间、读写引用、captures、imports / exports、跨文件链接 | P4 / P7 |
| Printer | JS / TS / JSX / TSX 保真语义打印；括号、注释、引号、compact、安全 token 分隔 | P4 |
| TS→JS | 类型擦除与 runtime TS lowering；enum、namespace、parameter property、import assignment、decorator 等 | P5 / P7 |
| JS lowering | ES target 对应的 class、async、generator、可选链、空值合并、using 等转换及必要 helper | P5，按 target 分批 |
| JSX lowering | preserve / classic / automatic 模式，factory 与 importSource 配置 | P5 |
| Module emit | ESM / CommonJS / Node16 / NodeNext；其他参考版本有效 module 模式登记后逐项验收 | P5 / P7 |
| Source map | V3、UTF-16 列、names、sourcesContent、sourceRoot、合成节点、变换映射与声明映射 | P4～P7 |
| 类型检查 | 推断、赋值兼容、泛型实例化、重载、控制流窄化、JSX、JSDoc / checkJs、标准 lib 声明 | P6 / P7 |
| 声明输出 | .d.ts / .d.mts / .d.cts、推断后的公开类型、声明合并、declaration map | P7 |
| 项目配置 | tsconfig / extends / include / exclude / files、路径映射、package.json、模块解析、project references | P7 |
| 增量与 CLI | 项目检查、编译、watch、缓存、原子写入、退出码、文本 / JSON 诊断 | P7 |
| 原生语言服务 | 定义、引用、rename、hover、补全、诊断与取消；作为核心稳定后的扩展产品 | P7 后可选 |

以下内容单独管理，不能混入基础性能承诺：

- 未定稿提案以 feature flag 标识；启用后同样需要语法、打印和语义测试。
- minify 首先提供安全语法压缩；跨语句优化、压缩混淆和 tree shaking 是额外优化能力。
- bundler 的打包、资产加载和插件生态独立于 TS 编译器，首版不纳入核心矩阵。
- CLI 选项逐项标注支持状态；不认识或暂不支持的选项返回明确诊断。

## 7. 原生编译流水线

```mermaid
flowchart TD
    A[UTF-8 源文件与项目配置] --> B[按需词法扫描]
    B --> C[完整 Parser 与扁平 AST]
    C --> D[Binder 与 Early Errors]
    D --> E[模块图与跨文件链接]
    E --> F[Type Checker 与 Flow Graph]
    C --> G[语法重写与 TS Lowering]
    F --> G
    G --> H[JS Printer 与可选 Source Map]
    F --> I[Declaration Emitter]
    E --> J[按代缓存与增量失效]
    F --> J
```

入口决定需要的阶段：

- `parse`：完整语法与 AST，按选项保留附加信息。
- `analyze`：解析、绑定、规定的 early errors 与引用解析。
- `transpile`：完成选定模式要求的绑定与转换，输出正确 JS。
- `check`：完成模块解析、声明加载、类型检查和全部规定诊断。
- `build`：项目检查、JS / 声明输出和持久缓存。

这些名称是拟定产品接口。不能因为 parse 可以跳过类型检查，就让 check 也跳过某些昂贵规则。

### 7.1 Scanner：优化常见输入，保留完整慢路径

采用 parser 驱动的词法目标，正确区分正则与除法、模板续段、JSX tag / text 与 TS 类型上下文。扫描器不是简单的无上下文 token 流。

实现顺序：

1. 标量 ASCII 分类表、关键词表和完整 Unicode / escape 路径。
2. 直接输出 token 的 kind / flags / span；默认只保留当前 token 与必要 lookahead。
3. 空白、ASCII 标识符、无转义字符串和注释的批量扫描。
4. 使用锁定的 v128 接口实现 16 字节扫描，并与标量逐输入比对。
5. 根据短标识符、长字符串、紧凑源码、格式化源码的占比选择切换阈值。

每项 SIMD 优化都覆盖 0～15 字节尾部、非对齐位置、分块边界、Unicode、转义、行终止符和空输入。长度检查采用防溢出的剩余长度比较；不得越过源缓冲区。

关键词表从固定词表生成，验证无冲突并做完整拼写确认。先测简单长度分派与静态哈希，不为复用 yuku 的哈希常量牺牲可维护性。

### 7.2 Parser：上下文位集与有限推测

使用递归下降处理声明与语句，优先级解析处理表达式。操作符优先级、结合性、可出现位置集中定义；不要分散在 printer 和 parser 两套手写逻辑中。

重点验收：

- `a < b > c`、泛型调用与 JSX、泛型箭头函数、类型断言的歧义。
- `async`、`await`、`yield`、`using`、`as` 等上下文关键词。
- ASI 与换行限制；指数运算、空值合并、可选链和赋值目标规则。
- strict、ambient、函数 / 类 / 类型位置上下文的进入与退出。

checkpoint 记录 cursor、词法模式、上下文和各缓冲区的有效长度。推测失败只回滚必要状态，不复制整棵树。拒绝缓存必须包含上下文；只按位置缓存会误拒绝在另一语法目标下合法的解析。

字符串池若保持单调增长，就不能截断到 intern 表仍指向的旧区间；若需要事务回滚，必须同时回滚去重表。所有推测路径有进度规则、失败缓存和工作预算，深嵌套无效输入也必须可控。

诊断先保存结构化 code、span 和参数，最终展示时再构造消息、行列与 code frame。错误恢复必须推进输入，返回明确的 ErrorNode / 缺失节点，而不是崩溃或无限循环。

### 7.3 Binder：连续表、摘要与引用聚合

将 ScopeId、SymbolId、ReferenceId、NameId 作为表索引，构建：

- scopes：parent、hoist target、kind、strict 与相关节点。
- symbols：name、声明空间、flags、scope、声明区间。
- references：name、scope、节点、读写标记、声明空间、最终 symbol。
- node_to_scope / node_to_symbol：按需建立的侧表。

名称哈希在解析一次引用时计算一次，在祖先作用域间复用。作用域可维护 64 位名称摘要，先排除不可能命中的 Map；摘要命中必须进入完整查找。

声明合并、hoisting、namespace 多块、type-only import 和特殊作用域都需要同步更新摘要。摘要只允许假阳性，不允许假阴性；用强制哈希碰撞测试确认这一点。

最终引用列表使用计数、前缀和与一块连续 ID 数组聚合。局部检查与符号收集合并遍历，跨作用域引用解析在所有声明收集完后执行，保证前向引用和合法合并。

### 7.4 Type Checker：完整功能与性能的主要工程量

类型检查应独立于语法 AST 建立数据模型。**不能在 AST 上叠加一张 Map，就把它视为完整 TypeScript checker。**

```text
TypeStore
  TypeId -> kind / flags / payload
  members / signatures / type_arguments -> 连续索引区间
  canonical_types -> 结构化类型的驻留表

RelationCache
  relation + lhs + rhs + semantic_options -> 状态与结果

FlowStore
  FlowId -> kind / predecessor / symbol / fact
  function-level worklist / narrowing cache
```

必须分批实现、最终全部纳入核心矩阵：

- primitive / literal / object / tuple / array / union / intersection。
- 泛型参数、约束、默认值、实例化、上下文推断、字面量 widening。
- 函数类型、重载解析、泛型函数、variance、this 类型与类型谓词。
- class、private / protected 成员、interface / namespace 合并和声明可见性。
- conditional、infer、mapped、keyof、indexed access、模板字面量类型和递归类型。
- 控制流窄化、可辨识 union、赋值与分支事实、definite assignment。
- strict 系列选项、结构兼容、fresh object literal、excess-property 检查。
- 标准 lib、ambient 声明、JSX 类型规则、allowJs / checkJs 与 JSDoc。

性能设计：

1. 用 TypeId 连接类型，不建立大量相互引用的堆对象。
2. 对可规范化类型驻留、复用；union / intersection 的规范化不能改变重载顺序或诊断所依赖的语义顺序。
3. 泛型替换和成员查询按需计算，但 `check` 必须遍历所有规定需要检查的文件和函数体，包括未被引用的函数。
4. 赋值兼容、subtype、identity 等关系分开缓存，键包含影响语义的选项与项目代。
5. 递归关系有 InProgress / Proven / Rejected 等状态；不能把所有“正在计算”都当兼容，也不能一律拒绝递归类型。
6. 条件类型展开、模板组合、实例化深度与缓存容量有版本化规则、工作预算和明确诊断。
7. flow graph 按函数组织，用工作列表处理循环和窄化；缓存键包含 FlowId、symbol 与相关类型。
8. 不在成功检查的热路径格式化复杂类型；类型显示与错误解释按需构建。

不要为追求低耗时把未知类型默认为 any，或关闭递归关系、未引用函数、JSX、标准 lib 的检查。这些捷径会让性能比较失去工作量基础。

### 7.5 TS Lowering 与输出

采用统一 AST / 转换 IR，不在 parse、binder、checker 和 printer 之间不断复制完整树。

对只有类型擦除的源码，可以提供**保持原文的编辑区间路径**：完整解析后记录删除与替换区间，合并相邻编辑，一次线性拼接输出。它需要 token 边界、注释、换行、ASI 与 source map 校验；不能以正则删除类型。

以下构造需要真正的语义转换：

| 构造 | 必须验证的行为 |
| --- | --- |
| enum / const enum | 初始化与反向映射、计算成员、副作用、跨文件使用与配置差异 |
| namespace | 合并、导出、嵌套、运行时初始化与名称冲突 |
| parameter property / class field | 初始化顺序、super、define / assignment 语义 |
| decorators | legacy 与标准模式的差异、求值顺序、helper、metadata 选项 |
| import / export | type-only、verbatimModuleSyntax、side-effect import、CJS / ESM 语义 |
| JSX | classic / automatic、spread、key、fragment、factory 与 importSource |
| async / generator / using | 目标版本 lowering、控制流、副作用及释放顺序 |

涉及程序级信息的转换使用完整 Program；isolated transpile 模式与项目模式的能力边界显式记录。无法证明正确的局部快速路径回到统一 lowering。

printer 使用预留容量的原始字节输出，复制连续源区间，减少中间 String 与反复连接。sourcemap 开关尽量在入口分派，控制热路径成本，但共享打印语义，不维护两份容易漂移的 printer。

输出必须通过“重新解析”“语义等价”“运行时行为”“映射位置”四类验证。compact / minify 尤其关注括号、token 粘连、负零、NaN、短路与副作用，不能只比对文本长度。

声明生成从检查后的公开类型与符号出发，处理推断类型和可见性；它不是从 AST 里删掉函数体。source map / declaration map 使用 UTF-16 列，原始 source offset 继续使用字节；位置索引仅在需要时建立并复用。

### 7.6 Project、模块解析与增量

Program 保存 FileId、文件快照、imports / exports 与类型根。模块图使用连续边表，合法循环用 SCC 处理；export-star 的歧义、type / value 分离和全局增强按参考语义实现。

实施时先在 P4 建立基础 Program、memory host 和初步 resolver，供 P5 / P6 使用；P7 负责真实配置、完整解析兼容、typed emit 与增量的联调。类型依赖的转译功能在 P7 验收前保持未完成状态，详见 IMPLEMENTATION 的任务依赖。

模块解析至少验证：

- relative / package / package.json type、main、types、exports、imports。
- Node16 / NodeNext / Bundler 等已登记模式及 import / require 条件差异。
- paths / baseUrl、扩展名替换、.mts / .cts、声明文件、type references。
- tsconfig extends、包含 / 排除规则、project references。
- Windows 路径、盘符、UNC、大小写规则、符号链接与一致的显示路径。

缓存键包含引用文件、specifier、解析模式、条件、配置及相关目录 / package.json 的代。负查找缓存也要失效：缺失模块后来创建，必须能够被发现。

增量不一开始追求任意 token 级重解析。先做可验证的文件级增量：

1. 内容变化只重新解析和绑定该文件。
2. 根据检查后的公开签名判断是否需要影响依赖者；有推断导出类型时，函数体变化也可能改变签名。
3. public signature、module resolution、global augmentation、lib 或编译选项变化沿依赖关系传播。
4. 有缓存的结果必须与一次干净的全量检查、输出及诊断一致。
5. 缓存文件带 schema / toolchain / options / lib / 内容哈希，损坏或版本不符时重新构建。

内部实现变化但公开签名不变，是减少下游工作的机会；不能只对“export 名称文本”做 hash 就判定可以停止传播。

### 7.7 批量与多核

先把一个原生进程的单线程处理做快。大量小文件不能每个文件启动一次编译器；同一会话复用配置、lib、名称表、目录缓存和 scratch。

多核优先考虑文件级 parse / bind 的独立任务，然后确定性地合并项目数据。任务数受 CPU 与内存预算共同限制，线程本地 scratch 避免争抢全局类型池。

native 的线程、调度和取消接口必须在锁定工具链上先验证；async 不等于 CPU 并行。若暂缺可用接口，可用同一个原生可执行文件的有界批任务进程补充吞吐，单核性能门禁保持独立。

细粒度 work stealing、类型检查并发和任意语法子树增量都排在完整性与文件级增量之后。

## 8. 性能目标与测量方法

### 8.1 原则

性能优化必须比较同一机器、同一源文件版本、相同功能和选项下的完整工作。**以下比值仍是生产验收目标；P0 已有布局、扫描和原型 parse / print 的 Windows 实测，但尚未与 yuku 做同机同功能对照，因此比值门禁没有通过。**

基准统一记录操作系统、CPU / 架构与启用的指令集、内存、MoonBit / C 编译器、release flags、分配器、语料提交、功能开关和缓存状态。以本机重新构建的 yuku 版本作为比较对象，不直接拿公开 M3 数值作门禁。

| 操作 | 首个生产版本的拟定门禁 | 后续优化目标 |
| --- | --- | --- |
| 完整 AST 解析 | median ≤ 同条件 yuku 的 1.25 倍 | 主要语料达到同等或更快 |
| 解析 + binder + early errors + 引用解析 | median ≤ yuku 的 1.30 倍 | ≤ 1.10 倍，继续分析剩余热点 |
| TS 转译 + JS 输出 | ≤ 同能力原生参考实现的 1.50 倍 | ≤ 1.10 倍 |
| 完整类型检查 | 对同语义、同选项语料建立 native TS 编译器基线，首版预算 ≤ 2.00 倍 | 逐步 ≤ 1.20 倍 |
| 解析后的实际存活内存 / 峰值内存 | 独立报告，目标 ≤ 同条件 yuku 的 1.25 倍 | 降低最大节点负载与冗余容量 |
| 文件级增量 | 公开签名不变时，下游检查工作量明显少于全量；输出与全量一致 | 降低变更文件解析与类型查询延迟 |

原生 TypeScript 参考实现与 TS 6.0.3 不必天然具有相同语义版本。只有选项和能力经过对齐的输入才参与速度比值；固定版本的正确性 oracle 继续独立使用。

前端阶段达到门禁，不代表 checker 达到门禁。全项目检查不能以“读取导出签名”或“resolve symbols”的耗时代替。

P0-09 的真实原型基线为 107 / 9,816 / 332,576 bytes，24 / 2,945 / 94,209 nodes；27,000 个 raw 时间样本、20 个新 CLI 进程墙钟样本和 9 个独立内存进程。大输入默认选项 parse-core median 为 6.49 / 6.39 ms，parse-print-core 为 16.13 / 16.00 ms；private 存活增量约 3.75 MB，开启 tokens 后约 5.93 MB。[完整口径与原始证据](docs/evidence/P0-09.md) 明确 core 后消费 / 释放，以及 full 场景中的 observer 工作。这是当前 P0 子集回归基线；扩展完整语法后重新建立相应基线，不按这个数值推导完整语言速度。

### 8.2 基准分层

| 编号 | 场景 | 要求 |
| --- | --- | --- |
| B-LEX | 完整 token 扫描 | 消费全部 token；验证 token / span / flags 校验和 |
| B-PARSE | 完整 AST 构建 | 保留真实树；禁用与开启注释 / token 分别测 |
| B-SEM | 解析与完整规定的符号分析 | 包含作用域、声明合并、引用解析与 early errors |
| B-EMIT | 解析、转换、JS 输出 | 实际产生输出；source map 开关分别测 |
| B-CHECK | 完整项目类型检查 | 读取规定 lib 与配置，检查所有根文件，核对诊断 |
| B-DECL | 检查与声明输出 | 实际生成声明，核对公开 API 与声明映射 |
| B-CLI | 单次本机命令 | 包含启动、文件读取、处理、写入与释放 |
| B-BATCH | 多文件、单进程 | 记录 files/s、缓存状态、scratch 复用和峰值内存 |
| B-EDIT | 持续会话增量 | 私有实现、推断导出类型、公开签名、配置、缺失模块创建分别修改 |

每项原生内存基准至少报告两组生命周期：

- **core 时间**：只计相应处理，输入预先读入，结果保持存活。
- **完整时间**：创建、处理、消费结果、释放全部计入。

再区分 fresh 与复用容量的会话。重新建立公平对照时，明确 yuku 外层 arena 是否复用。内部扩容与复制不能从处理耗时中隐藏。

用动态输入和可观察结果阻止死代码消除；输出校验与结构比对在计时之外进行，但处理本身不能延迟到计时结束后。

### 8.3 语料与指标

保留四类语料：

1. typescript.js、checker.ts、lib.dom.d.ts、react.js 等单文件基准，文件内容以 hash 固定。
2. TypeScript compiler、Vue、Zod、three.js、Excalidraw 等固定提交项目。
3. 短标识符、长字符串、Unicode、转义、注释、紧凑输出、复杂 TSX、深泛型等热点输入。
4. 非法 UTF-8、未完成编辑、复杂歧义、极深类型和错误恢复等异常输入。

异常输入不是可忽略的尾部负载：编辑器和 watch 经常遇到不完整文件，必须同时衡量错误恢复时间与内存。

原生解析基准可沿用 50 次预热、至少 300 次样本，多个独立运行。对 p99 要使用足够样本；大型项目按稳定计时窗口与重复次数测试。报告各文件 median / p95 / p99、吞吐、离散度及原始样本，不能只发布一个平均倍数。

统计与计数器包括：

- AST 节点 / extras / symbols / references / types / flow 数量。
- 分配次数、扩容次数、复制字节、池容量、缓存命中与实际存活内存。
- 每阶段时间、峰值 RSS / working set、CPU 时间。
- 可获得时的指令数、分支失误与缓存失误。
- 类型关系查询、泛型实例化、flow 计算、模块缓存及失效文件数量。

CI 使用固定机器或稳定性能 runner。未经确认的 ≤5% 差异先检查噪声；稳定回归超过预算则阻止性能相关变更合入。所有重要用例单独展示，汇总值不能掩盖某类语料的明显退化。

### 8.4 优化顺序与原生诊断

按 profiler 发现的问题选择下一项工作：

| 热点 | 优先措施 |
| --- | --- |
| 分配 / 引用计数 | 原始类型表、减少节点对象、局部借用与编译器优化检查、明确生命周期 |
| 扩容 / 复制 | 校准预估、scratch 复用、取消阶段间整树复制 |
| ASCII 扫描 | 表驱动、短串标量、长串 SIMD、关键词生成 |
| TS 推测 | 精确 checkpoint、拒绝缓存、减少重复解析 |
| 名称解析 | 预哈希、作用域摘要、连续引用聚合 |
| 类型关系 / 实例化 | canonical TypeId、完整缓存键、限制无意义重复展开 |
| 增量项目 | 内容 / 签名版本、精确传播、解析负缓存失效 |
| Printer | 连续字节写入、减少中间文本、按需映射 |

优化时检查生成 C 与优化后的机器码，确认 Array / 视图 / callback 是否引入意外分配或引用计数。Windows 可使用 WPR / WPA 或等效原生 profiler，Linux 使用 perf 等工具，macOS 使用 Instruments。

每次调整布局、SIMD、阈值或缓存，记录“改动、输入、原始结果、完整性检查、内存代价”。通过关闭该优化的对照实验确认收益，不从总榜排名倒推单项贡献。

## 9. 正确性、覆盖率与回归门禁

### 9.1 测试体系

| 层 | 核对方式 |
| --- | --- |
| Scanner | token 序列与 span / flags；ASCII / Unicode / escape；标量与 SIMD 差分 |
| Parser | 固定 parser-test-suite / Test262 语法用例、TS 与 Babel fixtures；pass / fail / semantic 分组 |
| AST | 规范化后与独立 parser 比较，含位置、注释、可选字段和遍历顺序 |
| Binder | 与固定 TS 参考的声明 / 引用 / 合并 / 跨文件链接结果差分 |
| Type Checker | 固定 TS 版本的类型、诊断、选项矩阵与标准 lib；复杂递归和 flow 用例 |
| Lowering | 参考输出的语义核对、重新解析、JS 引擎运行结果与副作用顺序 |
| Printer | parse→print→parse，打印固定点、注释不丢失、不重复、正确括号 |
| Source map | 每个映射点回到对应源码位置；Unicode / CRLF / 合成节点 / 连续变换 |
| 增量 | 每一类修改后，与干净全量检查和输出完全核对 |
| 生命周期 | 多轮 parse / check / release / watch；无旧 generation 访问和持续内存增长 |

开发时可以使用外部参考编译器与 JS 引擎作为 oracle；它们不成为原生库与 CLI 的运行依赖，也不进入 native 核心计时。

### 9.2 完成条件

- 固定版本、已登记功能范围内：零未解释的语法接受差异、AST 结构差异和语义差异。
- 类型与诊断差分若发现版本或规格差异，应明确归类并审核；不能大范围跳过用例后宣称完整。
- 目标是核心手写代码行覆盖率 ≥95%；关键分支由功能矩阵与专项测试覆盖，生成表单独核对。
- 覆盖率 badge 与真实 CI 报告一致，README 同时写明标准 / TS 版本与已完成能力。
- Windows / Linux / macOS 均运行 native correctness；SIMD 支持的架构与标量回退分别测试。
- fuzz 复现样本固定为回归 fixture；验证恢复进度、工作预算和资源释放。
- 覆盖率、debug 与 profiler 插桩构建不混入 release 性能成绩。

已核对的基础工具命令：

```powershell
moon check --target native
moon test --target native
moon build --release --target native
moon bench --release --target native
moon test --enable-coverage --target native
moon coverage analyze
```

实施阶段将模块默认目标设为 native，并核对实际覆盖率报告命令及输出格式。本文只有 Markdown 变更，以上是后续实现的检查流程，不表示当前空脚手架已经通过这些功能门禁。

## 10. 仓库结构、API 与实施顺序

### 10.1 建议结构

```text
moonbit-ts/
  moon.mod                    # justjavac/ts，MIT，source = src，preferred_target = native
  README.md                   # 详细说明能力、兼容版本、性能与使用方式
  README.mbt.md               # 根目录的简洁可执行 MoonBit README，沿用现有命名
  LICENSE
  PLAN.md
  IMPLEMENTATION.md           # 任务、依赖、契约与验收
  PROGRESS.md                 # 实际状态与证据
  src/
    moon.pkg                  # 根公共包 justjavac/ts
    ts.mbt                    # 根公共入口与封装
    source/                   # 源文本、位置与文件标识
    diagnostics/
    ast/                      # 数据布局、schema 生成的访问器与验证器
    lexer/
    parser/                   # JS / TS / JSX 语法
    semantic/                 # scope、binder、early errors
    types/                    # TypeStore 与类型关系
    checker/                  # 推断、flow 与完整检查
    project/                  # 项目模型、配置、resolver、依赖图
    transform/                # 擦除与 lowering
    codegen/                  # JS / TS 打印与 source map
    declaration/
    api/                      # 编译会话与各阶段的公共入口
    cmd/main/                 # 原生 CLI
    bench/                    # 需要编译的原生基准驱动
    platform/                 # 原生文件、watch、进程等适配
  schema/                     # AST / token / diagnostic 的固定定义
  tools/*.mbtx                # schema、Unicode 表与语料管理工具
  test/fixtures/              # 稳定回归样本
  test/corpus.lock.json       # 固定来源、提交、hash、功能范围
  bench/                      # 基准清单、原始结果与语料说明
  examples/{parse,check,transpile,rewrite}/
  docs/                       # 详细公开文档
  .github/workflows/          # native correctness、覆盖率与性能回归
```

每个源码包使用 `moon.pkg`，测试代码与相应包放在 src 内；大语料与结果单独保存。examples 可用独立示例模块保持源码根目录约定。schema 与工具是维护资源，核心流水线直接操作 AST，不依赖磁盘 JSON 往返。

依赖方向：source / diagnostics → ast → lexer / parser / semantic；types 保存独立类型模型；checker 依赖 semantic 与 project 模型，api 负责项目检查的编排。project 的数据模型不反向依赖 checker，避免包循环。

### 10.2 公共接口草案

P0 已落地并经过 native 测试的根包入口为 SourceText / Tree 及带标签参数的 parse / print，实际签名见 src/parser/pkg.generated.mbti、src/codegen/pkg.generated.mbti 和 src/pkg.generated.mbti：

```text
parse(SourceText, lang~, source_type?, comments?, tokens?, preserve_parens?,
      max_nodes?, max_work?, max_depth?) -> ParseResult
print(Tree, comments?, compact?, max_output?, max_depth?) -> Bytes raise AstError
Tree::kind / span / flags / data / child_count / child_at / raw_text
```

默认 source_type=Module、comments=Collect、tokens=false、preserve_parens=true；P0 只支持已登记的 JS 原型语法。下列 analyze / transpile / Program 仍是后续能力草案，不是已经实现的签名：

```text
analyze(Tree, AnalysisOptions) -> SemanticResult
transpile(BytesView, TranspileOptions) -> EmitResult

CompilerSession::open_project(FileSystem, ProjectOptions) -> Program
Program::check(CheckOptions) -> CheckResult
Program::emit(EmitOptions) -> BuildResult
Program::update_file(FileId, new_source) -> UpdateResult

Tree::kind(NodeId)
Tree::span(NodeId)
Tree::children(NodeId)
Tree::text(TextRef)
Semantic::symbol_of(NodeId)
Semantic::references_of(SymbolId)
```

公共入口以 Tree / Program / ID 为中心，封装内部槽位。所有 result 明确拥有源文本、诊断与输出的生命周期。修改树或文件必须使依赖语义失效，不能返回旧检查结果。

拟定 CLI：

```text
mbts parse input.ts --summary
mbts analyze input.ts
mbts transpile input.ts --out-file output.js
mbts check --project tsconfig.json
mbts build --project tsconfig.json
mbts watch --project tsconfig.json
```

CLI 有稳定退出码、stderr 诊断与可选 JSON 输出。结果写入使用临时文件加原子替换；watch 只发布本次有效 generation 的诊断与产物。

### 10.3 阶段与验收

下表保留初始化时的经验级工作量估计，单位为**人周**，不是日历承诺。P0 原型现在已实现；实际余量受参考语义、差分失败和工具链问题影响，后续滚动估算。

| 阶段 | 主要任务 | 通过条件 | 初步人周 |
| --- | --- | --- | ---: |
| P0 | native 配置、语料锁、3 种布局、容量与 SIMD 原型、基准驱动 | 确认生成 C / 分配 / 引用计数，给出真实布局与扫描测量 | 1～2 |
| P1 | 完整标量 lexer、Unicode、escape、keywords、可选 SIMD | token / span / flags 与标量差分通过 | 2～4 |
| P2 | 完整 JS parser、恢复与局部 early errors | 固定 JS 语法矩阵通过，无崩溃 / 死循环 | 8～12 |
| P3 | TS、d.ts、JSX / TSX、AST builder / walk | 固定 TS / JSX 语法与 AST 差分通过 | 8～16 |
| P4 | Binder、early errors、引用解析、基础 Program / resolver、printer、source map | 符号与打印门禁通过；形成完整原生前端与后续检查所需输入 | 12～20 |
| P5 | TS runtime lowering、JSX、module / ES target 输出 | 登记的非类型依赖模式执行、副作用与映射通过；类型依赖联调留在 P7 | 20～40 |
| P6 | 完整 TypeStore、推断、关系、flow、复杂类型、lib / JSDoc | 固定 TS 版本的类型规则与 memory Program 检查通过 | 70～140 |
| P7 | 声明输出、配置 / resolver 完整化、typed emit、project references、增量与 watch | 完整项目与延后联调验收；每类更新等价于全量，公开类型与声明正确 | 30～60 |
| P8 | 原生性能收敛、跨系统发布、文档、覆盖率 badge | 功能与性能门禁同时通过，发布完整编译器里程碑 | 6～12 |

合计约 **157～306 人周**。两到三位有编译器经验的维护者，在依赖、验证与长尾修复因素下，可先按约 18～36 个月评估完整终局，复杂长尾可能超出该范围；完整原生前端可以更早独立交付。该估算用于避免把“完整 TS checker”误当成几周的 parser 项目，不能代替 P0 后的实际速度评估。

可重叠的工作是语料 / 测试、scanner / AST、printer / 文档；复杂类型、声明输出与增量依赖前面的语义稳定。SIMD 提前做可行性原型，但不应阻塞完整标量前端。

### 10.4 第一轮十个工作日的具体产出

| 工作日 | 产出 |
| --- | --- |
| 1 | native / MIT / src 配置方案，参考版本与语料清单，明确首次功能门禁 |
| 2～3 | 3 种 AST 表示的构建 / 遍历 / 释放原型，记录大小、RSS、扩容与生成 C |
| 4～5 | ASCII 标量 scanner 与关键词原型，加入 Unicode / escape 边界样本 |
| 6 | 锁定工具链上的 v128 编译与尾部验证，同一 predicate 的标量 / SIMD 对照 |
| 7～8 | 最小 JS 解析到 AST 到 printer 的完整链路，验证注释与位置 |
| 9 | 单进程原生基准：core、完整释放、批量、冷启动分别记录 |
| 10 | 基于结果选择布局与容量策略，冻结初版 AST schema 和 P1～P4 拆分 |

这轮验证用于检验“MoonBit 能否以所选表示实现预期原生效率”，不冒充完整语言支持。没有测量收益的优化暂不扩展到所有语法。

## 11. 关键风险与处理

| 风险 | 处理 |
| --- | --- |
| 对象包装和引用计数消耗抵消布局优势 | 以原始类型数组作对照，检查生成 C / profiler，控制每节点对象数量 |
| v128 API 随工具链变化 | 独立适配、锁定版本、标量等价实现、升级时运行全部边界测试 |
| 大量预留导致初始化与峰值内存增加 | 同测时间与 RSS，按不同语料校准，限制固定预留和缓存容量 |
| TS 歧义与递归输入产生重复工作 | 精确上下文、checkpoint、拒绝缓存、预算与进度规则 |
| 完整类型语义远超前端工作量 | 独立里程碑、固定参考版本、持续差分；提前交付已完整验证的前端 |
| 类型关系或增量缓存返回错误结果 | 完整缓存键、递归状态模型、全量等价测试、按代失效 |
| Windows / arm64 行为与主开发机不同 | native 跨系统 CI、路径语义测试、标量与 SIMD 分别验证 |
| 性能榜与实际 CLI 使用脱节 | 同时公布处理、释放、单次命令、批量、增量与内存数据 |

**最终发布判断：固定功能范围完整、结果正确、同口径原生性能达标，三项同时满足。**

## 12. 源码与资料索引

yuku 链接固定到本次本地提交；基准链接固定到审计的基准提交。MoonBit 本地文件对应本次安装的工具链，升级后应重新核对。

| 引用 | 已核对内容 |
| --- | --- |
| [Y1] | Tree、节点 / 子列表索引、arena、冷热追加、Node / NodeData 尺寸 |
| [Y2] | 源区间文本、额外字符串池与去重 |
| [Y3] | Parser 选项、容量估计、scratch、checkpoint / rewind |
| [Y4] | ASCII 快路径、SIMD 标识符 / 空白 / 注释扫描 |
| [Y5] | 16 字节向量、尾部处理、AArch64 掩码适配 |
| [Y6] | early-error 检查与语义分析入口，按选项共享遍历 |
| [Y7] | ID / flags、预哈希、作用域摘要、引用聚合 |
| [Y8] | 连续字节输出、容量与快慢路径 |
| [Y9] | Printer 行为、TS 原文输出、minify / source map |
| [Y10] | 当前传输节点布局与二进制序列化 |
| [Y11] | 512 槽静态关键词完美哈希与比较 |
| [Y12] | TS 拒绝推测的规则、位置与上下文键 |
| [Y13] | 原生性能回归任务与固定操作 |
| [Y14] | 上游测试体系及其 57,000 多测试的声明 |
| [Y15] | 当前 yuku 模块版本与 Zig 要求 |
| [Y16] | 当前开发依赖中的 TypeScript 参考版本 |
| [B1] | 原生基准数值、环境与发布方方法说明 |
| [B2] | 原生 Zig 计时范围与外层 arena 复用 |
| [B3] | 原生 Rust 计时范围与分配策略 |
| [B4] | 原生基准锁定的 yuku 版本与提交 |
| [B5] | 原生基准的 Oxc / SWC 依赖与 release 优化 |
| [M1] | 本地 Array 与容量接口；另用 moon ide doc 核对 FixedArray / BytesView |
| [M2] | 本地 native runtime 引用计数与原始类型数组接口 |
| [M3] | v128 包说明：实验性且隐藏于生成公共接口 |
| [M4] | 标准库 JSON 的 native SIMD 使用与阈值选择 |
| [M5] | 当前工作区 source = src / MIT 的模块配置实例 |

[Y1]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/src/parser/ast.zig#L127
[Y2]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/src/parser/strings.zig#L3
[Y3]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/src/parser/parser.zig#L18
[Y4]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/src/parser/lexer.zig#L49
[Y5]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/src/util/simd.zig#L4
[Y6]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/src/parser/semantic/root.zig#L21
[Y7]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/src/parser/semantic/binder.zig#L453
[Y8]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/src/parser/codegen/output.zig#L16
[Y9]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/docs/content/parser/codegen.smd
[Y10]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/src/parser/ffi/transfer/root.zig#L54
[Y11]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/src/parser/token.zig#L363
[Y12]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/src/parser/syntax/ts/speculation.zig#L5
[Y13]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/profile/codspeed.yml
[Y14]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/docs/content/testing.smd
[Y15]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/build.zig.zon
[Y16]: https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/package.json
[B1]: https://github.com/yuku-toolchain/ecmascript-parser-benchmark-native/blob/1c33b823ac9e5aa4a6db629b5d62602cd3317750/README.md
[B2]: https://github.com/yuku-toolchain/ecmascript-parser-benchmark-native/blob/1c33b823ac9e5aa4a6db629b5d62602cd3317750/zig/src/main.zig
[B3]: https://github.com/yuku-toolchain/ecmascript-parser-benchmark-native/blob/1c33b823ac9e5aa4a6db629b5d62602cd3317750/rust/src/main.rs
[B4]: https://github.com/yuku-toolchain/ecmascript-parser-benchmark-native/blob/1c33b823ac9e5aa4a6db629b5d62602cd3317750/zig/build.zig.zon
[B5]: https://github.com/yuku-toolchain/ecmascript-parser-benchmark-native/blob/1c33b823ac9e5aa4a6db629b5d62602cd3317750/rust/Cargo.toml
[M1]: D:/App/.moon/lib/core/builtin/array.mbt:18
[M2]: D:/App/.moon/include/moonbit.h:172
[M3]: D:/App/.moon/lib/core/v128/README.mbt.md:1
[M4]: D:/App/.moon/lib/core/json/lex_string.mbt:53
[M5]: D:/Code/moonbit/moonbit-itoa/moon.mod:1






