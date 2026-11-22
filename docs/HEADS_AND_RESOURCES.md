# 完整 heads、for-await 与资源声明实施合同

P2-03.06 DONE，源码基线0380ef5；本项 grammar/AST/printer、575 native debug/release tests、双 C ABI、6,000 时间样本、六个独立 memory PID 与202个 unchanged fingerprints 已验收，见[实际证据](evidence/P2-03.06.md)。沿用纯 MoonBit native、AST schema12/66 kinds、independent grammar frames、共享 scratch/名称 slots、单次 cover 和同步事务。固定扩展范围见 [RESOURCE_MANAGEMENT](RESOURCE_MANAGEMENT.md)；运行时释放转换由 P5-07 实施。

## Head grammar 与局部义务

普通 var/let/const、catch 和 for/in/of/await-of 共用既有 binding/assignment patterns。For declaration heads 允许完整 BindingPattern，表达式 for-in/of head 将合法未分组 array/object cover 转为 assignment pattern；不把 ordinary array/object 直接作为 simple target。Classic for 的 const/pattern 缺失 initializer 在 production 确定后报告；in/of 的单 binding、initializer 与 Annex B var-in 规则分别核对。Top-level catch default、rest 位置、parenthesized patterns 和非赋值目标继续拒绝。Declaration/catch 的局部 BoundNames 义务与 P4 的整个作用域冲突分开记录。

For-await 必须具备当前 Await 许可，只接受 of；顶层 Module 和 async function/arrow/method 支持，普通内层 function/arrow 不继承其 Await。Normal for-of 排除直接 async-of，for-await-of 允许 async IdentifierReference；直接 let 与分组/转义名的 lookahead 区别必须按规范核对。Loop/label/return/new.target/super、NoIn、function/arrow/parameter frames 在任何 head/body 退出与恢复后保持一致。

Annex B 仅放宽规定的 sloppy ordinary function declaration 和 simple var initializer-in-for-in；不能用于 async/generator function、lexical/resource declarations 或有初始化的 destructuring for-in head。完整 patterns/headers 与 if/label/loop/switch/catch 交叉在本项验收，class/module/export 仍由后续任务联调。

## Tc39V1 语法和开关

`ResourceManagement::Disabled` 默认保持现有 ordinary using 名称和显式能力诊断规则。完成全部本项 grammar 后，显式 Tc39V1 才进入真实 scanner/parser；不再以整体空 Program 代替启用请求。API/CLI/ParseResult 保存选择，JS 核心不会因扩展名或 Module 自动启用资源声明。

UsingDeclaration 必须使用未转义 using，且到 BindingIdentifier 之间无 LineTerminator；identifier-only BindingList 每项有 initializer。AwaitUsing 的 refined cover 保留普通 await expression，await/using/name 两处无 LineTerminator，且需要 +Await。禁止 BindingPattern、let BoundName 和 canonical duplicate names；继承严格/await/yield 保留名规则。Statement-list/合法 for-head 接受，单条 if/loop/with/label body 不放宽。

Script 顶层按 pinned spec 拒绝，但 Block、CaseBlock、ForStatement、ForInOfStatement、Function/Generator/Async bodies 是允许的生命周期区域。Module 顶层可接受；CommonJs 采用同步 wrapper 的 function-body 语义。此责任使用明确的语法 owner/frame，不能以递归 depth 猜测 root 与 block。

| 语法位置 | 预期规则 |
| --- | --- |
| classic for initializer | resource BindingList 带 initializer，NoIn 由所在 production 控制；名为 of 的 binding 带 initializer 可接受，using-of 排除只用于 for-of production |
| for-of / for-await-of declaration | 单个非 pattern binding，无 initializer；using-of 排除 lookahead |
| for-in resource declaration | 拒绝 |
| `for(using of xs)` | ordinary using IdentifierReference 作左侧 |
| `for(using of of xs)` | 不解释成 resource binding named of；按原始 lookahead 拒绝 |
| `for await(... await using value of xs)` | iteration async 与 resource async hint 独立 |
| export using / export await using | pinned export lookahead 禁止；在 P2-05 联调 |

规则来源为 pinned `spec.emu` 的 lines2631–2702、for grammar lines2956–2974 和 export lines4066–4069；正式实现时再核对 classic-for 与 supplemental await cover 的原始 production。基础 JS 保持已登记 ECMA-262 2025，不将该固定草案称为某个正式版本或泛化为最新 TS 行为。

## 存储、打印与成本

VariableKind 追加 Using4/AwaitUsing5，保留 Var1/Let2/Const3；VariableStatement/VariableDeclarator 继续用直接 IDs 与共享 extras。ForOf 的现有 FOR_AWAIT 表示 iteration，resource kind 表示 async hint。Schema/diagnostics 按实际变更追加版本/ID，不为单个 resource 或 header 新建 heap object。

名称校验复用 source Token 与 canonical digest/index slots；单个直接 binding 只保留内联首 Token，pattern 或第二个 declarator 才启用名称 buffer。Readonly resource option 放入 Context，cache key 加 bit16；statement-list owner 传入 resource_scope，Root Script 为 false、Block/CaseBlock 为 true、for-head 独立允许，因此 GrammarFrame44/ParserState116/ParserCheckpoint288 不增大。Header lookahead 使用 cached token 或有界 lexer checkpoint，计入 monotonic work，不复制 AST/Context/child arrays。

Printer 共享 declaration/for/pattern/function 核心，保留 using/await using 的空格、semicolon、raw names、必要 parens 与 comments。普通 using/let/async expression head 在 preserve_parens=false 后仍保持正确 lookahead；不能把分组后的名称误打印为 resource declaration。完整 emitter/disposal/helper/type protocol 不在本项假实现。

## 本项交付与验收

先做真实 native before probe，再实现 grammar/AST/printer/API/CLI，记录三 source goals、Disabled/Tc39V1、所有 retention/parens 与合法非法矩阵。逐项检查声明/catch/for heads 的 AST/flags/child order/byte spans、UTF-16、newline/escape/NoIn、canonical duplicates、loop/label/function/arrow/method 边界与恢复锚点。

确定性 mutation、资源/嵌套预算、同步 rewind 与 owning 旧 snapshot 必须保持结构有效。复验既有固定/生成 oracle、native debug/release、公开例子、生成接口与进度检查。新增成功 corpus 在实际 source/AST validation 后采集6,000 raw samples与六个独立 memory PID；freeze before/after、真实 C ABI/完整函数定义、tails/batch/retained counters一起记录。未完成 lowering、types、class/module联调和跨系统门禁继续留在其所属必需任务。
