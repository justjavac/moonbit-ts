# moonbit-ts 详细实施方案

> 更新：2026-11-25。约束：纯 MoonBit，编译器、CLI、测试与性能驱动使用 moon native。
> 本文定义执行步骤；P0/P1与Windows G0/G1已验收，P2已拆47个必需子项并完成前42项及P2-01～P2-06父项。完整regexp/literal、strict/parameter/context局部义务及恢复/缺失节点通过；.02修复诊断根与稳定params排序，839双模式/459包/26native链、2589规则回归/1858span、80missing/owning/112frames/18排列、4ABI/7C、48000同功能raw/729SHA独立验收。下一P2-07.03；正式合同见JS_RECOVERY、JS_EARLY_ERRORS及REGEXP相关文档，实际状态以PROGRESS任务表为准，P3～P8进入前继续拆工作包。

## 1. 这份方案如何使用

[PLAN.md](PLAN.md) 负责性能依据、功能范围与架构方向；本文负责接口契约、依赖、交付物和验收；[PROGRESS.md](PROGRESS.md) 记录实际状态与证据。

采用滚动详细设计：当前阶段的任务具备输入、输出和验收后开始执行，下一阶段在进入前补齐细节。P2～P8 的工作包必须拆成约 1～3 个工作日能完成和验证的子任务，不能把“完整类型检查”当成一次代码提交。

执行顺序：

1. 从进度表选择依赖已经满足的 READY 项，认领并改为 IN_PROGRESS。
2. 完成实现和适用检查，记录文件、命令、结果及未通过内容。
3. 自检接口、功能与性能证据，进入 REVIEW；单人开发可以进行明确记录的自检。
4. 满足验收后标记 DONE，再计算下游是否 READY。
5. 阶段所有必需项完成后检查 G0～G8 门禁，更新兼容矩阵和性能证据。

常规实现、验证和文档更新按已授权目标推进，不要求每个任务再等待一次用户确认。功能范围、核心性能目标或对外接口的重大变化必须记录变更原因，并同步 PLAN 和本文。

## 2. 本次落实的依赖与包边界

### 2.1 Program 必须先于完整 checker

基础 Program、虚拟文件系统、模块记录与初步 resolver 放在 P4，给 P5 的程序级转换和 P6 的跨文件类型检查提供输入。P7 再完成真实 tsconfig / package 解析兼容、project references、声明输出、增量与 watch。

P5 首先验收不依赖完整类型检查的转换；emitDecoratorMetadata、依赖程序级类型信息的 emit，以及完整项目配置组合在 P6 / P7 联调。各项能力在最终验收前保持未完成状态。

### 2.2 使用同一包内的文件处理相互递归语法

建议的核心布局：

```text
src/
  moon.pkg
  ts.mbt                      根包 justjavac/ts，提供稳定入口与封装
  source/                     源文本、Span、文件标识
  diagnostics/
  ast/                        公共 AST 类型、访问器、builder、校验
  lexer/                      Token、词法模式、扫描器
  parser/
    moon.pkg
    expressions.mbt
    statements.mbt
    functions.mbt
    classes.mbt
    modules.mbt
    ts_types.mbt
    ts_declarations.mbt
    jsx.mbt                   初期均属于同一个 parser 包
  semantic/
  types/                      独立的 TypeStore / TypeId
  project/                    Program 数据模型、host、resolver、依赖图
  checker/                    使用 project 与 semantic，不反向被 project 导入
  transform/
  codegen/
  declaration/
  api/                        会话、检查、emit 与增量的编排
  cmd/main/                   原生 CLI
  bench/                      原生基准代码及相应 moon.pkg
```

语法文件名不产生命名空间；互相调用的 JS / TS / JSX grammar 初期留在同一 parser 包。root façade 封装内部结果或重导出非 internal 包拥有的公共类型，不能用一层 using 掩盖公共类型的归属。

根目录 bench 保存语料清单与结果；需要编译的基准代码放在 src/bench，避免 source = src 后遗漏。维护自动化使用 .mbtx；原生性能驱动必须实际编译为 native。

## 3. P0 需要冻结的契约

以下契约已经由 P0-03 / P0-07 / P0-08 落实到初版源码和 native 测试，完整语言能力仍按后续门禁验收。物理 AST 已由 P0-07 实测选定为 16 B HotNode 值记录 + 8 B Span 值记录 + UInt32 extras，ADR-0001 Accepted。

| 对象 | 契约 |
| --- | --- |
| SourceText | 保留输入字节视图及其所有权；偏移相对输入视图的第 0 个字节，不是底层大缓冲区的偏移 |
| Span | 字节区间 [start, end)，0 ≤ start ≤ end ≤ source length；UTF-16 列只在显示和映射时转换 |
| NodeId | 树内紧凑索引；空值不与合法节点 0 混淆；整数转换和 stride 乘法先检查范围 |
| IndexRange | start / len 指向统一 extras；验证范围、元素类型与缺失节点规则 |
| 外部节点引用 | 跨文件或跨更新使用 FileId / Generation / NodeId；旧 generation 不复用到新树 |
| AST 表示 | 用访问器封装物理布局；一般子列表不独立分配；复杂负载由 schema 定义 |
| 节点 schema | kind ID、flags 掩码、字段类型、子节点顺序、负载记录与版本集中定义 |
| 文本 | raw UTF-8 源区间保留；cooked 值按 JS UTF-16 code-unit 语义表示，允许合法转义生成孤立 surrogate |
| 诊断 | code / severity / span / parameters 先保存，消息与 code frame 按需生成；顺序固定、可比较 |
| 语法错误 | 作为结构化诊断返回；可恢复时提供 ErrorNode 或缺失节点；恢复必须推进输入 |
| 资源错误 | 主动工作预算有明确诊断；实际 OOM 遵循 runtime 行为，不假定所有分配失败可捕获 |
| 生命周期 | snapshot 发布后只读；scratch 可重置，仍被引用的 AST 缓冲区不能重用 |
| 解析与检查 | parse 完成规定的语法工作；analyze / check 另外执行对应语义，不混用性能口径 |

内存入口 parse(SourceText, lang~) 明确指定 Lang，其他选项为带标签参数，source_type 默认 Module、comments = Collect、tokens = false、preserve_parens = true。P0 CLI 按扩展名并允许 --lang / --source-type 覆盖；真实项目配置在 P7 接入。benchmark 必须明确记录这些开关。实际接口见 src/parser/pkg.generated.mbti 与 src/codegen/pkg.generated.mbti。

初始原型 schema 覆盖 Program、标识符、字面量、变量、二元表达式、调用、表达式语句、block、函数与 return 等代表性节点。它是布局与完整链路的验证集合，完整语法由 P2 / P3 扩展并验收。

### 3.1 尚需测量的决策

| 决策 | 关闭任务 | 关闭所需证据 |
| --- | --- | --- |
| AST 使用 typed array、完全 SoA，或交错热字段加冷列 | P0-07 已关闭 | docs/evidence/P0-07.md、ADR-0001；采用内联 HotNode + Span 冷列，实际 C ABI / native 对照通过 |
| SIMD 是否启用及切换阈值 | P0-06 / P1-12 | native 编译成功、边界差分通过、真实扫描有稳定收益；标量始终可用 |
| 容量预留与复用 | P0-05 原型已关闭 / P1-13 完整 lexer 待测 | 原型已有短文件固定开销、增长 / 复制及独立内存对照，真实词法负载在 P1-13 校准 |
| cooked UTF-16 的具体存储与去重 | P1-06 已关闭 | docs/evidence/P1-06.md、ADR-0002；按需 UInt16 newtype / span 缓存 / 内容去重、全部 fixed Unicode unit、raw / owning view 与实际 C ABI |

布局没有显著性能差异时优先采用维护成本较低的方案。节点负载、编译器升级或语料扩展导致稳定回归时可以重开物理布局决策，公共访问契约保持清晰。

## 4. P0：可执行的原型任务

下面表格的 ID 是进度跟踪的稳定键。交付路径是未来需要产生的文件或结果，并不表示它们已存在。

| ID | 依赖 | 工作及交付 | 验收证据 |
| --- | --- | --- | --- |
| P0-01 | — | 核对环境与仓库；记录 MoonBit / C 编译器、native flags、CPU、参考版本；确定 native 文件、计时、进程 API 的实际可用性 | 基线记录与查询结果；已确认与待验证能力明确区分 |
| P0-02 | P0-01 | 按约定迁移 source = src、默认 native、MIT 与根包；保留简洁 README 和原生 CLI；同步元信息 | native check / test / build 成功，LICENSE 与元信息一致，生成接口符合预期 |
| P0-03 | P0-02 | 实现 SourceText、Span、ID / Range 与边界检查；确定源视图偏移及所有权 | 空输入、子视图、范围边界、溢出、旧 generation 与 source 生命周期测试 |
| P0-04 | P0-02 | 建立 src/bench 原生驱动和结果清单；区分 core、含释放、批量与冷启动；定义可观察结果 | native 可执行产物、动态输入、原始样本；核心构建在计时内，说明校验与防优化消费的位置 |
| P0-05 | P0-03, P0-04 | 构建 3 种 AST 布局；覆盖常见及复杂负载、子列表；比较容量预留、增长、遍历和释放 | 相同逻辑结果，时间与内存报告，分配 / 复制计数及生成 C 摘要 |
| P0-06 | P0-03, P0-04 | 做独立标量 / v128 扫描原型；验证锁定工具链和 CPU；测阈值 | 所有字节分类、非对齐、0～15 字节尾部及分块差分；不可用或无收益时保留标量 |
| P0-07 | P0-05, P0-06 | 选择布局，冻结 AST / token / diagnostic schema 与初版访问契约；落实公共类型归属 | 决策报告、源码访问器、schema 验证与生成 mbti；不把预估尺寸当实测 RSS |
| P0-08 | P0-07 | 做最小 JS 解析→AST→printer→原生 CLI 链路，覆盖变量、表达式、括号、注释 | round-trip、诊断与释放测试；明确原型支持集，不标注完整 JS / TS |
| P0-09 | P0-08 | 对链路建立 native 基线；检查生成 C 的节点表示、引用计数和热点；校准原计划性能预算 | 真实结果文件、构建信息、原始样本、可复现命令和完整时间口径 |
| P0-10 | P0-09 | 检查 G0，更新三个文档；实现并验证 .mbtx 进度一致性检查入口 | P0 交付物完整；任务 ID、依赖、状态与 DONE 证据检查通过；G0 记录可追溯 |

G0 首先验证当前 Windows native 原型。未运行的 Linux / macOS 项明确登记，跨系统生产发布要求保持在 G8；不能由一次本机成功推断全平台完成。

## 5. P1：完整词法器任务

| ID | 依赖 | 工作及交付 | 验收证据 |
| --- | --- | --- | --- |
| P1-01 | G0 | 固定 token / operator / keyword 定义、Unicode 标识符集合版本；生成分类与关键词表 | 来源版本与 hash、无关键词冲突、完整拼写确认、生成结果可复现 |
| P1-02 | P1-01 | 实现 UTF-8 解码、位置与行终止符规则；定义每个源码区域的合法性检查责任 | ASCII、astral、BOM、CRLF、U+2028/U+2029、非法序列；校验成本计入相应入口 |
| P1-03 | P1-02 | 实现 trivia、hashbang、line / block comment；记录换行标记和注释区间 | 空白边界、注释 EOF、注释内 Unicode、collect 开关及 peek 不重复收集 |
| P1-04 | P1-02 | 实现标识符、private name、Unicode escape 与 keyword flag | 转义与普通拼写一致；非法转义、转义关键词与 IdentifierName 的上下文差异 |
| P1-05 | P1-02 | 实现十进制、其他进制、float、BigInt、separator、指数与数字后非法字符 | 有效和错误样本、EOF / token 边界、raw 保持；不提前创建无需求的数字字符串 |
| P1-06 | P1-02 | 实现字符串 raw / cooked、escape 与 UTF-16 值；按需解码和缓存 | surrogate、legacy escape 标记、换行、Unicode、无转义快路径与重复 cooked 值 |
| P1-07 | P1-02 | 实现标点、最长操作符、division / regexp 的词法目标与 rescan | 操作符前缀、regex 字符类 / escape / delimiter / flags；pattern 的完整语法验收交给 P2-06 |
| P1-08 | P1-06 | 实现 template head / middle / tail 与模板续段目标 | 嵌套插值、反引号、换行、EOF、tagged template 的 invalid-escape 标记保留 |
| P1-09 | P1-06 | 实现 JSX tag / text 模式、属性字面量与 entity 支撑 | 连字符、空白、嵌入表达式、raw 文本；完整 JSX grammar 在 P3 验收 |
| P1-10 | P1-03, P1-04, P1-05, P1-07, P1-08, P1-09 | 整合 token API、optional token list、peek / checkpoint / rewind 与模式恢复 | 序列、span、flags、EOF 一致；回滚后无重复注释、无失效文本引用 |
| P1-11 | P1-10 | 建立固定 token 差分语料、确定性 fuzz 与最小复现收集 | 分清 lexer / parser / semantic 错误；所有 lexer 范围内差异有解释或修复 |
| P1-12 | P1-11, P0-06 | 把有收益的 SIMD 接入真实 scanner，逐路径保留标量等价实现 | token / span / flags / diagnostics 逐项相同，尾部与错误输入差分通过 |
| P1-13 | P1-11, P1-12 | 测完整扫描的原生性能、容量和分配；比较 token / comment 开关 | 实际完整 token 结果、原始样本、稳定收益与内存代价，未测项目不标注成绩 |
| P1-14 | P1-13 | 关闭 G1，更新 lexer 能力矩阵、覆盖率报告、文档与进度 | 规定 token 功能完成，native 测试及核心手写代码覆盖率证据符合门禁 |

P1-10 的已实现事务契约见 docs/LEXER.md：owning inline Checkpoint、lazy active markers、默认 128 的深度预算；rewind 一次性消费指定及 younger handles，commit 只接受最新 handle，nonce 不回滚。Rescan 重写的 raw frontier 之后的 handle 失效，caller 在推测 / 模式切换前建立 checkpoint。Token / owning text 值跨回滚有效，live table view 需要复制才成为 snapshot。

P1-11 的固定参考 trace、grammar oracle / raw mutation、错误分层、bounded reproducer 与实际 native 驱动见 docs/LEXER_TESTING.md；第三方 bytes / MIT / SHA256 在 third_party/yuku_lexer。它不等同于动态运行完整 Yuku / TypeScript，后续 parser / semantic 门禁仍需其自身参考差分。

P1-12 已实现 Scalar / Simd 与十类安全 ASCII region，首次 long prefix 才复制 owning view，derived cache不随 lexical rewind 清空。默认 Scalar，完整 native 压力 / C / expanded fuzz 见 docs/evidence/P1-12.md；P1-13 决定普通语料下的默认策略与容量，不从 long-run 比值推断项目成绩。

P1-13 已验证固定普通 source / all goals / 36,000 原始样本 / 27 native memory processes。ADR-0003 固定默认 Scalar、explicit capacities、按需 Store；private rescan 为 Bool，无内部 optional-result allocation，公开 rescan Option API保持。Root / parser 默认未自动预留 bytes/8；实际原始指标与计时 / memory边界见 docs/evidence/P1-13.md，动态 allocator event / sampling profiler 未测项目仍留 P8。

P1-14 关闭 Windows x64 G1：手写 lexer 794/805（98.63%）、现有全部手写前端 1762/1847（95.40%）；193 native tests、3 coverage 工具 tests、20 进度自测。tools/verify_coverage.mbtx 使用独立 clean native 目录，verify_lexer_gate.mbtx 核对 35 个 coverage source digests / SHA256 和 7 个 P1-13 measured 热点 source。能力 / 后续 grammar 责任见 docs/LEXER_CAPABILITIES.md；生成表单独校验，coverage/debug 不进入 release 成绩。

源码 UTF-8 合法性必须覆盖被 SIMD 跳过的字符串、注释和 JSX 文本区域。可以融合校验与扫描或复用已验证 SourceText，但不能遗漏检查或在基准中隐去这项成本。

Lexer 保留转义、换行和 invalid-escape 标记，让 parser 按角色判定合法性。例如 tagged template 可以容忍的 invalid escape，不能在 lexer 里一概拒绝；转义关键词在 IdentifierName 与关键字位置也有不同规则。

## 6. P2～P8：阶段工作包登记

这些是需要继续拆解的工作包。进入阶段前，为每个工作包增加稳定子 ID，如 P6-03.01，并落实所用规则、具体文件、样本、预期结果与 native 检查。父工作包只有在全部必需子项验收后才 DONE。

### 6.1 P2：JavaScript grammar

| ID | 依赖 | 工作及交付 | 验收证据 |
| --- | --- | --- | --- |
| P2-01 | G1 | 表达式核心、primary 框架 / postfix / assignment；函数 / arrow / class 由 P2-03 / P2-04 接入 | 全操作符与本工作包 primary 矩阵，AST/span；完整 primary 联调在 G2 |
| P2-02 | P2-01 | 语句、声明、ASI、循环、异常、label 与控制语句 | 换行限制、statement context、合法和非法样本 |
| P2-03 | P2-02 | pattern、function、arrow、async / generator、parameters | cover grammar、解构、上下文与前向语法歧义 |
| P2-04 | P2-03 | class、members、fields、private、static、super | 字段 / 方法 / private name / 初始化语法与局部规则 |
| P2-05 | P2-04 | script / module / commonjs 目标及 import / export grammar | 扩展名 / source type、顶层规则、模块 AST |
| P2-06 | G1 | 完整规定的 regexp pattern / flags 语法校验 | 与基线 ECMAScript 规则及固定参考的接受 / 拒绝结果核对 |
| P2-07 | P2-05, P2-06 | 局部 early errors、恢复、缺失节点、深度与工作预算 | 错误输入推进、上下文恢复、无崩溃 / 死循环 |
| P2-08 | P2-07 | JS parser 完整语料与 G2 | 全登记 JS grammar、AST 与局部诊断矩阵通过 |

#### 6.1.1 P2 已登记子任务与语法归属

P2 共 47 个必需子项；所有子项继承父工作包的前置依赖。表达式框架先完成 operators、普通 primary、聚合字面量与 postfix；函数/arrow/object methods 在 P2-03 接入，class expression 在 P2-04 接入，完整 regexp pattern 在 P2-06 接入。P2-08 逐项验收这些交叉路径，保留全部最终语言范围，避免函数体依赖 statements 而 statements 又等待完整函数 primary 的循环。

新增语法按 PLAN 固定版本/feature 分类；using 等扩展保留显式规范和开关合同，source/defer/decorators 不因 lexer 登记而默认为 ECMA-262 2025 的核心 grammar。详细结构与上下文合同落实在 docs/PARSER.md / ADR-0004；原生实现状态仍以 PROGRESS 为准。

| ID | 依赖 | 工作及交付 | 验收证据 |
| --- | --- | --- | --- |
| P2-01.01 | — | 固定 JS grammar / schema / operator / context / fixture 合同；维护 schema/ast.operators.tsv；修正进度工具的子项选择 | 明确 50 个 JS operator 位置与 P0 IDs、v2 负载/上下文/归属；native schema 校验、自测与层级进度负例；设计性质单列 |
| P2-01.02 | P2-01.01 | 生成统一 operator metadata / token adapters，扩展 v2 typed AST / builder / tree，迁移 P0 precedence | 公共 mbti / stable IDs / flags / typed fields / source-order / corrupt payload；P0 tests 与 native C 16 B hot / 8 B span |
| P2-01.03 | P2-01.02 | literals / BigInt / this / identifier roles、parenthesized primary 与 regexp lexical goal 接入 | raw source / spans / strict literal flags、goal/division 与源码UTF-8；pattern 验收归 P2-06 |
| P2-01.04 | P2-01.03 | unary/update、全部 binary/logical、power 与 nullish 混用限制 | 全 operator 组合/结合性、换行update、prefix power/parentheses、operand role、native AST 固定 oracle |
| P2-01.05 | P2-01.04 | member/computed/private-name 框架、call/new/optional chain、meta/dynamic-import 框架 | 连续/分组 chain、new precedence、spread args、escaped IdentifierName；上下文由后续工作包联调 |
| P2-01.06 | P2-01.05 | array elisions/spread、object keys/shorthand/computed/spread | 空列表/孔洞/尾逗号、每种 property shape/child order；methods/accessors 交 P2-03.05 |
| P2-01.07 | P2-01.06 | template / tagged template / 嵌套 substitutions、caller goals | TV/TRV/raw、invalid cooked/untagged、regexp/template/object braces、EOF与嵌套 native cases |
| P2-01.08 | P2-01.07 | conditional/sequence、全部 assignments、simple assignment targets | right association、comma roles、optional-chain/strict target、NoIn；destructuring targets 交 P2-03.01 |
| P2-01.09 | P2-01.08 | expression recovery/context facts、preserve_parens 两种模式、预算与 scratch ownership | 模式不改变接受结果/语义；ErrorNode/spans、未知/缺失 token 推进；有界 hostile expressions |
| P2-01.10 | P2-01.09 | 本工作包 AST 固定/生成 oracle、回归与 native expression 基线 | 完整登记 operators/ordinary primary、真实 payload/UTF-8/构造/释放；方法/函数/class交叉用例登记给 G2 |
| P2-02.01 | — | statement schema、block、semicolon/statement context 框架 | source-order fields、空/嵌套 block、semicolon/EOF/brace 契约与 v2 builder |
| P2-02.02 | P2-02.01 | var/let/const declarations、lexical declaration 与 identifier 歧义 | initializers/comma/NoIn/strict/statement positions；pattern hooks 留给 P2-03 |
| P2-02.03 | P2-02.02 | if/while/do/for/for-in/for-of 与相关 statement bodies | header/delimiter/target/NoIn/empty/context；destructuring/for-await 的最终接入留 P2-03 |
| P2-02.04 | P2-02.03 | switch/try/catch/finally/with/throw/debugger、labels/break/continue/return | newline restrictions、clause order、label/loop targets与语法层局部错误 |
| P2-02.05 | P2-02.04 | ASI/strict directive、Annex B statement positions；using 扩展合同与版本开关 | directive raw/escape区别、retroactive strict obligations、sloppy/strict对照；扩展不混入默认基线 |
| P2-02.06 | P2-02.05 | statement 固定/生成 oracle、recovery与 native 验证 | 全登记普通 statements、span/fields/ASI/NoIn；函数/class/pattern完整联调留 G2 |
| P2-03.01 | — | binding/assignment patterns、rest/default与cover转换；基本声明/catch共用hook先接入 | nested object/array、elisions、computed/default/rest、trailing comma/非法目标与 raw byte spans；完整for-head/函数上下文联调仍归.06 |
| P2-03.02 | P2-03.01 | function declaration/expression、parameters/body与函数上下文 | named/anonymous、simple/non-simple parameters、new.target/return 与 context进入恢复 |
| P2-03.03 | P2-03.02 | 普通/async arrows、cover grammar、parser/AST/scanner 事务与拒绝缓存 | 同位置不同 context、line terminator、无表复制的 rollback；nonce/work 不回滚、失败不污染结果 |
| P2-03.04 | P2-03.03 | async/generator、await/yield/yield*、strict parameter义务 | 参数/body不同许可、strict prologue、duplicate params、nested arrow/function 与 Module/Script |
| P2-03.05 | P2-03.04 | object methods/accessors、async/generator members与HomeObject | get/set arity、computed/shorthand/方法区分、super property与super call边界 |
| P2-03.06 | P2-03.05 | patterns接入声明/catch/for头、for-await、Annex B函数声明；Tc39V1 using/await-using grammar、AST/printer | cross-work-package AST/roles、loop/label/strict、全部返回/函数边界联调；RESOURCE_MANAGEMENT.md 的NoIn/newline/await cover/for-head矩阵；class/module/export在后续联调 |
| P2-03.07 | P2-03.06 | function/arrow/pattern oracle、事务fuzz与 native 验证 | 固定/生成 AST和接受结果、peak scratch/rollback/预算/生命周期与真实性能 |
| P2-04.01 | — | class declaration/expression、heritage、class strict contexts | named/anonymous/extends、expression precedence、class body与外层许可隔离 |
| P2-04.02 | P2-04.01 | public/private/computed fields、initializers与键上下文 | field ASI/static/name歧义、key vs initializer的await/yield/new.target/strict |
| P2-04.03 | P2-04.02 | constructors/methods/accessors、async/generator、super | derived/base、super property/call、getter/setter/constructor规则与嵌套arrow |
| P2-04.04 | P2-04.03 | static blocks、局部 private/name/member 规则 | isolated statement context、duplicate/private constructor/local early errors；跨作用域引用归P4 |
| P2-04.05 | P2-04.04 | class 固定/生成 oracle、recovery与 native 验证 | 全基线 class/member shape、context/spans/性能；包含third_party/yuku_functions/manifest.json的三个完整deferred class源；decorator/accessor提案单独登记 |
| P2-05.01 | — | Script/Module/CommonJs 根目标、模块AST和顶层许可 | extensions/explicit memory目标、strict/return/new.target、Lang与ParseResult一致 |
| P2-05.02 | P2-05.01 | static import、named/default/namespace、attributes | raw/cooked specifier、bindings/alias/duplicate attributes、非法 nested/source goals |
| P2-05.03 | P2-05.02 | export default/named/star/reexport、attributes与声明组合 | AST/spans/namespace forms、escaped keyword roles；导出引用作用域检查归P4 |
| P2-05.04 | P2-05.03 | dynamic import/import.meta、新目标跨context联调、扩展导入合同 | script/module/CommonJs/function/arrow组合；source/defer/assert 的固定版本/开关 |
| P2-05.05 | P2-05.04 | 模块固定/生成 oracle、recovery与 native 验证 | 全基线 module grammar和顶层错误，扩展差异有版本分类；不在parser做文件resolve |
| P2-06.01 | P2-01.01 | 固定 regexp grammar / Unicode property来源、模式与 native validator API | legacy/u/v、source byte offset/UTF-16值、budget、named groups/属性规则及固定oracle合同 |
| P2-06.02 | P2-06.01 | disjunction/alternatives、atoms/assertions/quantifiers、legacy与u基础classes/escapes | 全语法有效/非法矩阵、annex B区别、surrogate escape与raw UTF-8责任 |
| P2-06.03 | P2-06.02 | captures/lookaround/named groups/backreferences与名称解析 | 前向/数字/命名引用、disjoint-alternative duplicate names、Unicode escape、线性表与预算 |
| P2-06.04 | P2-06.03 | Unicode escapes/property aliases、GC/script/binary属性 | 固定 Unicode facts / license / SHA256、全部允许别名与不允许的loose matching |
| P2-06.05 | P2-06.04 | v nested classes、intersection/subtraction、strings与property of strings | 组合/范围/保留标点/\q、negation/string规则、u/v冲突与明确边界 |
| P2-06.06 | P2-06.05 | 固定规范/参考用例、生成oracle与源坐标恢复 | 接受/拒绝与诊断spans、全部模式、失败复现；不把 matching runtime 当 grammar 验证 |
| P2-06.07 | P2-06.06 | validator接入parser、native性能与恢复验收 | 每个regexp literal完整校验、metadata/spans、构造/释放/预算；不是regexp matching吞吐 |
| P2-07.01 | — | 整合 strict/parameter/context obligations与局部 early errors | directive/escaped words、function/class/module/catch/for各角色；作用域错误与P4分层 |
| P2-07.02 | P2-07.01 | 恢复策略、Error/Missing nodes、diagnostic code/params与稳定顺序 | context退出、delimiter synchronization、所有错误路径推进与 source-valid spans |
| P2-07.03 | P2-07.02 | 深度/节点/extras/scratch/推测工作预算和 owning 生命周期 | 超预算有结构化结果，monotonic work / nonce；回滚不保留失效节点/诊断/文本引用 |
| P2-07.04 | P2-07.03 | raw/grammar fuzz、最小复现、recoverability与 native验证 | 全goals/contexts/disabled tables、恶意嵌套、无崩溃/死循环及原生内存/时间证据 |
| P2-08.01 | — | 全 JS grammar/AST/context矩阵联调、所有暂留hooks关闭 | function/class/object methods/pattern/regexp/module的全部交叉路径，固定参考差异零未解释 |
| P2-08.02 | P2-08.01 | native全量、handwritten coverage、正式JS parser基准与C审计 | 95%核心手写证据、generated单验、同功能/选项、完整result/read/release、布局/预算 |
| P2-08.03 | P2-08.02 | G2 / 公共文档 / 版本与功能矩阵 / 进度验收 | 所有必需子项及父项DONE，G2证据可追溯；未测跨系统继续登记P8 |

P2-04.01的class/heritage/strict合同见docs/CLASSES.md；P2-04.02的fields/initializers见docs/CLASS_FIELDS.md；P2-04.03的methods/constructors/accessors/async/generator/super、key/method frame、直接ID与共享function record、恢复和native/C/性能证据见docs/CLASS_METHODS.md。P2-04.04的static blocks/canonical private局部声明、独立frame与共享值表已验收，合同见CLASS_STATIC.md。P2-04.05已完成全部上游完整class源、独立生成/恢复/native综合门禁及prefix换行注释打印修复，见CLASS_TESTING.md与docs/evidence/P2-04.05.md。P2-05.01根目标/Program、.02 static imports/attributes、.03 exports和.04 dynamic/meta/版本化扩展均已验收，合同见SOURCE_GOALS/IMPORTS/EXPORTS/MODULE_EXPRESSIONS与各自真实evidence；下一.05的完整源总表、独立混合模型、恢复/事务和综合native语料输入见MODULE_TESTING_DRAFT，实施时冻结最终合同。

单个执行者先按 P2-01.01～P2-01.10 推进，再进入 statements/function/class/module；regexp 工作包与表达式框架共享先行合同后可独立执行。父项 DONE 需要全部必需子项验收，设计/生成表任务不算 grammar 已实现。

### 6.2 P3：TypeScript、声明语法与 JSX

| ID | 依赖 | 工作及交付 | 验收证据 |
| --- | --- | --- | --- |
| P3-01 | G2 | TS annotation、type reference、generic、assertion、satisfies 与基础类型节点 | 固定 TS 6.0.3 AST / span 样本 |
| P3-02 | P3-01 | conditional / mapped / indexed / infer / template literal 等复杂类型语法 | 语法上下文、括号、组合与非法样本 |
| P3-03 | G2 | JSX element / fragment / attributes / children / expression grammar | JSX AST、entity、空白和表达式边界 |
| P3-04 | P3-02 | interface、type alias、enum、namespace、ambient、d.ts 及 TS class members | 声明文件目标、继承、declare 与嵌套语法 |
| P3-05 | P3-02, P3-03, P3-04 | TSX / generic arrow / type argument 的推测、回滚与拒绝缓存 | 同位置不同上下文、恶意嵌套、状态与文本池恢复 |
| P3-06 | P3-05 | 固定 TS / JSX / TSX 语料、builder / schema 扩展与 G3 | 完整登记语法、结构、位置和恢复通过，语义错误单独归类 |

### 6.3 P4：原生前端、基础 Program 与打印

| ID | 依赖 | 工作及交付 | 验收证据 |
| --- | --- | --- | --- |
| P4-01 | G3 | AST walk / skip / stop / builder、schema 验证与修改失效契约 | 子节点源顺序、构造合法性、修改后的状态一致性 |
| P4-02 | P4-01 | scopes、hoisting、strict 与作用域 early errors | 固定 JS / TS 作用域规则与诊断差分 |
| P4-03 | P4-02 | 声明合并、value / type / namespace 空间及引用表 | 名称摘要无假阴性、强制哈希碰撞和合并样本 |
| P4-04 | P4-03 | module records、引用解析、基础 Program、memory host、初步 resolver 与依赖图 | 多文件 / 循环 / re-export / 缺失模块；供后续类型检查使用的明确输入契约 |
| P4-05 | P4-01 | JS / TS / JSX printer、注释、括号、引号与 compact | parse→print→parse、固定点、注释与 token 分隔 |
| P4-06 | P4-04, P4-05 | source map、符号与打印差分、原生前端基准与 G4 | UTF-16 映射、规定符号分析与性能口径；形成完整前端交付 |

类型推断后才能解析的对象成员不冒充 P4 的词法绑定成果；这部分在 P6 的类型语义中完成。

### 6.4 P5：转译与运行时语法转换

| ID | 依赖 | 工作及交付 | 验收证据 |
| --- | --- | --- | --- |
| P5-01 | G4 | 类型擦除、原文编辑区间快路径与统一 fallback | ASI、注释、token 边界、实际 JS 输出与映射 |
| P5-02 | P5-01 | enum / namespace 与可用 Program 范围内的转换 | 初始化、副作用、导出与配置；类型依赖部分登记为 P7 联调项 |
| P5-03 | P5-01 | parameter properties、class field 与目标版本语义 | super、初始化顺序、define / assignment 行为 |
| P5-04 | P5-03 | legacy / 标准 decorator lowering；metadata 类型依赖接口 | helper 与求值顺序；metadata 完整结果在 P6 / P7 关闭 |
| P5-05 | P5-01 | imports / exports、ESM / CJS 等已登记模式 | type-only、side effects、verbatimModuleSyntax 与目标差异 |
| P5-06 | P5-01 | JSX preserve / classic / automatic | fragment、key、spread、factory 与 importSource |
| P5-07 | P5-03, P5-05 | ES target lowering、async / generator / using 与 helper | 控制流、释放和副作用；逐 target 拆子项 |
| P5-08 | P5-02, P5-04, P5-05, P5-06, P5-07 | runtime oracle、source map 联调、转译性能与 G5 | 已登记的非类型依赖模式正确；P7 必做联调项保留为未完成能力 |

### 6.5 P6：完整类型规则

| ID | 依赖 | 工作及交付 | 验收证据 |
| --- | --- | --- | --- |
| P6-01 | G5 | TypeId、canonical types、类型成员与签名存储 | 类型结构、驻留、递归构造、缓存与生命周期 |
| P6-02 | P6-01 | literal / primitive / object / tuple / union / intersection 与关系缓存 | identity / assignability / subtype、freshness、excess properties |
| P6-03 | P6-02 | 泛型约束、实例化、上下文推断、widening、递归预算 | 固定参考的推断与错误；完整缓存键和递归状态 |
| P6-04 | P6-03 | function、overload、this、variance、predicate | 候选顺序、参数和返回值、类型谓词与重载 |
| P6-05 | P6-04 | class / interface / namespace 的类型合并与可见性 | private / protected、heritage、声明空间与成员解析 |
| P6-06 | P6-04 | flow、narrowing、definite assignment、strict 规则 | 分支、循环、闭包、未引用函数体和可辨识 union |
| P6-07 | P6-03, P6-05, P6-06 | 复杂类型、JSX、JSDoc / checkJs、标准 lib 完整化 | conditional / mapped / infer / template、标准声明与配置矩阵；必须拆成多项 |
| P6-08 | P6-07 | 诊断、跨文件类型检查、typed emit 接口与 G6 | 固定 TS 版本的类型规则矩阵与 memory Program 检查通过；完整真实项目在 P7 联调 |

### 6.6 P7：项目编译、声明与增量

| ID | 依赖 | 工作及交付 | 验收证据 |
| --- | --- | --- | --- |
| P7-01 | G6 | tsconfig / extends / include / exclude / files 与完整 module resolution | package exports / imports、paths、条件与 Windows / Unix 路径语义 |
| P7-02 | P7-01 | 完整 Program 与 typed emit 联调，关闭 P5 的类型依赖事项 | 程序级 const enum / metadata / import 语义及完整配置组合 |
| P7-03 | P7-02 | 声明 emitter、公开推断类型、d.ts / d.mts / d.cts 与 declaration map | 公开类型可见性、声明合并、声明重新检查和映射 |
| P7-04 | P7-03 | project references、依赖图、SCC 与构建顺序 | 合法循环、构建依赖、输出路径与失败传播 |
| P7-05 | P7-04 | 文件级增量、内容 / 公开签名 / 目录与负缓存失效 | 私有 / 推断导出 / global augmentation / 缺失模块创建均与全量一致 |
| P7-06 | P7-05 | 持久缓存、schema / toolchain / options / lib / 内容版本 | 命中、损坏、升级与过期；长会话内存和旧 generation |
| P7-07 | P7-06 | 原生 check / build / watch CLI、取消与原子产物发布 | 退出码、诊断、错误恢复、更新竞态和实际 native 产物 |
| P7-08 | P7-07 | 真实项目全量 / 增量 / 声明差分与 G7 | 完整核心功能矩阵通过，所有延后联调项关闭 |

### 6.7 P8：性能与生产交付

| ID | 依赖 | 工作及交付 | 验收证据 |
| --- | --- | --- | --- |
| P8-01 | G7 | 原生 profiler、分配 / 引用计数、热点与缓存优化 | 同机对照、稳定收益、功能差分及内存代价 |
| P8-02 | P8-01 | Windows / Linux / macOS，已登记 x64 / arm64 的 native 交付 | 每个平台实际 build / correctness，SIMD 与标量路径的证据 |
| P8-03 | P8-02 | 公共文档、examples、覆盖率 badge、兼容矩阵与发布清单 | 示例实际运行、报告与 badge 一致、标准与版本明确 |
| P8-04 | P8-03 | 功能、性能、生命周期与跨系统 G8 总验收 | 原始基准、功能矩阵、增量等价与产物全部满足；完整编译器交付 |

原生语言服务器在核心稳定后作为独立扩展登记，不计入以上 72 个核心父项的完成数。

## 7. 门禁、证据与更新规则

### 7.1 阶段门禁

| 门禁 | 关闭条件 |
| --- | --- |
| G0 | P0 全部必需任务完成，布局与 native 基线有真实结果，接口和下一阶段任务清楚 |
| G1 | P1 完整 lexer 在登记范围通过；SIMD 等价或明确回退标量；native 性能有记录 |
| G2 | 全登记 JS grammar / AST / 局部错误与恢复通过 |
| G3 | TS / d.ts / JSX / TSX 完整登记语法与 schema 通过 |
| G4 | Binder、early errors、基础 Program、printer 和 source map 通过，完整原生前端可交付 |
| G5 | 登记的非类型依赖转译模式通过，类型依赖联调清单转交 P7-02，未计为完成能力 |
| G6 | 完整类型规则和 memory Program 类型检查通过，真实配置项目联调保持待验收 |
| G7 | 项目配置、typed emit、声明、增量和 CLI 通过，全部延后联调项关闭 |
| G8 | 完整功能矩阵、性能预算、生命周期、例子与跨系统 native 交付同时通过 |

依赖 G0 等表示门禁必须 PASSED；依赖任务 ID 表示该项必须 DONE。子任务不能跨过未通过的必需依赖。

### 7.2 代码任务的提交前检查

以下流程用于源码变更，已由 tools/verify_native.mbtx 实际执行；每次结果仍需按相应任务记录：

```powershell
moon check --target native
moon test --target native
moon build --release --target native
moon info
moon fmt
```

先运行改动包的窄测试，再做当前里程碑要求的 native 全量检查。moon fmt 后若源码变化，重新执行受影响检查；核对生成 mbti 与代码差异。moon info 的写出后端依赖模块规范目标，不能只加 --target 就假定规范接口已切换，因此 P0-02 先落实模块默认 native。

性能相关变化另运行：

```powershell
moon bench --release --target native
```

端到端基准运行实际 native 可执行产物，保存完整构建信息、原始样本和计时口径。profiling 可用性按平台验证；一次极短运行不足以构成有效采样。

根目录 README.mbt.md 的样例应单独验证或纳入 src 内的文档测试，不能因为文件存在就假定 source = src 会自动执行它。Git / GitHub 操作遵循 AGENTS.md 的仓库与账号路由，进度更新不自动发布 Issue / 评论或改写身份配置。

### 7.3 每项验收的证据

记录适用项目：

- 代码与生成接口路径、变更范围，存在提交时记录 SHA。
- 测试命令、目标后端、退出结果、样例 / 用例数量、差分失败数量。
- 性能命令、环境与语料 hash、原始结果、median / p95 / p99 和内存变化。
- 对于设计 / 原型任务，记录决定、对照数据及仍未验证的内容。
- 对 BLOCKED 项，记录具体条件、已尝试内容、恢复条件和替代路径。

代码存在、编译成功、功能验收和性能达标是不同证据。DONE 只表示本任务验收完成，不代表全部语言或整个项目完成。

### 7.4 进度检查工具的要求

P0-10 实现 tools/progress.mbtx，读取本文的任务登记和 PROGRESS 状态表，至少检查：

1. ID 唯一、实现方案和进度表一致，依赖存在且没有循环。
2. 状态合法；DONE 有适用证据；BLOCKED 有原因和恢复条件。
3. READY / IN_PROGRESS 项的必需依赖已通过。
4. 门禁 PASSED 时，其必需任务和验证证据完整。
5. 父工作包包含子任务时，必需子项全部完成才能关闭。

工具已实现为 tools/progress.mbtx。门禁 G[n] 检查 P[n] 的全部登记父 / 子项；全部已登记子项按必需项处理，子项继承祖先的执行依赖。工具读取 DONE / PASSED 项所引用的 docs/evidence 文件，拒绝缺失或空文件。选择 active/ready/eligible 中可执行的叶子任务；已有子项的父工作包在子项完成后才成为验收下一项，防止容器遮住真正执行项。24个自测包含这些层级与已有负例，不修改状态。实际入口为：

```powershell
moon run --target native tools/progress.mbtx check
moon run --target native tools/progress.mbtx self-test
```

### 7.5 下一次实施的起点

P0原型、Windows G0/G1与P1全项已验收；P2前42/47子项及P2-01～P2-06父项DONE，下一P2-07.03。完整regexp/literal、strict/parameter/context局部义务及恢复/缺失节点完成，见REGEXP_INTEGRATION、JS_EARLY_ERRORS、JS_RECOVERY与docs/evidence/P2-07.02.md。839双模式/459包/26native链、2589规则回归/1858span、80missing/owning/112frames/18排列、4ABI/7C、48000同功能raw/729SHA独立复核通过；全部原始失败、版本差异、轮次/尾部/页面残留保留。整体预算、fuzz、完整JS、TS/project/typechecking/emit/cross-system按PROGRESS继续，goal active。



