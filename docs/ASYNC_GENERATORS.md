# Async / generator / await / yield 合同

P2-03.04 DONE，基线 ef715e2；纯 MoonBit native。Async/generator/await/yield 核心、参数义务、529native debug/release、实际C/6000samples/六PID/139测量指纹已验收，见 [本项证据](evidence/P2-03.04.md)。普通函数/复杂参数与箭头的单次cover、同步事务和标量拒绝缓存继续共用，完整goal仍active。

## 语法和上下文

支持 async function declaration/expression、generator function declaration/expression、async generator，以及普通/async arrows中的对应expression grammar。Async prefix与function之间禁止LineTerminator，escaped async不能充当前缀；function与star之间遵循普通token/trivia规则。Declaration name采用outer Yield/Await，function expression name采用自身Yield/Await；parameters/body采用自身许可，退出恢复caller。Async/generator形式不使用仅适用于sloppy ordinary function的Annex B单Statement例外。

AwaitExpression使用UnaryExpression operand，裸await左侧不能直接作为exponentiation base，分组恢复许可；只有await context识别operator，Module还保留await binding/reference义务。YieldExpression进入AssignmentExpression，保存nullable argument和yield* delegate事实；yield后的LineTerminator控制argument，yield*必须有argument，operand使用对应In许可。高binding-power、prefix/postfix/constructor位置必须恢复正确grouping，escaped operators保持诊断。

Async/generator/async-generator普通函数采用FormalParameters：sloppy且simple时允许canonical重复，strict或non-simple时拒绝。Methods/arrows仍采用UniqueFormalParameters并始终拒绝重复；actual use-strict与non-simple参数限制沿用函数合同。P2-07.01按固定ECMA-262条款修正此前一律unique的错误，旧测量期和证据保留，当前规则见JS_EARLY_ERRORS.md。Await/yield expression不能出现在相应函数或arrow的formal parameter initialization/computed grammar中；普通parenthesized cover成为arrow时补验default/computed islands，跳过nested函数/arrow边界。Binding role与expression许可分别判断。

Return/new.target/loop/switch/label、strict和所有scratch/checkpoints继续使用既有独立frames。普通nested function重置Await/Yield，arrow header继承outer许可、body按自身async重置Yield；new.target仍为lexical继承。完整HomeObject/super、class/module/export与for-await/using联调按后续必需子项执行。

## AST、打印和验收

追加稳定AwaitExpression65 / YieldExpression66与schema11，保留1–64 IDs和HotNode16 / Span8 / shared extras。Yield保存explicit nullable argument与delegate Bool，builder/validator在写入前拒绝不一致payload。Printer采用assignment/unary绑定力、恢复必要括号和yield空argument边界，保留comment/newline义务和两种parens模式的语义。

验收包括真实native before/after、三goals/retention/parens/合法非法矩阵、name/parameter/body许可与nested ordinary/async/generator/arrow交叉、NoIn/newline/exponent/grouping、canonical duplicate/strict/UTF8、recovery/预算/old owning snapshots、既有固定/生成回归、全部native debug/release、实际C ABI/temporary value/arrays，以及成功语料的raw时间/六PID内存/测量指纹。高尾部/batch分组/allocator/RC等继续P8-01；不得据本项宣称全语言或跨系统验收完成。

## Name、header 与 body 的独立许可

| 函数形式 | Declaration name | Expression name | Parameters / body |
| --- | --- | --- | --- |
| ordinary function | caller Yield/Await | Yield=false、Await=false | Yield=false、Await=false |
| async function | caller Yield/Await | Yield=false、Await=true | Yield=false、Await=true |
| generator | caller Yield/Await | Yield=true、Await=false | Yield=true、Await=false |
| async generator | caller Yield/Await | Yield=true、Await=true | Yield=true、Await=true |

Module 的 await binding/reference 限制和 strict 的 yield 保留规则另外执行，不能由上表关闭。Parameters 中启用对应 expression grammar 是为了完整解析并给出 AwaitInParameters1043 / YieldInParameters1044；这些表达式仍是错误。Header 的 default/computed grammar 会恢复 +In，Yield operand 则继承自己的 AssignmentExpression In。Arrow header 继承 caller Yield/Await，async arrow 加上 Await；body 按自身 async 重置 Await，并将 Yield 置 false。

例如 Script 允许 `function* yield(){yield 1;}`，名字按 outer Yield=false 读取；同一环境中的 `const f=function* yield(){}` 拒绝，自身 expression name 的 Yield=true。`async function f(){const g=(a=await x)=>a;}` 会在 cover 转为 arrow 时补验默认值，`const g=(a=async()=>await x)=>a;` 则保留 nested async arrow 的自身 body 许可。

## 存储和源码

| Kind / stable ID | Hot payload p0 / p1 / p2 | Semantic fields / children |
| --- | --- | --- |
| AwaitExpression65 | argument / 0 / 0 | required NodeId；一个 child |
| YieldExpression66 | argument 或 NULL_NODE / delegate 0或1 / 0 | NodeId? / Bool；零或一个 child |

ASYNC / GENERATOR 继续保存在 function flags，函数和箭头保持八 word shared extras。新节点不增加 cold extras record；span 仍为 byte-based 半开区间，nullable child 与 NodeId0 不混用。Builder 在写入前检查引用/flags/span/capacity 和 delegate 必需 argument，validate 拒绝 reserved words、invalid delegate/nullability 和 postorder edges。稳定 kind IDs 通过 NodeKind.id 读取，不能依赖编译器自身 enum tags。

- `src/ast/suspension_builder.mbt`、schema/tree/expression_fields：构造、projection、traversal、结构校验与稳定 IDs。
- `src/parser/suspension.mbt`：Await unary、Yield assignment/nullable/delegate、newline、NoIn 与参数诊断。
- `src/parser/functions.mbt`、statements/expressions/arrows：async prefix、star、own/caller frame、duplicates 与 Annex B 边界。
- `src/parser/parameter_expressions.mbt`、parenthesized_cover：转箭头后的 bounded subtree walk，按 nested function/arrow 边界停止，共用现有 scratch。
- `src/codegen/suspension.mbt`、printer/for_headers：绑定力、裸 yield、new/postfix/power 和 NoIn 分组。
- `src/bench/frontend/suspension_corpus.mbt`：成功 Module corpus，每组483 nodes、21 Yield（1 bare /5 delegate）、19 Await、7 async functions、8 generators、3 async arrows及64参数dense header。
- `examples/async-generators.js` 与 AST/parser/printer 的公开 `.mbt.md` 例子：真实 native parse/print 和公共 API 使用。

## 可重复验收

`moon test --target native --deny-warn` / `moon test --target native --release --deny-warn` 验证全部项目；suspension_* tests 保留合法非法/三goals/两种parens/表策略、64个name-frame组合、32个NoIn组合、Unicode跨度/UTF16、strict/canonical重复、scanner/AST/parser rewind、120个恢复anchors、256层深度停止和有界字节变异。当前语料与原始命令输出分别写入 docs/evidence，完整计数由该次实际输出确认。

原生 benchmark 的 sizes1/16/128 为484/7,729/61,825 nodes、1,662/25,752/205,624 bytes。输入在采样前由 native frontend_main export，打印pretty/compact再parse验证固定点。`tools/run_primary_bench.mbtx ... suspension` 保存两轮6,000个raw samples；`tools/measure_primary_memory.mbtx ... suspension` 保存六个独立PID，source在baseline前载入；C和测量前后SHA256分别由现有audit/freeze/verify工具检查。不同成功语料、core与consume-release及OS counters按各自边界解释。

Pinned Yuku 的 `await-expression-in-non-async-arrow-function` 是 Script 负例：snapshot 与实际 native CLI 均拒绝，并在 promise 的bytes[39,46)给出semicolon诊断。Yuku丢弃错误statement，本实现保留恢复结构；该 negative diagnostic 单独核对，恢复 AST 仍归 P2-03.07/G2，不能算作第14个正例 AST pair。
