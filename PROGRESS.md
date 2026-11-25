# moonbit-ts 进度与验收记录

> 更新：2026-11-25。范围与任务定义：[IMPLEMENTATION.md](IMPLEMENTATION.md)；架构与性能依据：[PLAN.md](PLAN.md)。
> 本文件记录实际工作。Goal active；P0/P1与Windows G0/G1已验收，P2前42/47子项及P2-01～P2-06父项DONE。完整regexp/literal、strict/parameter/context局部义务及恢复/缺失节点已验收，下一P2-07.03整体预算与owning生命周期；完整P0～P8范围保持。

## 1. 当前快照

| 项目 | 当前状态 |
| --- | --- |
| 当前阶段 | P0 / P1 已通过，P2-01～P2-06 父项 DONE，进入 P2-07 |
| 下一项 | P2-07.03 深度、节点、extras、scratch、推测work与owning生命周期 |
| 进行中的代码任务 | 0；P2-07.02独立验收完成，P2-07.03 READY；整体预算入口和重复扫描计费继续实施，完整P0～P8 goal active |
| 近期任务完成 | 24 / 24（P0 / P1） |
| 后续工作包验收 | 6 / 48（P2～P8，进入阶段前拆子任务） |
| P2 必需子项 | 42 / 47 DONE；ordinary expressions/statements/patterns/functions/arrows/suspension/methods/heads/resources、完整class/module/regexp/literal、strict/parameter/context局部义务及恢复/缺失节点通过；整体预算、fuzz和全JS等待其余子项 |
| 核心父项登记 | 72，30 个 DONE 项；不是工程工时百分比 |
| 阶段门禁通过 | 2 / 9；G0 / G1 为 Windows x64 原型与 lexer 验收 |
| 源码基线 | ordinary expressions/statements/functions、完整class/module与所有regexp literal已验收。AST v20/81kinds、diagnostics v27；Hot16B/Span8B/NodeSlot8B/ImportAttributes12B、Context248B/ParseResult56B；regexp Input/Budget24B、GroupFrame16B/ClassFrame24B/Character12B/Engine104B/NameStore72B/Validation56B/Diagnostic12B/资源停止payload16B、PropertyAlias12B/537records/3888byte pool。ResourceManagement及source/defer/assert默认Disabled，lexer v3；full JS/TS/P4引用绑定待后续 |
| 模块配置 | justjavac/ts；MIT、默认 native、source = src |
| 本次核对的工具链 | 隔离MOON_HOME：moon 0.1.20261119/738607b；moonc v0.10.21+dee3bb8d7-nightly，驱动与七个compiler/formatter/runner/header/core组件SHA256均匹配P2-05.01成功记录。当前默认安装差异保留；check/test/build/run --jobs 1；见p2-06-07-final-second-toolchain.json |
| 功能验证 | P2-07.02独立review实际退出0：839debug/release、459parser/codegen、26native链、2589局部规则/1858span回归、80missing/old owning及112caller frame checks、18诊断排列、4ABI/7完整C；诊断根RECOVERED、printer入口拒绝和确定性params排序通过，见p2-07-02-final-acceptance.json。所有前置regexp和参数规则证据保留 |
| 性能验证 | .02同功能before/current两轮48000raw、160轮次/80池化统计和729冻结SHA复验通过；2语料×2规模×2collector×5原生生命周期，全部AST/output/input checksum相同。32groups off directives core before/current 0.38600/0.38210ms、完整消费释放0.86310/0.84430ms；所有轮次/尾部及batch波动保留，详见p2-07-02-final-summary.md。当前项owning由功能/事务与C验证；动态CPU/allocator/泄漏、稳定收益和cross-system继续P8，.01六PID及原始regexp性能证据保留 |
| 实际阻塞 | 未登记；未满足前置依赖的任务保持 TODO |

文档完成不计为编译器实现；当前源码和实际验证以任务表及证据为准。

## 2. 状态与计数规则

| 状态 | 使用条件 |
| --- | --- |
| TODO | 未认领，或前置依赖未完成，或工作包尚未拆解 |
| READY | 输入、交付与验收清楚，所有必需依赖通过，可以开始 |
| IN_PROGRESS | 已认领并实际执行，记录负责人和开始日期 |
| REVIEW | 交付物完成，适用检查已有结果，正在核对验收与接口 |
| DONE | 验收完成且有证据；设计任务注明设计性质，不宣称编译器实现已完成 |
| BLOCKED | 存在实际阻塞，记录原因、已尝试内容和恢复条件 |

门禁另外使用 NOT_STARTED、IN_PROGRESS、PASSED、FAILED。普通依赖尚未满足不标为 BLOCKED。FAILED 门禁说明具体失败内容与复验要求。

单个执行者建议同时只认领一个主要任务。每个任务结束、发现实际阻塞、改变范围或通过门禁时更新本文件；持续任务至少在本次工作结束时留下检查点，不需要按日创建空更新。

报告进度使用“完成交付物、通过用例 / 执行用例 / 登记用例、阶段门禁、实测性能”。72 个父项大小不同，不能用完成个数直接计算整个工程的百分比。

## 3. 文档与设计状态

| ID | 交付 | 状态 | 证据 |
| --- | --- | --- | --- |
| DOC-01 | 性能分析与架构 PLAN | DONE | PLAN.md，包含锁定源码依据与基准边界；不包含本机性能重跑 |
| DOC-02 | 详细实施和依赖方案 | DONE | IMPLEMENTATION.md，24 个近期任务、48 个后续工作包、9 个门禁 |
| DOC-03 | 初始进度与更新规则 | DONE | 本文件；初始化时实现为零，当前实际状态由任务表和证据更新 |

| 决策 | 状态 | 下一步证据 |
| --- | --- | --- |
| 纯 moon native 产品形态 | 已明确 | P0-02 落实实际配置，最终 G8 核对原生产物 |
| 基础 Program 前移到 P4 | 已设计 | P4-04 实现，支持 P5 / P6 的程序级输入 |
| AST 物理布局 | ADR-0001 Accepted，16 B 内联热记录 + 8 B span 冷列 | P0-07 实际值记录对照、C ABI、独立进程内存和正式 API 测试 |
| SIMD 接口与阈值 | P0-06 原型通过，正式启用待完整 lexer 测量 | 512 B 原型候选阈值，P1-12 / P1-13 测实际分布、复制与 UTF-8 成本 |
| cooked 文本存储 | ADR-0002 Accepted，按需 UInt16 newtype / source-local cache | P1-06 全部 fixed units / surrogate、escape、raw / owning view / revision / 去重与实际 C ABI |
| 原生 parser / operator 合同 | ADR-0004 Accepted；v2 AST / metadata已实施，实际grammar待P2 | P2-01.02：50位置/旧IDs、41typed kinds、真实C/构造/read/release；context/speculation/grammar继续按子项验收 |

## 4. 核心任务状态表

负责人和证据为“—”表示未认领或未产生。下面是实际状态，任务定义及依赖以 IMPLEMENTATION 为准。

| ID | 任务 / 工作包 | 状态 | 负责人 | 证据 |
| --- | --- | --- | --- | --- |
| P0-01 | 锁定环境与 native 基线 | DONE | Codex | docs/evidence/P0-01.md、原始 native 探针 JSON；退出码 0 |
| P0-02 | native / MIT / src 与根包迁移 | DONE | Codex | docs/evidence/P0-02.md、CLI 原始结果；native 构建成功 |
| P0-03 | SourceText、Span、ID 与边界 | DONE | Codex | docs/evidence/P0-03.md；15 个 native 测试通过 |
| P0-04 | 原生基准驱动与结果协议 | DONE | Codex | docs/evidence/P0-04.md、p0-04-driver.json；21 native tests 通过 |
| P0-05 | AST 布局、容量与释放对照 | DONE | Codex | docs/evidence/P0-05.md；72 时间组合、27 内存进程、MSVC ABI 断言，26 native tests |
| P0-06 | 标量 / SIMD 可行性原型 | DONE | Codex | docs/evidence/P0-06.md；7 差分 tests，96 native 时间组合与复制成本，生成 C 使用 SSE2 |
| P0-07 | 布局、schema 与访问契约 | DONE | Codex | docs/evidence/P0-07.md；ADR Accepted、正式 C ABI、36 时间组合、27 内存进程与 45 native tests |
| P0-08 | 最小原生解析到输出链路 | DONE | Codex | docs/evidence/P0-08.md；64 native tests、11 CLI 用例、实际示例、round-trip 与恢复 |
| P0-09 | 原生基线与生成 C 核对 | DONE | Codex | docs/evidence/P0-09.md；27,000 时间样本、20 CLI 墙钟、9 内存进程、实际 C ABI、66 native tests |
| P0-10 | G0 与进度一致性工具 | DONE | Codex | docs/evidence/P0-10.md；20 个 native 自测、72 父项 / 9 门禁实际 check、66 核心 native tests；文档已同步 |
| P1-01 | token、关键词与 Unicode 定义 | DONE | Codex | docs/evidence/P1-01.md；158 kinds / 85 words、Unicode 17 SHA256 / 15,040 B 表、全位置 native 差分、16 B Token ABI、72 tests |
| P1-02 | UTF-8、位置与行终止符 | DONE | Codex | docs/evidence/P1-02.md；全部 scalar / 非法序列、坐标与 sparse checkpoint、源码区域责任、真实 C ABI、83 native tests |
| P1-03 | trivia、hashbang 与注释 | DONE | Codex | docs/evidence/P1-03.md；完整 whitespace、hashbang / HTML goal、collect / skip、256 bytes、peek / EOF 去重、90 native tests |
| P1-04 | 标识符、private name 与 escape | DONE | Codex | docs/evidence/P1-04.md；Unicode / private / escape、85 keyword flags、canonical owning views、parser 角色、真实 C ABI、97 tests |
| P1-05 | 数字、BigInt 与 separator | DONE | Codex | docs/evidence/P1-05.md；radix / fraction / exponent / separator / BigInt、Unicode 后缀 / 恢复、Annex B / Module、真实 C ABI、107 tests |
| P1-06 | 字符串与 cooked UTF-16 | DONE | Codex | docs/evidence/P1-06.md；完整 string escape、全部 fixed Unicode units / surrogate、cache / 去重 / revision、Module / raw printer、真实 C ABI、120 tests |
| P1-07 | 标点与 regexp 词法目标 | DONE | Codex | docs/evidence/P1-07.md；59 generated punctuators、Div / RegExp / rescan、全 flag subsets、UTF-8 / views、真实 C ABI、133 tests |
| P1-08 | template 与嵌套续段 | DONE | Codex | docs/evidence/P1-08.md；四种 template roles / 续段、nested / regexp、TV / TRV / source、tagged / UTF-8 / cache、真实 C ABI、142 tests |
| P1-09 | JSX 词法模式 | DONE | Codex | docs/evidence/P1-09.md；七种目标、JSX names / raw / attributes、253 entities / provenance、EOF / goal 回放、真实 C ABI、151 tests |
| P1-10 | token API、lookahead 与回滚 | DONE | Codex | docs/evidence/P1-10.md；七种目标 / pending / EOF / nested / ABA / owning values、预算与实际 C ABI；162 native tests |
| P1-11 | lexer 差分与 fuzz | DONE | Codex | docs/evidence/P1-11.md；38 固定 trace / 503,462 生成 token checks / 49,152 raw mutation、EOF bug 修复、bounded reproducer；168 native tests |
| P1-12 | scanner SIMD 集成 | DONE | Codex | docs/evidence/P1-12.md；十类 ASCII / SIMD、全 lane / tail / UTF-8 / tables、49,152 expanded raw fuzz；80 native 压力组合与实际 C ABI；176 tests |
| P1-13 | 完整原生 lexer 基准 | DONE | Codex | docs/evidence/P1-13.md；全部目标 / 36,000 native 样本 / 27 内存进程、默认 Scalar / explicit hint / 按需 cache、Bool rescan C；179 tests |
| P1-14 | lexer 门禁 G1 | DONE | Codex | docs/evidence/P1-14.md、G1.md；193 native tests、3 工具 tests、20 进度自测、98.63% lexer / 95.40% core、35 digests / 7 measured source 通过 |
| P2-01 | JS 表达式 | DONE | Codex | docs/evidence/P2-01.10.md；10/10必需子项DONE，ordinary expression/reference/native基线；完整primary交叉项按G2联调 |
| P2-02 | JS 语句、声明与 ASI | DONE | Codex | docs/evidence/P2-02.06.md；6/6必需子项DONE，普通statements/NoIn/strict/directive/Annex B、固定/生成/recovery/native基线；完整patterns/functions等交叉项按P2-03/G2联调 |
| P2-03 | pattern、function 与 arrow | DONE | Codex | 7/7必需子项DONE；docs/evidence/P2-03.07.md及acceptance.json；完整patterns/functions/arrows/suspension/methods/heads/resources、固定/生成oracle与事务/native基线已验收；全JS交叉项按G2联调 |
| P2-04 | class、private 与 super | DONE | Codex，2026-11-23 | docs/evidence/P2-04.05.md；5/5子项DONE，完整固定/独立生成AST/roles/恢复/事务与native/C/时间/内存/467测量期指纹及最终审核通过；P4引用绑定、module/regexp/full JS按后续依赖继续 |
| P2-05 | 模块目标与 import / export | DONE | Codex，2026-11-25 | docs/evidence/P2-05.05.md及acceptance.json；5/5子项DONE，完整固定/独立生成/恢复/事务/consumer/printer、native/C/两套性能及两测量期SHA/812跨期输入已验收；P4依赖继续 |
| P2-06 | regexp pattern 语法 | DONE | Codex，2026-11-25 | docs/evidence/P2-06.07.md；.01～.07全部DONE，完整validator与所有literal、共享预算/恢复/native最终独立复核通过；完整JS门禁继续P2-07/P2-08 |
| P2-07 | JS 错误、恢复与预算 | IN_PROGRESS | Codex，2026-11-25 | .01～.02 DONE，docs/evidence/P2-07.02.md及final-acceptance.json；.03 READY，.04 TODO，整体预算与fuzz继续 |
| P2-08 | JS 完整门禁 G2 | TODO | — | — |
| P3-01 | TS 基础类型语法 | TODO | — | — |
| P3-02 | TS 复杂类型语法 | TODO | — | — |
| P3-03 | JSX grammar | TODO | — | — |
| P3-04 | TS 声明与 d.ts | TODO | — | — |
| P3-05 | TSX 歧义与推测 | TODO | — | — |
| P3-06 | TS / JSX 门禁 G3 | TODO | — | — |
| P4-01 | walk、builder 与 AST 验证 | TODO | — | — |
| P4-02 | scope 与 early errors | TODO | — | — |
| P4-03 | 声明合并与引用表 | TODO | — | — |
| P4-04 | 引用、基础 Program 与 resolver | TODO | — | — |
| P4-05 | JS / TS / JSX printer | TODO | — | — |
| P4-06 | 映射、原生前端门禁 G4 | TODO | — | — |
| P5-01 | 类型擦除与编辑区间 | TODO | — | — |
| P5-02 | enum / namespace 转换 | TODO | — | — |
| P5-03 | class 与 parameter properties | TODO | — | — |
| P5-04 | decorator lowering | TODO | — | — |
| P5-05 | module emit | TODO | — | — |
| P5-06 | JSX lowering | TODO | — | — |
| P5-07 | ES target 与 helper | TODO | — | — |
| P5-08 | 转译验证与门禁 G5 | TODO | — | — |
| P6-01 | TypeStore 与 canonical types | TODO | — | — |
| P6-02 | 基础类型与关系 | TODO | — | — |
| P6-03 | 泛型、推断与实例化 | TODO | — | — |
| P6-04 | 函数、重载与 this | TODO | — | — |
| P6-05 | class / interface 类型语义 | TODO | — | — |
| P6-06 | flow、narrowing 与 strict | TODO | — | — |
| P6-07 | 复杂类型、JSX、JSDoc 与 lib | TODO | — | — |
| P6-08 | 类型规则门禁 G6 | TODO | — | — |
| P7-01 | 配置与完整 resolver | TODO | — | — |
| P7-02 | Program 与 typed emit 联调 | TODO | — | — |
| P7-03 | 声明与 declaration map | TODO | — | — |
| P7-04 | project references 与构建图 | TODO | — | — |
| P7-05 | 文件增量与签名失效 | TODO | — | — |
| P7-06 | 持久缓存与生命周期 | TODO | — | — |
| P7-07 | 原生 check / build / watch | TODO | — | — |
| P7-08 | 项目完整门禁 G7 | TODO | — | — |
| P8-01 | 原生性能收敛 | TODO | — | — |
| P8-02 | 跨系统、架构 native 交付 | TODO | — | — |
| P8-03 | 文档、示例与覆盖率 badge | TODO | — | — |
| P8-04 | 最终门禁 G8 | TODO | — | — |

### P2 必需子项状态

子项继承父项依赖；源码/规格合同任务单独注明设计性质，不将其计作相应 grammar 已完成。

| ID | 任务 / 工作包 | 状态 | 负责人 | 证据 |
| --- | --- | --- | --- | --- |
| P2-01.01 | JS schema / operator / context / fixture 合同 | DONE | Codex | docs/evidence/P2-01.01.md；设计合同、50operator/10自测、14pairs/29指纹、24进度自测、193native tests通过 |
| P2-01.02 | operator metadata / v2 typed AST / P0迁移 | DONE | Codex | docs/evidence/P2-01.02.md；50metadata/41kinds、203native/22ASTrelease tests、双C ABI、10,800timing/6memory processes；grammar未扩展 |
| P2-01.03 | 普通primary / literals / regexp goal | DONE | Codex | docs/evidence/P2-01.03.md；217native tests、384flag cases、raw/legacy facts/UTF-8/goals、native CLI、6,000samples/6memory processes、双C ABI |
| P2-01.04 | unary/update/binary/logical/power | DONE | Codex | docs/evidence/P2-01.04.md；231native tests、625infix pairs/双模式、6,000samples/6memory processes、双C ABI与native CLI |
| P2-01.05 | members/calls/new/optional chain框架 | DONE | Codex | docs/evidence/P2-01.05.md；248native tests、2,160AST/2,160round-trip、6,000samples/6corrected memory进程（另6原始）、双C ABI/Arguments40B |
| P2-01.06 | array/object/spread/孔洞 | DONE | Codex | docs/evidence/P2-01.06.md；260native tests、378AST/378round-trip、85keys/64proto pairs、6,000samples/六memory进程、双C ABI |
| P2-01.07 | template/tagged/nested goals | DONE | Codex | docs/evidence/P2-01.07.md；270native tests、216AST/216round-trip、TV/TRV/raw/nested trace、6,000samples/六memory进程、双C ABI；轮次差异/SomeToken候选保留 |
| P2-01.08 | conditional/sequence/assignments/targets | DONE | Codex | docs/evidence/P2-01.08.md；294native tests、1,024AST/2,560round-trip/60NoIn、6,000samples/六memory进程、双C ABI/Parsed16B/Arguments40B |
| P2-01.09 | expression recovery/contexts/budgets | DONE | Codex | docs/evidence/P2-01.09.md；307native tests/88parser/35printer release、24,576raw模式、4,000actual limits samples、before/after/C/owning snapshots |
| P2-01.10 | expression oracle/native基线 | DONE | Codex | docs/evidence/P2-01.10.md；313native tests、13pairs/101nodes/26round trips、6,000samples/六memory进程/双C ABI；轮次分组保留 |
| P2-02.01 | statement/block/semicolon框架 | DONE | Codex | docs/evidence/P2-02.01.md；328native/99parser/31AST release tests、真实before/after、6,000samples/六memory进程/StatementList12B/双C ABI |
| P2-02.02 | variable/lexical declarations | DONE | Codex | docs/evidence/P2-02.02.md；348native/113parser/40printer release、324bindings/44let、真实before/after、6,000samples/六memory进程/双C ABI；print/batch成本保留 |
| P2-02.03 | conditional/loops/for heads | DONE | Codex | docs/evidence/P2-02.03.md；373native/126parser/44printer release、80round trips、真实before/after、6,000samples/六memory进程/双C ABI；大size print/batch成本保留 |
| P2-02.04 | switch/try/with/jumps/labels | DONE | Codex | docs/evidence/P2-02.04.md；408native/146parser/49printer release、60round trips、真实before/after、6,000samples/六memory进程/双C ABI/LabelFrame16B；残留与分组保留 |
| P2-02.05 | ASI/directives/AnnexB/扩展合同 | DONE | Codex | docs/evidence/P2-02.05.md；429native/debug/release、5extension CLI cases、13prior reference pairs、3spec hashes、双C ABI/Token16、6,000samples/六memory进程/35unchanged SHA256；完整using grammar仍归P2-03.06 |
| P2-02.06 | statement oracle/native验收 | DONE | Codex | docs/evidence/P2-02.06.md；12pairs/119nodes/24round trips/25SHA256、19,008generated checks/9,504round trips/138,240nodes、768recovery/3,174budgets/6,048mutations、436native/debug/release、15commands/5CLI gates、双C ABI、6000samples/六PID/53unchanged fingerprints；consume tails/batch/Private残留继续跟踪 |
| P2-03.01 | binding/assignment patterns/rest/default | DONE | Codex | docs/evidence/P2-03.01.md；schema8/62kinds、旧IDs/受控编辑、四样本0/4→4/4、449native/debug/release、22valid/34invalid矩阵、44round trips/20anchor/6budget/6coordinate、50AST、双C ABI、6000samples/六PID/60unchanged fingerprints；完整heads/functions/事务继续按依赖验收 |
| P2-03.02 | function expression/declaration/parameters | DONE | Codex | docs/evidence/P2-03.02.md；473native/debug/release、八样本1/8→8/8、1584+24policy checks/288round trips/32anchor/6budget、双C ABI/FormalParameters12/ParameterSlot16、6000samples/六PID/79unchanged fingerprints；残留/tails/batch分组继续P8-01 |
| P2-03.03 | arrow/async cover/事务 | DONE | Codex | docs/evidence/P2-03.03.md；507native/debug/release、2184policy checks/384round trips/40anchor/1918mutations、双C ABI/ArrowAttempt20/ParserState108/ParserCheckpoint280、6000samples/六PID/117unchanged fingerprints；缓存/栈/恢复span真实失败及tails/残留保留 |
| P2-03.04 | async/generator/await/yield/strict义务 | DONE | Codex | docs/evidence/P2-03.04.md；529native debug/release、3456policies/384round trips/120anchors/31296mutation checks、双C ABI/32definitions、6000samples/六PID/139unchanged fingerprints；negative diagnostic单独验收，recovery AST继续.07/G2 |
| P2-03.05 | object methods/accessors/HomeObject | DONE | Codex，2026-11-23 | docs/evidence/P2-03.05.md；p2-03-05-acceptance.json与自检通过；16CLI样本0/16→16/16，550debug/release、3808policies/456round trips/144anchors/38592mutation checks、双C ABI/48definitions、6000samples/六PID/167unchanged fingerprints；tails/batch/Private变化继续P8-01 |
| P2-03.06 | patterns/for-await/AnnexB联调 | DONE | Codex，2026-11-23 | docs/evidence/P2-03.06.md；p2-03-06-acceptance.json实际命令通过；20CLI样本2/20→20/20，575debug/release、576head/336Annex policies/256round trips/156anchors/86016mutation checks、双C ABI/65definitions、6000samples/六PID/202unchanged fingerprints；tails/batch/Private继续P8-01 |
| P2-03.07 | function/arrow/pattern oracle/native | DONE | Codex，2026-11-23 | docs/evidence/P2-03.07.md；p2-03-07-acceptance.json与实际命令退出0；588debug/release与16commands、36接受/38fixed AST/76round trips、48096generated checks/24048semantic round trips、5208事务变异与存储复用、双C ABI/66defs、6000timing/六memory PID/235unchanged指纹全部通过；非线性增长/tails/batch/残留继续P8-01 |
| P2-04.01 | class/heritage/strict框架 | DONE | Codex，2026-11-23 | docs/evidence/P2-04.01.md；acceptance.json及实际命令退出0，CLI0/16→16/16、schema13/kinds69、608debug/release tests/16commands、1464policies/336semantic round trips/312recovery policies/156anchors/16budgets/128frames/4416事务变异、双C ABI/75defs、五old oracles、6000timing/六PID/257unchanged fingerprints全部通过；完整成本/tails/batch/残留继续P8-01 |
| P2-04.02 | fields/private/computed/initializers | DONE | Codex，2026-11-23 | docs/evidence/P2-04.02.md；acceptance.json退出0、CLI0/18→18/18、schema14/kinds70、628debug/release/16commands、1776policies/264semantic round trips/384recovery policies/192anchors/16budgets/256frames/5880事务变异；两wholefield references、85完整C定义、五旧oracles、完整consumer、6000timing/六PID/308unchanged fingerprints全部通过；波动/增长/tails/残留继续P8-01 |
| P2-04.03 | methods/constructors/accessors/super | DONE | Codex，2026-11-23 | docs/evidence/P2-04.03.md；acceptance退出0，schema15/kinds71、CLI0/24→24/24、651debug/release/16commands、2208policies/108key forms/384round trips/384recovery policies/576anchors/16budgets/256frames/5928事务变异、两完整method reference/五旧oracles、90完整C定义、6000timing/六PID/350测量期unchanged inputs全部通过；postprocess原源码SHA匹配且仅suffix路径修复；tails/残留继续P8 |
| P2-04.04 | static blocks/local member errors | DONE | Codex，2026-11-23 | docs/evidence/P2-04.04.md；acceptance/实际命令退出0；schema16/72kinds、671双模式/16commands、CLI valid0/20→20/20与invalid7/16→16/16、636static/4608private policies、288round trips/384frames/384recovery policies/576anchors/16budgets/5784事务变异0stops、68Node检查/4全源AST显式await差异、100完整C定义/实际ABI与旧oracle通过，6000raw samples/六PID/388测量期unchanged指纹全部通过；增长/轮次/tails/残留继续P8 |
| P2-04.05 | class oracle/native验收 | DONE | Codex，2026-11-23 | docs/evidence/P2-04.05.md；acceptance/实际命令退出0，677双模式/16commands/101C定义，20完整源接受与AST/40RT/80negative policies/24本地完整恢复树，136080生成checks/68040RT、1152recovery/4608anchors/36budgets/18384事务变异0stops；11历史注册/7deferred、五旧oracles、6000raw samples/六PID/467测量期unchanged指纹全部通过；prefix打印修复和真实失败保留，增长/tails/残留继续P8 |
| P2-05.01 | root source-goals/module AST | DONE | Codex，2026-11-24 | docs/evidence/P2-05.01.md；acceptance/实际命令退出0，基线0a41d1a；schema17/72kinds、684debug/release/16commands、三C单元/107完整定义、12metadata/96parse policies/48budgets/144adoptions/24非法投影拒绝/12consumer checksum、48已有grammar/20CLI、class完整源与五旧oracles通过；6000samples/六PID/509测量期unchanged inputs；tuple分配/工具链恢复/真实失败与轮次/tails/残留保留 |
| P2-05.02 | static imports/attributes | DONE | Codex，2026-11-24 | docs/evidence/P2-05.02.md；713debug/release、17commands、133完整C定义、12960独立生成源/103680checks/51840RT、6000samples/六PID/585测量期unchanged输入与最终机器审核通过 |
| P2-05.03 | exports/reexports/attributes | DONE | Codex，2026-11-24 | docs/evidence/P2-05.03.md；738debug/release/18commands、176C定义/final2 ABI、独立30784checks/15392RT、83engine、6000samples/六distinct PID/660测量期unchanged与最终机器审核通过；真实失败保留 |
| P2-05.04 | dynamic import/meta/扩展合同 | DONE | Codex，2026-11-24 | docs/evidence/P2-05.04.md、MODULE_EXPRESSIONS.md；762debug/release/19commands、202完整C含26本项定义/Context248、独立30000checks/30000RT、六完整源32fixed AST/40negative/64RT、87engine、6000原始samples/六不同PID/724测量期unchanged及最终机器审核通过；全部初始失败和argv清单修复保留 |
| P2-05.05 | module oracle/native验收 | DONE | Codex，2026-11-25 | docs/evidence/P2-05.05.md及acceptance.json；776debug/release/20commands/205完整C、16完整固定源、1890distinct mixed/15120checks/15120RT、429engine/30probes、12000samples/12distinct PID、1240及1256测量期SHA/812跨期native输入相同；checkpoint回归与全部失败/恢复过程保留 |
| P2-06.01 | regexp规范/Unicode/native API合同 | DONE | Codex，2026-11-25 | docs/evidence/P2-06.01.md及final-review.json；19完整来源、784debug/release/21commands、Input24B/Budget24B/Span8B/mode4B、10完整C定义/测量C SHA一致、1800raw samples/19unchanged输入；1byte读取偏慢未归因；合同性质 |
| P2-06.02 | basic atoms/assertions/classes/quantifiers | DONE | Codex，2026-11-25 | docs/evidence/P2-06.02.md及final-review.json；794debug/release/21commands、315固定/263VM、131072范围/384UTF8模式检查、16完整C及Frame8/Engine88/Result56、3600samples/29unchanged SHA；ordinary grammar验收 |
| P2-06.03 | captures/lookaround/names/backreferences | DONE | Codex，2026-11-25 | docs/evidence/P2-06.03.md及final-review.json；802debug/release/22commands、2247固定/1824captures/2206VM、24576生成及capture/22976VM/1600逐项规范witness、37完整C、32400samples/36不同PID/721unchanged与最终自检；ADR-0009 Accepted |
| P2-06.04 | Unicode属性/别名 | DONE | Codex，2026-11-25 | docs/evidence/P2-06.04.md；808双模式/23commands、537spellings/3888pool、51101独立cases/241规范VM差异、30完整C/12B描述符、33600samples/32PID/748SHA/112quantile、7200交错plain样本/独立复核及大输入5%噪声检查通过；所有失败与异常保留 |
| P2-06.05 | v sets/strings/intersection/subtraction | DONE | Codex，2026-11-25 | docs/evidence/P2-06.05.md；814双模式/24commands、15639oracle/1371spans、31完整C/24PID/1009当前SHA、48000samples/160统计及两测量期逐原件review通过 |
| P2-06.06 | regexp固定/生成oracle/恢复 | DONE | Codex，2026-11-25 | docs/evidence/P2-06.06.md及final-review-first.json；817双模式/26native链/6strict工具/5自测、100196完整oracle/39316spans、47C/15ABI、2400samples/24统计/767SHA独立复核；全部失败与小v轮次差异保留 |
| P2-06.07 | regexp parser接入/native性能 | DONE | Codex，2026-11-25 | docs/evidence/P2-06.07.md；final-review-first实际退出0，828双模式/26native链、106902literal/39302spans、19968变异、2原始源/4AST/8RT、35C/12ABI、19200raw/192统计/16PID/778测量期SHA独立复核；全部失败、版本差异及波动保留 |
| P2-07.01 | strict/parameter/context义务整合 | DONE | Codex，2026-11-25 | docs/evidence/P2-07.01.md、p2-07-01-final-acceptance.json；832双模式/26native链、2589完整规范-VM-native、1858span、144存储、6ABI/8C、36000raw/6PID/738SHA独立复核，41/47 |
| P2-07.02 | Error/Missing nodes/diagnostics/recovery | DONE | Codex，2026-11-25 | docs/evidence/P2-07.02.md、p2-07-02-final-acceptance.json；839双模式/459包/26native链、2589规则回归/1858span、80missing/owning/112frames/18排列、4ABI/7C、48000raw/729SHA独立验收，42/47 |
| P2-07.03 | 深度/节点/extras/scratch/推测work/owning预算 | READY | — | .02前置已验收；入口缺少extras/scratch限制及重复扫描计费，按IMPLEMENTATION与PARSER合同实施 |
| P2-07.04 | grammar/raw fuzz与native验收 | TODO | — | — |
| P2-08.01 | 完整JS grammar/AST/context联调 | TODO | — | — |
| P2-08.02 | JS native coverage/基准/C审计 | TODO | — | — |
| P2-08.03 | G2/文档/矩阵/进度 | TODO | — | — |

## 5. 阶段与平台验收

| 门禁 | 内容 | 状态 | 证据 |
| --- | --- | --- | --- |
| G0 | 原型、布局、接口和 native 基线 | PASSED | docs/evidence/G0.md；P0-01～P0-10 DONE，Windows x64 原型与进度 / 证据核对通过 |
| G1 | 完整 lexer 与原生差分 / 基准 | PASSED | docs/evidence/G1.md；P1 全部 DONE，能力矩阵、native coverage、35 源码 / 7 measured source 一致性通过 |
| G2 | 完整 JS parser | IN_PROGRESS | P2前42/47子项DONE，P2-01～P2-06父项DONE；所有regexp/literal、局部义务和恢复已验收；整体预算/fuzz和全grammar继续联调 |
| G3 | TS / d.ts / JSX / TSX parser | NOT_STARTED | — |
| G4 | 完整前端、基础 Program、printer / maps | NOT_STARTED | — |
| G5 | 非类型依赖转译首版 | NOT_STARTED | — |
| G6 | 完整类型规则与 memory Program | NOT_STARTED | — |
| G7 | 配置、typed emit、声明、增量和 CLI | NOT_STARTED | — |
| G8 | 功能、性能、生命周期与跨系统交付 | NOT_STARTED | — |

| 系统 | 环境核对 | 编译器功能测试 | 性能基线 |
| --- | --- | --- | --- |
| Windows | P0-01固定x64/CPU，P2-07.02隔离工具链驱动/七组件SHA256复验 | G0/G1 PASSED；839native双模式/26commands，完整class/module/regexp、参数义务及恢复；G1历史coverage保留，完整JS按G2继续 | P2-07.02同功能48000raw/160轮次/80池化统计、7完整C与729当前SHA独立审核；.01六PID、旧regexp EXE/轮次/allocator残留保留，性能收敛继续P8 |
| Linux | 待登记 | 未开始 | 未建立 |
| macOS | 待登记 | 未开始 | 未建立 |

各架构在实际验证时增加独立记录；不能从同一系统另一架构的成功推定通过。

## 6. 证据记录模板

下面是填写格式，不是已有测试或基准结果：

```text
记录 ID：E-P0-05-001
任务：P0-05
类别：NativeBenchmark / NativeTest / Interface / DesignDecision
执行者与日期：
源码 SHA 或文件 hash：
平台 / CPU / 工具链 / C 编译器 / flags：
输入语料与 hash：
可复现命令：
退出结果与用例数量：
median / p95 / p99 / 内存 / 扩容与复制：
原始结果或日志路径：
验收结论与仍未通过内容：
```

任务表证据列引用 docs/evidence/P0-01～P0-10、P1-01～P1-14 的实际记录与原始 JSON。P0 子集、P1 压力与固定普通语料已有 native 基线，parser / checker 全语言性能仍待后续验收。

## 7. 工作包拆解与变更

P2～P8 在进入阶段前拆子任务，使用 P2-01.01 这样的稳定 ID，在 IMPLEMENTATION 增加输入、交付和验收，在本文件增加状态行。父工作包完成条件为所有必需子项验收通过。

更新顺序为：

1. 先记录当前工作的真实结果和证据。
2. 修改相应任务 / 子任务状态。
3. 重新核对下游依赖与门禁，不自动跨阶段。
4. 同步当前快照、未完成事项和最后检查点。
5. 范围变化时保留原因和前后内容，退役 ID 不复用。

状态矛盾、缺失证据或依赖未通过时，优先修正记录。性能回归或功能差分失败应重开实际受影响项，而不是仅在备注中保留失败却维持 PASSED。

## 8. 阻塞与联调清单

当前尚未登记实际阻塞。后续 BLOCKED 项填写：

| 任务 | 阻塞条件 | 已尝试内容 | 恢复条件 | 下一步 |
| --- | --- | --- | --- | --- |

必须跟踪的后续联调事项：

| 事项 | 关闭工作包 | 当前状态 |
| --- | --- | --- |
| P2-05.05两独立语料与120逐轮统计：标准off core22.81105/22.8124ms、complete51.0469/50.9177ms；提案off core29.74395/30.0208ms、complete65.60395/66.0334ms；标准32group off batch18.8568/15.5895ms，最大complete p9952.9203/60.8325ms；released Private标准off/on0.984375/0.76171875MiB、提案0.03125/0.02734375MiB | P8-01 | TODO；12000raw samples/12distinct PID/两期1240与1256全部SHA/812跨期native输入相同保留；同版本重复session、动态CPU/RC/allocator、场景顺序/tails与真实对象存活继续核验，不以不同语料/池化median/OS残留推导收益或泄漏 |
| P2-05.03 off complete两轮259.509/72.5128ms，池化core/complete p99193.5926/564.6985ms；on batch p993046.6296ms；released PrivateΔ0.6796875/0.08203125MiB | P8-01 | TODO；6000未裁剪samples/六distinct PID/660测量期unchanged、60per-round与准确输出消费边界保留。32→1024 core0.94545/1.25995→33.4903/38.23705ms；需隔离场景/轮次/系统负载与动态CPU/RC/allocator，不能把后轮更低或不同语料当优化收益；OS residual不是对象泄漏证据 |
| P2-05.02 imports语料32→1024groups core off/on0.6723/0.77595→86.3856/97.761ms（节点约32倍）；32group batch p9962.6753/66.5716ms；released PrivateΔ0.14453125/0.140625MiB | P8-01 | TODO；6000raw samples/六distinct PID/585测量期unchanged输入、60per-round与精确print/output消费边界保存。最大core两轮较接近，增长/场景/tails/实际对象存活及CPU/RC/allocator仍需同版本隔离与重复session定位，不从静态C或OS counters推导零分配/无泄漏 |
| P2-05.01 root-goals语料off最大两轮core65.8955/18.0092ms、complete135.2439/35.286ms；on batch10两轮1219.79805/396.40555ms；4group batch平均单次15.4098/16.42885ms高于complete4.4971/4.4064ms，released PrivateΔ0.26171875/1.0390625MiB | P8-01 | TODO；6000raw samples/六PID/509测量期unchanged inputs、60per-round统计与实际toolchain更正保存；构建期OOM/页面文件不足与运行时证据分开，系统状态/场景分组/tails/CPU/RC/allocator需同版本隔离与重复session定位，不将后轮更低或池化median当作优化收益，不从OS counters判定对象泄漏 |
| P2-04.03方法语料core/complete/print/batch tails与released PrivateΔoff/on1.75/0.39453125MiB | P8-01 | TODO；6000raw samples/六PID/350测量期unchanged inputs保存；16→128中位数接近节点增长，仍需同版本动态CPU/RC/allocator与重复session证据，不推导跨编译器/系统比值 |
| P2-04.04 static/private语料16→128 core3.8224/3.58535→75.9737/73.17805ms；16group batch单次17.06711/16.912055ms高于complete7.2969/8.06145ms，released PrivateΔ0.26171875/0.90234375MiB | P8-01 | TODO；6000raw samples/六distinct PID/388测量期unchanged inputs与全部轮次保存；增长/场景/tails、只读状态查询环境影响及CPU/RC/allocator成因需同版本隔离与重复session定位，不据不同历史语料归因或推导速度比 |
| P2-04.05综合class语料4→32 core4.4123/4.525→55.0741/59.53435ms；4group batch平均单次12.85565/13.326905ms高于complete8.78925/8.7471ms；released PrivateΔ1.01171875/1.03515625MiB | P8-01 | TODO；6000raw samples/六distinct PID/467测量期unchanged inputs与全部轮次保存；增长/场景/tails及CPU/RC/allocator、实际对象存活和重复session原因需同版本隔离定位，不从不同历史语料推导速度比，不用OS counters确认无泄漏 |
| 程序级 const enum 与依赖类型信息的转换 | P7-02 | TODO |
| emitDecoratorMetadata 的完整语义 | P7-02 | TODO |
| 完整 resolver / 配置与类型检查组合 | P7-01, P7-02, P7-08 | TODO |
| 推断公开类型与声明输出 | P7-03, P7-08 | TODO |
| 增量、负缓存、global augmentation 与干净全量等价 | P7-05, P7-08 | TODO |
| P2-01.06 与 P2-02.04 after-release Private 残留；需重复 session/对象生命周期/RC 证据 | P8-01 | TODO；各阶段独立 PID/raw counters 保留，不能由一次 OS counter 推断无泄漏 |
| P2-01.07/.10、P2-02.03/.04 时间分组，含 .04 token-on consume-release 11.822/42.175ms | P8-01 | TODO；全部 raw 样本保留，需同版本隔离/原生 profile |
| P2-02.02/.03/.04 大 size print/batch 额外成本与公开 rescan Some[Token] | P8-01 | TODO；静态 C 与实际时间保留，尚未确认完整调用链成因 |
| P2-02.05 Script 的 AST consume-release 49.033/54.713ms、大 size print/batch、after-release Private 1.242/1.926MiB | P8-01 | TODO；6000 raw samples/六PID counters/35unchanged fingerprints已保存，动态CPU/RC/allocator证据待验收 |
| P2-02.06综合Script consume-release median11.212/11.717ms但p95/p99达48–53ms；batch10平均单次43.7/45.6ms；after-release Private0.51171875/0.890625MiB | P8-01 | TODO；6000 raw samples/六PID/53unchanged fingerprints保存，分组/尾部/batch差异需同版本动态CPU/RC/allocator与重复session定位 |
| P2-03.01新observer/pattern语料：64group consume2.047/2.297ms但batch平均单次8.044/8.250ms；大size print-on p99104.089ms；after-release Private0.125/0.140625MiB | P8-01 | TODO；6000raw samples/六PID/60unchanged fingerprints保存，场景/轮次/尾部差异与真实对象/RC/allocator待动态profile；不与旧observer直接比较 |
| P2-03.02 functions语料：16group consume1.9936/2.1939ms但batch平均单次7.902325/8.23324ms；大size consume p99100.1684/107.9582ms；after-release Private1.015625/1.91015625MiB | P8-01 | TODO；6000raw samples/六PID/79unchanged fingerprints保存，重复session/实际对象/RC/allocator与CPU定位待验收；OS counter不能确认无泄漏 |
| P2-03.03 arrows语料：16group consume2.735/2.90675ms但batch平均单次11.465345/11.84091ms；大size core p9959.5909/64.4639ms、consume p99120.0897/119.8102ms、print-on p99123.2238ms；after-release Private1.01171875/1.53515625MiB | P8-01 | TODO；6000raw samples/六PID/117unchanged fingerprints保存，场景/轮次/尾部与RC/allocator/CPU定位待验收；不以median或OS counters宣称收敛/无泄漏 |
| P2-03.04 suspension语料：16group consume3.0089/3.184ms但batch平均单次12.427315/12.980015ms；大size core p9961.6076/72.8877ms、consume p99130.6633/138.7766ms、print-on p99138.4842ms；after-release Private1.015625/1.53515625MiB | P8-01 | TODO；6000raw samples/六PID/139unchanged fingerprints保存，场景/轮次/tails、重复session和实际RC/allocator/CPU成因待定位；不用不同语料和边界推导速度比/释放成本 |
| P2-03.05 methods语料：16group consume3.2321/3.57055ms但batch平均单次13.3816/13.877335ms；大size core p9966.7358/74.1044ms、consume p99136.1639/150.0788ms、print-on p99122.8249ms；after-release median Private0.2578125/1.02734375MiB | P8-01 | TODO；6000raw samples/六distinct PID/167unchanged fingerprints与24per-round stats保存；tails/batch/重复session及动态RC/allocator/CPU成因待定位，不从OS counters确认无泄漏 |

P5 的局部转译门禁通过不能关闭这些事项；G7 / G8 需要全部有相应证据。

## 9. 更新记录与下一检查点

| 日期 | 变更 | 代码进度影响 |
| --- | --- | --- |
| 2026-11-21 | 完成 PLAN 的性能与架构分析 | 无，仍为初始化脚手架 |
| 2026-11-21 | 补 IMPLEMENTATION 和本文件；前移基础 Program；登记 72 父项与 9 门禁 | 无，0 个实现父项验收完成 |
| 2026-11-21 | 建立 active goal；完成 native 探针、项目迁移、基础类型与原始样本驱动 | P0-01～P0-04 DONE，21 native tests 通过 |
| 2026-11-21 | 完成三种 AST 布局、容量、释放与实际内存对照，检查生成 C ABI | P0-05 DONE，26 native tests，开始 P0-06 |
| 2026-11-21 | 完成标量 / v128 分类、尾部、分块差分与复制成本 native 基准 | P0-06 DONE，33 native tests，开始 P0-07 |
| 2026-11-21 | 选择内联紧凑 AST，落实 typed schema / API / immutable snapshot，验证实际 C ABI | P0-07 DONE，45 native tests，开始 P0-08 |
| 2026-11-21 | 完成 P0 JS 解析、UTF-8 / 注释、printer、CLI、fuzz / round-trip 与生命周期验证 | P0-08 DONE，64 native tests，11 CLI cases，开始 P0-09 |
| 2026-11-21 | 完成实际 parser / printer 时间、内存、启动和 C ABI 基线；记录 source / exe / C 指纹 | P0-09 DONE，66 native tests，开始 P0-10 |
| 2026-11-21 | 实现进度工具、20 个 native 自测与真实证据读取，同步实际接口和基线，关闭 Windows 原型 G0 | P0-10 DONE，G0 PASSED，P1-01 READY |
| 2026-11-21 | 固定 158 个 token、85 words 与 Unicode 17，生成 15,040 B 分类表并完成全位置 native 差分 / ABI | P1-01 DONE，72 native tests，P1-02 READY；G1 IN_PROGRESS |
| 2026-11-21 | 共享严格 UTF-8 decoder，增加 owning LineMap 与 256-byte sparse checkpoints，验证全部 scalar / 坐标与 C ABI | P1-02 DONE，83 native tests；P1-03～P1-07 READY |
| 2026-11-21 | 完成 trivia / hashbang / HTML source-goal 与缓存 peek，证明 table / EOF / diagnostic 不重复 | P1-03 DONE，90 native tests；下一项 P1-04 |
| 2026-11-21 | 完成 Unicode / private / escaped identifiers、全部关键词标记、canonical views 与 P0 parser 角色接入 | P1-04 DONE，97 native tests；下一项 P1-05 |
| 2026-11-21 | 完成 numeric / BigInt / separator / Annex B、Unicode 后缀恢复与 raw print 验证；新增不可覆盖的证据快照工具 | P1-05 DONE，107 native tests；下一项 P1-06 |
| 2026-11-21 | 完成 strings / escape / cooked UInt16、source-local cache / 去重 / revision、全部 fixed Unicode units 与真实 C ABI；ADR-0002 Accepted | P1-06 DONE，120 native tests；下一项 P1-07 |
| 2026-11-21 | 完成 59 个 generated punctuators、regexp / flags / rescan / goal 回滚、原生 C ABI；生成报告不覆盖历史 | P1-07 DONE，133 native tests；下一项 P1-08 |
| 2026-11-21 | 完成 template roles / nested 续段、TV / TRV / tagged undefined / source UTF-8、value-flavor 缓存与原生 C ABI | P1-08 DONE，142 native tests；下一项 P1-09 |
| 2026-11-21 | 完成 JSX tag / text / attribute、253 XHTML facts / MIT / SHA256、EOF raw 回放与 value-flavor cache；token schema v3 | P1-09 DONE，151 native tests；下一项 P1-10 |
| 2026-11-21 | 完成 owning inline checkpoint、lazy owner-free markers、nested single-use / ABA / budget、七种模式回滚与实际 C ABI | P1-10 DONE，162 native tests；P1-11 READY |
| 2026-11-21 | 完成 38 固定 trace、503,462 生成 token checks、49,152 raw mutation、bounded reducer与 pinned MIT / SHA256；修复 EOF tag replay | P1-11 DONE，168 native tests；P1-12 READY |
| 2026-11-21 | 完成十类真实 scanner ASCII / SIMD、全 lane / tail / UTF-8 / owning cache差分；48,000 完整压力样本与实际 C ABI | P1-12 DONE，176 native tests；P1-13 READY |
| 2026-11-21 | 完成真实 / controlled corpus、全部 goals、36,000 完整 native 样本与 27 memory processes；Bool rescan 消除内部 Some，ADR-0003 固定默认策略 | P1-13 DONE，179 native tests；P1-14 READY |
| 2026-11-21 | 完成 native coverage、14 个公开边界 tests、三份 .mbtx 维护入口 / 3 工具 tests、35 coverage digests / 7 measured source 校验；能力矩阵与公共文档同步 | P1-14 DONE，G1 PASSED；193 native tests、20 进度自测；准备 P2 拆解 |
| 2026-11-21 | 按依赖拆 47 个 P2 子项，明确 function/class/object methods/regexp 的 grammar 归属与完整 G2 联调 | P2-01 / P2-01.01 IN_PROGRESS；设计性质不计 grammar完成 |
| 2026-11-21 | 固定50 JS operator位置与14对 canonical Git reference snapshots；文档落实v2/context/事务合同；进度工具改为选择可执行子项 | 10 operator合同自测、24进度自测、29文件指纹通过；P2-01.01待最后验收 |
| 2026-11-21 | 完成P2-01.01合同与native验证快照，明确设计与实际grammar计数 | P2-01.01 DONE；193native/3coverage tests、24进度/10合同自测、来源通过；P2-01.02 READY |
| 2026-11-21 | 落实50共享operator位置与41-kind typed AST、P0绑定力/roles/facts迁移；修复基准callback并移除每节点benchmark box；完成实际C/原始时间/独立内存与公开文档 | P2-01.02 DONE；203native/22ASTrelease tests、10,800timing/6memory processes、双C ABI；P2-01.03 READY |
| 2026-11-22 | 接入ordinary primary、raw literal legacy flags、regexp goals/受限后缀metadata与safe slash printer；完成native oracle/CLI/源语料/C/时间/内存/文档 | P2-01.03 DONE；217native tests、384flag cases、6,000samples/6memory processes/双C ABI；P2-01.04 READY |
| 2026-11-22 | 接入全部unary/update/binary/logical/power、target/strict delete、分组facts与safe compact输出；完成实际operator语料/native C/时间/内存 | P2-01.04 DONE；231native tests、625infix pairs/双模式、6,000samples/6memory processes/双C ABI；P2-01.05 READY |
| 2026-11-22 | 接入member/call/spread/new/chain与meta/import框架、schema4语法bits、shared scratch/lean import；完成native oracle/C/时间/内存，修复并保留错标签原件 | P2-01.05 DONE；248native tests、2,160AST/2,160round-trip、6,000samples/6corrected memory进程、双C ABI；P2-01.06 READY |
| 2026-11-22 | 接入array/object/elisions/spread与key/value角色、候选proto解码/重复setter、bounded recovery和safe object printer；完成原生C/语料/时间/内存 | P2-01.06 DONE；260native tests、378AST/378round-trip、6,000samples/六memory进程；token on释放残留如实登记；P2-01.07 READY |
| 2026-11-22 | 接入template/tagged/raw/undefined TV与nested lexical goals、第二shared scratch及safe printer；完成270native tests、6,000原始时间/六memory进程与C审计 | P2-01.07 DONE；216AST/216round-trip；记录轮次分组和Some[Token]成本；P2-01.08 READY |
| 2026-11-22 | 接入conditional/sequence/16assignments/simple targets/NoIn；修正initializer逗号角色并恢复printer分组；完成native语料/C/时间/内存 | P2-01.08 DONE；294native tests、1,024AST/2,560round-trip/60NoIn、6,000samples/六memory进程；P2-01.09 READY |
| 2026-11-22 | 修正missing property吞掉caller token与非法node budget诊断；验收parens/token/comment模式、scratch、work/depth与旧snapshot；保存真实before/after和limits性能 | P2-01.09 DONE；307native tests、24,576raw模式、4,000limits samples、双C ABI；P2-01.10 READY |
| 2026-11-22 | 验收13对固定Yuku AST/101nodes/26round trips与组合grammar；合并六syntax families并保存95,105nodes的实际原生时间/内存/C；慢样本及轮次分组如实登记 | P2-01.10和P2-01父项DONE；313native tests、6,000samples/六memory进程；P2-02.01 IN_PROGRESS |
| 2026-11-22 | 收敛checked statement-list与Statement/ListItem位置；修正EOF block span和多余root brace恢复；验收ASI/scratch/source-order与真实native框架语料 | P2-02.01 DONE；328native tests、99parser/31AST release、before/after、6,000samples/六memory进程/双C ABI；P2-02.02 IN_PROGRESS |
| 2026-11-22 | 完成普通declarations/strict bindings/contextual let/NoIn head hook；修正省略括号后的let-bracket打印；observer读取roles并保存新native语料/C/时间/内存 | P2-02.02 DONE；348native tests、113parser/40printer release、324bindings/44let、真实before/after、6,000samples/六memory进程/双C ABI；P2-02.03 IN_PROGRESS |
| 2026-11-22 | 接入六类if/loops、schema5/47kinds、nullable for cold record、NoIn/Of/head/body校验与dangling-else printer；修正do的while body边界，封存实际原生测试/时间/内存/C | P2-02.03 DONE；373native/37AST/126parser/44printer/14corpus release、80round trips、6,000samples/六memory进程/双C ABI；P2-02.04 READY |
| 2026-11-22 | 接入switch/try/with/throw/debugger、label/jump/function隔离、schema6/57kinds与LabelFrame16B；修正RECOVERED block打印，保存新Module语料及实际原生测试/C/时间/内存 | P2-02.04 DONE；408native/45AST/146parser/49printer/16corpus release、60round trips、6,000samples/六memory进程/双C ABI；记录consume分组/Private残留；P2-02.05 READY |
| 2026-11-22 | 完成strict raw/prologue/retroactive简单headers/Annex B、schema7/directive flags与分组打印；固定Tc39V1草案/默认关闭/gate/CLI，新增Script corpus并冻结测量版本 | P2-02.05 DONE；429native/debug/release、5CLI gates、13prior pairs、双C ABI、6000samples/六PID/35unchanged SHA256；记录consume/print/batch与Private残留，P2-02.06 READY |
| 2026-11-22 | 建立本地源码检查点93dbbab；P2-02.06锁定完整12statement pairs，加入type/span/nullability/fields与raw/placed comment metadata验证 | 固定oracle2/12→12/12、119nodes/24round trips、431native/4adapter release、15verification commands与25fixture hashes通过；P2-02.06仍IN_PROGRESS，生成oracle/recovery/综合性能未验收 |
| 2026-11-22 | 完成独立statement模型、role/span/table对照、恢复/预算/raw mutation与五家综合Script语料，保留固定metadata合同与全部历史原始证据 | P2-02.06及P2-02父项DONE；19,008checks/9,504round trips、768/3,174/6,048组合、436native/debug/release、6000samples/六PID/双C ABI/53unchanged fingerprints；consume tails/batch/Private残留登记P8-01；P2-03.01 READY |
| 2026-11-22 | 完成nested binding/assignment patterns、default/rest、分组/role/UTF8/恢复/预算、未发布AST编辑与基础declaration/catch hooks；扩展observer并保留原始失败和回归记录 | P2-03.01 DONE，17/47子项；449native/debug/release、四样本0/4→4/4、双C ABI/GroupOrigin12/CoverError12、6000samples/六PID/60unchanged hashes；中size batch/大size print tails与OS残留继续P8-01；.02 READY |
| 2026-11-22 | 完成普通function declaration/expression、复杂/default/rest参数、参数前frame/strict/duplicate与原Token复用/digest槽、shared AST/printer；保留真实失败/回归/C/时间/内存 | P2-03.02 DONE，18/47子项；473native/debug/release、八样本1/8→8/8、双C ABI/FormalParameters12/ParameterSlot16、6000samples/六PID/79unchanged hashes；batch分组/consume tails/Private残留继续P8-01；.03 READY |
| 2026-11-22 | 完成普通/async arrows、单次cover、同步checkpoint/preflight/undo span、独立return/new.target/await/yield frame、有界标量拒绝缓存与内联attempt/state；保留缓存重复/栈/恢复范围/工具真实失败与原始采样 | P2-03.03 DONE，19/47子项；507native/debug/release、十二样本2/12→12/12、2184policies/384round trips/40anchors/1918mutations、双C ABI、6000samples/六PID/117unchanged fingerprints；16group batch/大size core tails/Private残留继续P8-01；.04 READY |
| 2026-11-23 | 完成async/generator/async generator、Await/Yield/yield*、name/header/body许可、canonical duplicate/strict参数义务及cover islands补验；保留工具/测试失败、负例诊断与原生证据 | P2-03.04 DONE，20/47子项；529native/debug/release、十二样本0/12→12/12、3456policies/384round trips/120anchors/31296mutation checks、双C ABI/32definitions、6000samples/六PID/139unchanged fingerprints；tails/batch/Private残留继续P8-01；.05 READY |
| 2026-11-23 | 完成对象methods/get/set/async/generator/HomeObject、独立super flags/lexical arrows、unique/arity与computed key边界；保留旧v1语料限制、脚本/C/metadata失败和全部正式采样 | P2-03.05 DONE，21/47子项；550native/debug/release、十六样本0/16→16/16、3808policies/456round trips/144anchors/38592mutation checks、双C ABI/48definitions、6000samples/六PID/167unchanged fingerprints/24per-round stats；tails/batch/Private变化继续P8-01；.06 READY |
| 2026-11-23 | 完成共享declaration/catch/for patterns、for-await/Await隔离、Annex B交叉与固定Tc39V1 using/await-using；共用资源scope/readonly option/内联Token与延迟names buffer，保留真实失败和全部原生测量 | P2-03.06 DONE，22/47子项；575native/debug/release、20CLI样本2/20→20/20、576head/336Annex policies/256round trips/156anchors/86016mutation checks、双C ABI/65definitions、6000samples/六PID/202unchanged fingerprints；tails/batch/Private继续P8-01；.07 READY |
| 2026-11-23 | 完成static blocks/独立strict-Await-return-arguments-control frame、canonical private局部声明与共享值表，保留真实失败和原Yuku await差异 | P2-04.04 DONE，27/47子项；671debug/release/16commands、100完整C定义、6000timing/六PID/388测量期unchanged指纹与最终机器审核通过；增长/轮次/tails/残留继续P8；.05 READY |
| 2026-11-23 | 完成整个class固定/独立生成AST/roles、NoIn/frame恢复、完整本地负例树和事务/native验收；修复async方法prefix换行注释的语义打印回归，保留20完整源/11旧注册/7deferred与真实失败 | P2-04.05与P2-04父项DONE，28/47子项；677debug/release/16commands、136080exact checks/68040RT、1152recovery/4608anchors/36budgets/18384事务变异0stops、101C定义、6000timing/六PID/467测量期unchanged指纹与最终审核通过；增长/tails/残留继续P8；P2-05.01 READY |

| 2026-11-24 | 完成公共Lang/SourceType、Program元数据与所有owning根/adoption、CLI/consumer/reference/printer；修复实际tuple allocation并恢复隔离工具链/串行构建，保留全部真实失败与测量metadata边界 | P2-05.01 DONE，29/47子项；684debug/release/16commands、三C单元/107完整定义、6000samples/六PID/509测量期unchanged指纹与最终机器审核通过；60轮次统计、显著漂移/tails/残留继续P8；P2-05.02 READY |

| 2026-11-24 | P2-05.02实现static imports/attributes、schema18/77kinds、共享五word声明记录和inline attributes、parser/printer/恢复/预算；独立生成与固定完整参考通过，隔离工具链七组件SHA256复验，三个实际C单元审核与三组成功native语料已导出 | 用户暂停goal，paused；本项保持IN_PROGRESS。已有12960生成源/103680精确checks/51840语义往返、48/48独立Node syntax-only，17条native检查实际退出0。尚未采集本项time/memory或最终验收，未增加DONE计数；详细原件见docs/evidence/P2-05.02.md |

| 2026-11-24 | 恢复goal后完成完整release、readiness、585输入冻结、实际6000samples/六独立PID、测量期全部指纹复验与最终机器审核；补原生计时边界并保留所有旧失败原件 | P2-05.02 DONE，30/47子项；713debug/release、17commands、133完整C定义、585/585 unchanged。实际core median86.3856/97.761ms、complete189.67555/203.0108ms；规模非线性/tails/释放残留继续P8；P2-05.03 READY，设计输入EXPORTS/ADR-0007 Proposed不计作grammar完成 |

| 2026-11-24 | 完成四类static export、default匿名声明/表达式身份、Reference/Name角色、共享records/NodeSlot、coupled builder/validation/consumer/printer、恢复与事务；修复真实Some wrapper和collector分支，保留所有失败原件 | P2-05.03 DONE，31/47；738debug/release/18commands、176完整C/final2 ABI、30784独立checks/15392RT、83engine、6000samples/六distinct PID/660测量期unchanged与最终审核通过；轮次/tails/残留继续P8；P2-05.04 READY |

| 2026-11-24 | 完成dynamic import/meta、固定版本source/defer/assert、三独立配置/owning metadata、热word phase与共享attributes、全部frames/rollback/consumer/printer；修复辅助脚本及Windows argv长度限制并保留失败 | P2-05.04 DONE，32/47；762debug/release/19commands、202完整C含26本项定义、独立30000checks/30000RT、六完整源32fixed/40negative/64RT、87engine、6000samples/六不同PID/724测量期unchanged与最终审核通过；P2-05.05 READY |

| 2026-11-25 | 完成完整module总表、独立mixed Program、原生标准/提案语料及consumed-token checkpoint回归；修正oracle政策、实际C.inner符号、汇总路径与早期CLI快照，保留所有失败和两段测量期真实证明 | P2-05.05 DONE，33/47子项，P2-05父项5/5 DONE；776双模式/20commands/205C、12000samples/12PID、1240与1256 SHA/812跨期native输入及最终验收通过；P2-06.01 READY |

| 2026-11-25 | 完成regexp全文/Unicode17/固定Yuku来源、公开owning输入与mode、checked预算、doc/facade和原生接口成本；修正C提取器并保留全部失败与原始采样 | P2-06.01 DONE，34/47子项；784debug/release/21commands、19完整来源、10完整C、1800samples/19unchanged SHA；仅合同验收，1byte读取成本待归因；P2-06.02 READY |

| 2026-11-25 | 完成ordinary regexp、非递归frames、source/UTF8/capture预扫描、legacy/u值模型、全byte range对、独立VM矩阵、完整native/C与三模式成本；保留全部失败及原始样本 | P2-06.02 DONE，35/47；794双模式/21commands、315native/263VM、16C、3600samples/29unchanged与最终review通过；properties/names/v classes仍显式Unsupported；.03 READY |

| 2026-11-25 | 完成canonical scalar names/forward refs、互斥分支partition与i/m/s grammar，独立逐对生成模型定位V8嵌套false positives；修正source寿命/保留字/mutex冻结并保留全部失败与原始样本 | P2-06.03 DONE，36/47；802双模式/22commands、2247fixed/24576generated、1600witness/零未解释差异、37C、32400samples/36PID/721unchanged、108quantile复算与最终review通过；P2-06.04 READY |

| 2026-11-25 | 完成完整ECMA/Unicode17精确属性、537共享pool记录及独立全别名/角色/变异/byte-span矩阵；修正shortlex、保留词、工具输出上限/规范重复/参考差异与完整C抽取，保留全部失败；补交错plain对照排除未复现大回归 | P2-06.04 DONE，37/47；808双模式/23commands、51101native/50860VM/241精确规范差异、30C/12B描述符、33600samples/32PID/748SHA/112quantile及7200交错样本独立review通过；P2-06.05 READY |

| 2026-11-25 | 完成v nested sets/union/intersection/subtraction/q/string properties/MayContainStrings及标量frames；依据完整规范修复&& lookahead，移除无用Some pop，保留失败及旧EXE替换事实并固定新产物重测 | P2-06.05 DONE，38/47；814双模式/24native链/8strict工具、15639native/VM/1371spans、31C/24PID/1009当前SHA、48000raw/160统计及两测量期独立review通过；.06 READY，变慢与跨系统继续P8 |

| 2026-11-25 | 完成完整standalone RegExp三状态、100196独立组合与源坐标/owning/预算/raw变异验收；修正null VM投影、核对facade实际C调用并从失败步骤续跑，保留所有原件与小v时间波动 | P2-06.06 DONE，39/47；817双模式/26native链/6strict工具/5自测、39316spans/99350captures/61443depth、47C/15ABI、2400raw/24统计/767SHA最终独立复核；.07 READY，P0～P8 goal active |

下一检查点：P2-07.02恢复策略、Error/Missing nodes和稳定诊断独立复核已验收；进入P2-07.03整体预算与owning生命周期。完整JS/TS/项目编译及跨系统/P2～P8门禁继续，goal active。

| 2026-11-25 | P2-07.01按固定ECMA-262修正sloppy simple async/generator重复参数误拒绝；832双模式/26native链、2589完整规范-VM-native/1858span/144slot、6ABI/8C、36000raw/6PID/738SHA独立验收 | P2为41/47；.02 READY；VM默认lazy漏报、最初模型/测试/工具失败与batch/页面差异均保留 |
| 2026-11-25 | P2-07.02修复诊断根无声打印与同位置params不稳定排序；839双模式/459包/26native链、80missing/owning/112frames/18排列、4ABI/7C、48000同功能raw/729SHA独立验收 | P2为42/47；.03 READY；保留全部初始失败、两轮尾部与batch波动，整体预算/fuzz/G2/P3～P8继续 |

tools/progress.mbtx当前实际核对72父项/47子项/9门禁、依赖/父子项/证据与可执行下一leaf，累计24native自测；历史P0-10的20项报告保持原始版本，新层级证据随P2-01.01快照保存。

