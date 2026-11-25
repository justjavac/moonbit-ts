# justjavac/ts

以 MoonBit 编写、通过 moon native 运行的 JavaScript / TypeScript 工具链。当前 JavaScript 子集已支持普通表达式、全部 operators/assignments、conditional/sequence、成员/调用/new/optional chain、array/object/template 的 parse→AST→print、源码快照、紧凑 AST 与结构化诊断；完整 JS / TS / JSX / TSX 解析、转译与类型检查按阶段推进。

## 当前可用能力

- SourceText 保留原始 BytesView，范围相对视图自身，支持不可变 revision。
- Span、NodeId 和 IndexRange 检查边界与溢出；NodeRef 检查文件及版本。
- 内联 AST 热记录 16 B、span 冷列 8 B、共享 extras；finish 发布后只读，builder 别名不能继续修改。
- 根包重导出非 internal 公共类型；原生 CLI、测试与错误用例随每个实现任务验证，实际计数见 [PROGRESS](PROGRESS.md)。
- AST当前实现81种typed nodes、50个共享operator positions与source-order fields。Schema20保留static import73～77/export78～81和所有旧IDs；phase使用import declaration/expression现有第三热word，热记录16B/span8B、static import五word extras、named/star export六/四word records保持。NodeSlot保留Absent/child0，ImportAttributes保留缺失、显式空with和LegacyAssert。Class字段/方法使用直接热槽，static block使用statement range，function/arrow复用八word records；实际验收见PROGRESS。
- [静态import与attributes](docs/IMPORTS.md)已接入side-effect、default、named、namespace及组合、raw/cooked字符串和标准`with`。只在Module最外层声明；局部binding和canonical重复属性检查、恢复、预算与printer共享紧凑AST，`Absent`与`Present(empty)`保留显式空属性。验收记录见[P2-05.02](docs/evidence/P2-05.02.md)，示例：[imports.module.js](examples/imports.module.js)。
- [静态export](docs/EXPORTS.md)已实现并验收named/local、default expression/function/class、star/namespace reexport、字符串导出名、声明组合及标准with属性。Module顶层许可、Reference/Name角色、匿名default身份和分组、恢复/事务/consumer均随738debug/release、176完整C、6000samples/六PID/660测量期不变指纹通过，原件见[P2-05.03](docs/evidence/P2-05.03.md)，示例：[exports.module.js](examples/exports.module.js)。时间波动/动态profiling、跨声明引用绑定继续P8/P4；版本化扩展见下项。
- [模块表达式与扩展](docs/MODULE_EXPRESSIONS.md)已验收dynamic import/import.meta、source/defer的静态/动态阶段、Legacy2021 assert及独立配置。`SourcePhaseImports`支持Disabled/Tc39V1/YukuV1；`DeferredImports`支持Disabled/Tc39V1；`ImportAssertions`支持Disabled/Legacy2021，全部默认关闭。完整目标/frame/回滚、独立30000checks/30000RT、762native debug/release、202完整C记录、6000原始samples/六PID/724测量期指纹已通过，见[P2-05.04](docs/evidence/P2-05.04.md)，示例：[module-expressions.module.js](examples/module-expressions.module.js)。Yuku source options/属性与锁定TC39文本分别配置；当前最大95245nodes/528124bytes的core median off/on67.08795/72.861ms，complete134.9159/138.5357ms，tails/页面残留继续P8。
- [完整RegExp native validator](docs/REGEXP.md)与[所有literal接入](docs/REGEXP_INTEGRATION.md)已验收Legacy/u/v、captures/前向reference/同名alternative、2025 i/m/s modifiers、Unicode17精确属性与v sets/strings。Invalid保留RECOVERED，Limited保存原因/span并发布owning空Program；共享work/depth预算，原因使用稳定整数ID。828双模式、106902完整literal/39302精确诊断、19968变异、35完整C/12ABI、19200原始samples/16PID/778SHA最终独立复核通过；当前Node26/Unicode17的49规范差异与60明确MV排除、原始Yuku负例恢复差异和时间/页面波动全部保留，[证据](docs/evidence/P2-06.07.md)。示例：[regexp-literals.js](examples/regexp-literals.js)。完整JS/TS与跨系统能力以PROGRESS为准。
- Parser/printer 支持 ordinary primary、Boolean/null/this/BigInt/完整regexp、全部 50 operator positions、conditional/sequence、members/calls/spread/new/optional chain、array/object/template/tagged template、meta/import、await/yield 与对象 methods/accessors/super properties；固定与生成检查随任务验收。Private/class scope归P4，局部义务、恢复/预算与完整JS门禁继续P2-07/P2-08；TS grammar按后续阶段推进。
- 词法 schema v3 登记 158 个 token、85 words、七种目标与 Unicode 17.0.0；literals / JSX / 253 XHTML entities、decoded UInt16 按需缓存、bounded checkpoint、完整登记范围差分与 native 基准已接入。
- G1 快照的手写 lexer / 前端覆盖率为 98.63% / 95.40%；扩展后的完整 parser coverage 在 G2 重新验收，生成表单独核对。具体支持与后续 grammar 责任见 [lexer 能力矩阵](docs/LEXER_CAPABILITIES.md)。
- 当前表达式支持、独立参考适配与 G2 必需联调见 [expression 能力矩阵](docs/EXPRESSION_CAPABILITIES.md)。
- 顶层/block 共用 checked statement-list，保留 ASI/semicolon/EOF/brace 与 source-order；位置合同及完整 statement 后续任务见 [statement 文档](docs/STATEMENTS.md)。
- 普通 var/let/const 支持 Unicode/escaped bindings、完整 array/object patterns、initializer/comma、canonical duplicates 与 strict/lexical 名称限制；if/while/do/for/in/of/for-await 支持 NoIn、nullable clauses、single bodies、binding/assignment head 和 Await 许可校验。Script/CommonJs 的 contextual let、必要分组、Annex B 限定及 dangling else 已接入。
- Switch/case、try/catch/finally、with、throw/debugger、labels/break/continue/return 已接入；校验 clause order、重复 default、newline restrictions、label/iteration targets 与函数内外的跳转隔离。基本 catch patterns 共用 binding 核心，完整函数/context 语法按后续子项联调。
- [Pattern 核心](docs/PATTERNS.md) 支持 nested bindings/解构赋值、elisions、default/rest、computed keys、raw UTF-8 spans 和分组限制；449 native/debug/release、双 C ABI 与本项成功语料的6,000样本/六PID/60指纹已通过。
- [普通函数](docs/FUNCTIONS.md) 支持 declaration、named/anonymous expression、simple/non-simple binding 参数、default/final rest、参数 new.target、canonical duplicate/strict 检查与函数边界恢复；[P2-03.02](docs/evidence/P2-03.02.md) 已通过473native/debug/release、双C ABI、6000原始样本/六PID/79测量指纹。实际进度与P8待定位项见 PROGRESS。
- [普通/async arrows](docs/ARROWS.md) 支持 complex/default/rest 参数、expression/block body、NoIn/newline/strict 与 lexical new.target；ordinary cover 单次解析、async 歧义用同步事务和有界标量拒绝缓存。AST checkpoint 支持嵌套 edits/span 恢复和 nonce 校验；原生 max_depth 有效上限128。
- [Async/generator](docs/ASYNC_GENERATORS.md) 支持 declarations/expressions、async generator、Module top-level await、nullable yield/yield*、参数/body 独立许可、canonical duplicate 与 strict 参数义务。普通 cover 转箭头时补验 await/yield，跳过 nested function/arrow 自身边界；[P2-03.04](docs/evidence/P2-03.04.md) 已通过529native debug/release、双C ABI、6000samples/六PID/139测量指纹。
- [对象方法与访问器](docs/OBJECT_METHODS.md) 支持普通/async/generator/async generator、get/set、computed keys、unique parameters 与 lexical super properties。普通嵌套函数清除 super，箭头继承；对象方法拒绝 super call。`get()`/`set()`/`async()` 为普通方法名，setter 支持单个 default/destructuring 参数；最新验收状态见 PROGRESS。
- [Class header](docs/CLASSES.md) 已接入declaration/expression、named/anonymous、LHS heritage与空body/semicolon，strict与caller Await/Yield/new.target/super/parameter许可分开恢复。P2-04.01的608双模式tests、6000raw samples/六PID/双C ABI/257指纹与最终审核通过；示例：[class-headers.js](examples/class-headers.js)。
- [Class fields](docs/CLASS_FIELDS.md) 已实现public/private/computed/static fields、nullable initializers、ASI/name歧义与独立initializer frame；[P2-04.02验收](docs/evidence/P2-04.02.md) 的628双模式tests、16commands、85完整C定义、两wholefield references、6000raw samples/六PID/308指纹保留。波动、非线性和释放后内存继续P8。示例：[class-fields.js](examples/class-fields.js)。
- [Class methods](docs/CLASS_METHODS.md) 已验收methods/constructors/accessors、async/generator、derived super()与lexical arrows、caller keys及独立method frame；651双模式tests/16commands、2208语法策略/384semantic round trips/5928事务变异、两完整Yuku method源、90完整C定义、6000raw samples/六PID/350测量期指纹与最终审核通过。最大98945nodes/292149bytes的core median off/on18.559/19.84985ms、complete39.09995/40.3784ms；tails/Private残留继续P8，static/private局部规则由.04、综合class门禁由.05验收。示例：[class-methods.js](examples/class-methods.js)。
- Script/CommonJs 的 raw `use strict`、prologue membership、前置 legacy strings 与简单函数头的 retroactive strict 检查已实现；escaped/grouped/非 prologue 文字不激活 strict。Sloppy if/label 的普通 Annex B function 位置接受，strict 拒绝；printer 在省略 paren nodes 时恢复避免误激活 directive 的分组。
- [Class static/private](docs/CLASS_STATIC.md) 已完成直接statement list、独立strict/Await/return/arguments/control frame及canonical private声明校验；671native debug/release、100完整C定义、6000raw samples/六PID/388测量期unchanged指纹与最终审核通过；同staticness的getter/setter配对合法，其他同名冲突拒绝。Private scratch为可复用值数组，在每个checkpoint frontier为空。综合class已由.05验收，P4引用绑定和跨系统继续后续任务。示例：[class-static.js](examples/class-static.js)。
- [完整class验收](docs/CLASS_TESTING.md) 已通过20完整固定源/136080独立生成AST/span/role检查、68040逐字段语义往返与fixed points、80精确负例配置/24完整本地recovery树、1152恢复配置/4608anchors/36budgets/18384事务变异；修复async方法prefix换行注释打印。677双模式native tests/16commands、101完整C定义、6000raw samples/六PID/467测量期指纹复验与最终审核通过；当前最大76833nodes/269662bytes的core median off/on55.0741/59.53435ms，完整消费释放104.50035/112.7162ms；规模增长/tails/释放后残留继续P8。示例：[class-stage.js](examples/class-stage.js)，下一模块根目标入口：[SOURCE_GOALS](docs/SOURCE_GOALS.md)。
- [Statement oracle](docs/STATEMENT_TESTING.md) 已通过 12 个固定 Yuku pairs、19,008 个独立生成 AST/span/role 检查和 9,504 次打印往返；恢复/预算/字节变异另验证 768/3,174/6,048 次有界组合。
- [Function oracle](docs/FUNCTION_TESTING.md) 已核对36个完整正负源的接受结果、38次成功reference AST、48,096次独立生成检查和24,048次逐字段打印往返；5,208次事务变异与参数存储复用通过。588双模式测试、6,000raw samples/六memory PID/双C ABI/235指纹复验通过，P2-03父项完成；负例恢复差异和综合语料的非线性性能增长继续按PROGRESS跟踪。
- [资源管理扩展](docs/RESOURCE_MANAGEMENT.md) 固定 TC39 draft 字节/SHA256，默认关闭；显式 `resource_management=Tc39V1` / `--resource-management tc39-v1` 支持 using/await-using、完整 heads/for-await 和共享 AST/printer。Script 顶层、单条语句位置、名称/initializer/Await/lookahead 按固定规则检查；释放转换与类型协议继续由后续阶段实现。示例：[heads_resources.js](examples/heads_resources.js)。
- [模块综合验收](docs/MODULE_TESTING.md)已完成16完整固定源、1890独立mixed Program、15120精确检查/15120语义往返、恢复/预算/事务及432个child0检查。776双模式native tests、205完整C、12000原始samples/十二独立PID和两期1240/1256 SHA复验通过，812个生产/语料/native/toolchain输入跨期相同。新增`Scanner::checkpoint_current`在上下文重扫后恢复原token槽，保持16B marker且不复制表。标准722108bytes/121863nodes的off core两轮22.81105/22.8124ms、complete51.0469/50.9177ms；独立提案1018036bytes/157703nodes分别29.74395/30.0208ms、65.60395/66.0334ms。当前语料数据与未通过的regexp/JS/TS/跨系统责任见[P2-05.05](docs/evidence/P2-05.05.md)，示例：[module-integration.module.js](examples/module-integration.module.js)。
- 原生 CLI 支持 parse / print、--help / --version；成功 0、语法错误 1、参数或 I/O 错误 2。
- native 文件 / 计时 / 子进程探针已验证；基准驱动保存原始样本，支持构建、完整释放、批量和新进程调用。

## 构建与验证

```powershell
moon check --target native --deny-warn
moon test --target native
moon build --release --target native
moon run --release --target native src/cmd/main -- --help
moon run --release --target native tools/native_probe.mbtx
moon run --release --target native tools/verify_native.mbtx
moon run --release --target native tools/progress.mbtx check
moon run --release --target native tools/progress.mbtx self-test
moon run --release --target native src/examples/source
moon run --release --target native src/examples/ast
moon run --release --target native src/examples/parse
moon run --release --target native src/cmd/main -- print examples/directives.js --source-type script
moon run --release --target native src/cmd/main -- print examples/patterns.js
moon run --release --target native src/cmd/main -- print examples/functions.js
moon run --release --target native src/cmd/main -- print examples/async-generators.js
moon run --release --target native src/cmd/main -- print examples/class-headers.js --source-type script
moon run --release --target native src/cmd/main -- print examples/class-fields.js --source-type script
moon run --release --target native src/cmd/main -- print examples/class-methods.js --source-type script
moon run --release --target native src/cmd/main -- print examples/class-stage.js --source-type script --compact
moon run --jobs 1 --release --target native src/cmd/main -- print examples/module-expressions.module.js --source-phase yuku-v1 --deferred-imports tc39-v1 --import-assertions legacy-2021
moon run --jobs 1 --release --target native src/cmd/main -- print examples/module-integration.module.js
```

构建命令会输出实际可执行文件路径。当前验收使用隔离的moon 0.1.20261119 / moonc v0.10.21+dee3bb8d7-nightly（11月18日compiler/core），[实际工具链记录](docs/evidence/p2-05-05-toolchain.json)包含执行版本、SHA256和当前默认安装的差异；[toolchain.lock.json](toolchain.lock.json)保留原始基线。check/test/build/run使用--jobs 1；内存算法只使用core，CLI与维护工具使用固定0.22.4的MoonBit async native I/O。

## 实施与证据

- [PLAN](PLAN.md)：性能分析、功能目标与架构。
- [IMPLEMENTATION](IMPLEMENTATION.md)：任务、依赖与验收。
- [PROGRESS](PROGRESS.md)：实际状态与验证证据。
- [P0-01](docs/evidence/P0-01.md)：native 能力探针。
- [P0-02](docs/evidence/P0-02.md)：结构与 CLI。
- [P0-03](docs/evidence/P0-03.md)：基础类型与测试。
- [P0-04](docs/evidence/P0-04.md)：原始计时驱动与实际样本。
- [P0-05](docs/evidence/P0-05.md)：三种 AST 布局、容量、释放与真实内存。
- [P0-06](docs/evidence/P0-06.md)：标量 / v128 等价和包含复制成本的 native 测量。
- [P0-07](docs/evidence/P0-07.md)：正式布局、schema、API、C ABI 与验收。
- [P0-08](docs/evidence/P0-08.md)：实际 native 解析 / 打印 / CLI、恢复与 round-trip。
- [P0-09](docs/evidence/P0-09.md)：实际 parse / print / release / batch / startup 的 native 时间与独立内存。
- [P0-10](docs/evidence/P0-10.md) / [G0](docs/evidence/G0.md)：进度工具、20 个 native 自测和 Windows 原型验收。
- [P1-01](docs/evidence/P1-01.md) / [词法文档](src/lexer/README.mbt.md)：完整 vocabulary、Unicode 分类、生成与 native 差分。
- [P1-02](docs/evidence/P1-02.md) / [Source 文档](src/source/README.mbt.md) / [词法契约](docs/LEXER.md)：共享 UTF-8 decoder、UTF-16 坐标与区域校验。
- [P1-03](docs/evidence/P1-03.md)：完整 trivia、hashbang、HTML source-goal、缓存 peek 与去重。
- [P1-04](docs/evidence/P1-04.md)：Unicode / private / escaped identifier、keyword flags 与 canonical view。
- [P1-05](docs/evidence/P1-05.md)：完整 numeric / BigInt / separator 扫描、Annex B / Module、Unicode 后缀、raw print 与 C ABI。
- [P1-06](docs/evidence/P1-06.md) / [ADR-0002](docs/adr/0002-cooked-utf16.md)：raw string、UTF-16 units / surrogate、按需缓存 / 去重、revision 与实际 C ABI。
- [P1-07](docs/evidence/P1-07.md)：59 个 generated punctuators、regexp body / flags / owning parts、goal / rescan 与原生 C ABI。
- [P1-08](docs/evidence/P1-08.md)：template 续段、TV / TRV / source、tagged undefined、UTF-8、value-flavor 缓存与原生 C ABI。
- [P1-09](docs/evidence/P1-09.md)：JSX modes、253 XHTML facts / MIT / hashes、raw / decoded、EOF 回放、缓存分离与原生 C ABI。
- [P1-10](docs/evidence/P1-10.md)：token API、事务、owning values、预算与实际 C ABI。
- [P1-11](docs/evidence/P1-11.md)：固定参考 trace、grammar oracle、raw fuzz、bounded reproducer 与 EOF 回归。
- [P1-12](docs/evidence/P1-12.md)：十类 ASCII / SIMD、全部 lane / tail / UTF-8 差分与完整 native 压力基准。
- [P1-13](docs/evidence/P1-13.md) / [ADR-0003](docs/adr/0003-native-lexer-policy.md)：完整普通 native corpus、36,000 样本、27 内存进程，默认 Scalar、显式容量与按需 Store。
- [P1-14](docs/evidence/P1-14.md)：native 覆盖率、能力矩阵、公开边界与证据一致性。
- [P2-01.01](docs/evidence/P2-01.01.md)：JS grammar / operator / context / 固定参考合同。
- [P2-01.02](docs/evidence/P2-01.02.md)：实际 v2 AST / metadata、P0 迁移、C ABI、10,800 原始时间样本与 6 个内存进程。
- [P2-01.03](docs/evidence/P2-01.03.md)：actual ordinary primary / literal flags、regexp goals、native CLI、6,000 样本 / 6 内存进程和真实 C 成本。
- [P2-01.04](docs/evidence/P2-01.04.md)：全部 unary/update/binary/logical/power、625 infix pairs、真实 operator corpus、6,000 样本 / 6 内存进程与 native C。
- [P2-01.05](docs/evidence/P2-01.05.md)：members/calls/spread/new/chain/meta/import 框架、2,160 postfix triples / round-trip、6,000 样本与 corrected 内存/C 证据。
- [P2-01.06](docs/evidence/P2-01.06.md)：array/object/elisions、378 collection triples / round-trip、proto/角色与真实 native C/6,000 样本/六进程内存。
- [P2-01.07](docs/evidence/P2-01.07.md)：template/tagged/nested goals、216 raw/tag AST / round-trip、6,000 样本/六进程与实际 C；保留轮次分组和rescan成本。
- [P2-01.08](docs/evidence/P2-01.08.md)：conditional/sequence/16 assignments/simple targets/NoIn、1,024 AST/2,560 round-trip、294 native tests、6,000 样本/六进程与实际 C。
- [P2-01.09](docs/evidence/P2-01.09.md)：expression recovery/modes/budgets/scratch、307 native tests、24,576 raw 模式比较、4,000 预算失败路径样本与真实 before/after/C。
- [P2-01.10](docs/evidence/P2-01.10.md)：ordinary expression 联调、13固定参考pairs/101nodes与26round trips。
- [P2-02.01](docs/evidence/P2-02.01.md)～[P2-02.04](docs/evidence/P2-02.04.md)：statement-list/ASI、declarations/NoIn、controls、clauses/jumps/labels 的源码、native correctness/C与各自性能语料。
- [P2-02.05](docs/evidence/P2-02.05.md)：strict/directive/header/Annex B、Tc39V1 gate/CLI、429native/debug/release、6,000Script样本/六PID/35unchanged fingerprints；consume/print/batch及Private残留继续跟踪。
- [P2-02.06](docs/evidence/P2-02.06.md)：12固定pairs、19,008生成checks/9,504round trips、768恢复/3,174预算/6,048变异、436native/debug/release、6,000综合Script样本/六PID/53unchanged fingerprints；P2-02父项完成，consume tails/batch与Private残留继续跟踪。
- [P2-03.01](docs/evidence/P2-03.01.md)：nested pattern/default/rest、未发布AST编辑、基本declaration/catch、22valid/34invalid矩阵、449native/debug/release、双C ABI、6,000Module样本/六PID/60unchanged fingerprints；中size batch/print tails与Private残留继续跟踪。
- [AST 公共文档](src/ast/README.mbt.md)：实际执行的构造与访问示例。
- [Parser 文档](src/parser/README.mbt.md) / [Printer 文档](src/codegen/README.mbt.md)：原型支持集与已测试入口。

目标为 Windows / Linux / macOS 的 native 产品。本机 Windows 已开始验证，其余平台按进度表验收。API 在原型期会继续完善，当前包版本不代表完整 TypeScript 兼容已经完成。

## License

MIT。依赖保留其各自协议；Unicode 数据与生成表保留 [Unicode License V3](third_party/unicode/17.0.0/LICENSE.txt)，XHTML entity facts 保留 [Yuku MIT notice](third_party/jsx_entities/LICENSE)，资源管理规范快照保留 [BSD-3-Clause notice](third_party/resource_management/LICENSE)。
