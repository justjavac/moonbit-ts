# 原生普通表达式能力与 P2 联调矩阵

当前基线：AST schema20 / 81 kinds、50个共享operator positions、diagnostics schema27。纯MoonBit native；ordinary expressions/statements、完整heads/patterns/functions/arrows、async/generator/await/yield、对象methods/HomeObject、显式Tc39V1 resources、完整class/module与所有regexp literal已接入。单项验收以PROGRESS为准，局部义务/恢复/预算与完整JS门禁继续P2-07/G2。

P2-03.05 修正 computed PropertyName 的 AssignmentExpression 边界：裸 `[a,b]` 拒绝，`[(a,b)]` 接受并由 printer 恢复必要分组。旧 assignment/combined-expression corpus v1 曾包含裸 computed comma；历史 P2-01.08/.10 原始 bytes、时间和指纹保留，但其“成功 JS 语料”表述存在这一已发现的限制，不能据此推断完整 grammar 正确或与当前结果做速度比。当前 generator 改为 v2，preserve_parens=true 每组分别297/744 nodes；历史 fixture 与读取历史数据的摘要入口不重写。

## 当前实现与验收入口

| 能力 | 实际源码 | 固定/生成 native 证据 | 后续联调 |
| --- | --- | --- | --- |
| IdentifierReference / IdentifierName、Unicode/escaped names | parser/context.mbt、operators.mbt、members.mbt；lexer identifier APIs | identifier_test、literals_test、members_test；角色与 raw/decoded/source view | 完整 strict/await/yield/binding contexts：P2-03/P2-07 |
| Number/BigInt/String/Boolean/null/this | parser/literals.mbt、expressions.mbt | number/string/literals/regexp_primary tests；legacy flags、UTF-16/surrogates、raw bytes | strict-directive 与参数义务：P2-02/P2-03/P2-07 |
| 22 binary + 3 logical positions | parser/expressions.mbt、operators.mbt | 625 ordered infix pairs / 两种 parens；precedence、power 右结合、nullish 混用 | 完整函数/class primary：G2 |
| 7 unary + 2 update positions | parser/operators.mbt | prefix/postfix、newline、simple target、strict delete/private-delete；word/+/- token 边界 | super/private scope：P2-04/P4 |
| Function/Arrow expressions、async/generator/async generator | parser/functions.mbt、arrows.mbt、parenthesized_cover.mbt | named/anonymous、complex/default/rest、outer/own name frames、strict/duplicate、单次 cover 和同步回滚 | methods/HomeObject、完整 for-head 与整体 oracle：P2-03.05～.07 |
| AwaitExpression / YieldExpression / yield* | parser/suspension.mbt、parameter_expressions.mbt；codegen/suspension.mbt | unary/assignment 绑定力、NoIn/换行、nullable/delegate、参数 islands 和嵌套边界；suspension_* tests | for-await/using/class/module contexts：P2-03.06/P2-04/P2-05/G2 |
| 16 assignment positions | parser/expressions.mbt、operators.mbt | 1,024 ordered AST checks、2,560 mixed round trips、1,792 target/576 strict-target checks | destructuring/cover：P2-03.01 |
| Conditional/Sequence | parser/conditional_sequence.mbt | 固定 shape、comma roles、right association、2,048 项 flat sequence；integrated_expressions tests | for-header / patterns / arrows：P2-02/P2-03 |
| Parentheses / preserve_parens | parser/expressions.mbt | 两种模式的 facts、272 fixed/192 source-goal/24,576 raw option comparisons | 完整 contexts 与推测：P2-03/P2-07 |
| . / [] / reserved/private names | parser/members.mbt | 85 IdentifierName/key positions、private/raw/role；2,160 postfix AST/round trips | private names 的 class/scope 合法性：P2-04/P4 |
| Call/spread/new | parser/arguments.mbt、new_meta.mbt、members.mbt | precedence、空/尾逗号/spread、nested new、syntax bits、constructor grouping | function/class/super contexts：P2-03/P2-04/G2 |
| Optional chain | parser/members.mbt | 连续段只包一个 ChainExpression；grouped chain 新边界；invalid targets/new/tag | 完整 contexts：G2 |
| Array/object literals | parser/arrays.mbt、objects.mbt、object_keys.mbt | 378 AST/round trips、holes/trailing/spread、key/value 角色、64 proto pairs | methods/accessors、cover/pattern：P2-03.01/.05 |
| Template/tagged template | parser/templates.mbt | 216 raw/tag AST/round trips、TV/TRV、undefined TV、nested object/regexp/tail trace | 后续 function/class primary：G2 |
| 完整RegExp literal / Legacy/u/v | parser/regexp.mbt + lexer goals + regexp validator | 106902完整literal/39302精确诊断、19968变异、共享work/depth、RECOVERED、原因ID/旧generation、原始Yuku全源、native C/时间/释放 | 所有literal已验收；全JS义务与整体恢复/预算继续P2-07/G2 |
| Dynamic import/import.meta/new.target 框架 | parser/new_meta.mbt | 1/2 non-spread args、source/options、精确 raw keywords、当前 Module/function/CommonJs 边界 | 完整 source/function/arrow/class/proposal contexts：P2-03/P2-04/P2-05 |
| NoIn | expression(minimum, allow_in) 内部入口 | 60 checks：outer stop、consequent +In、alternate ?In、括号/list/template 的 +In | 实际 for/for-in/for-of heads：P2-02 |
| Recovery/limits/owning snapshots | parser/context.mbt、members.mbt、parse.mbt | missing/unknown/delimiter、exact node/depth/work、scratch sentinel、16 aborted revisions；4,000 limits samples | 全 grammar / speculative/extras/session lifecycle：P2-07/P8 |
| Native printer | codegen/printer.mbt 及 expression helpers | 固定点、全部 edges/flags/operators/raw、pretty/compact、constructor/chain/object/comma、output/depth failure | 完整 JS/TS/JSX printer/maps：P4 |

Source-order、half-open byte spans、typed payload、raw/owning views、builder freeze 和 16 B hot / 8 B span / 48 B transient projection 由 AST/package tests 与真实 native C 验收。保存不含 per-node String 的 AST 表示；public TV/TRV/canonical value APIs 按需读取。

## P2-01.10 的独立参考与组合验收

third_party/yuku_parser/manifest.json 锁定 Yuku commit f215d1f25322751162ec46219dfde5c7314396c4 的 14 对 ASCII Git blobs/AST snapshots 和 MIT notice。src/internal/exprcheck 对当前范围内的 13 对（101 个实际 nodes）逐字段/type/span/list 核对；unknown/missing fields 必须失败，不能静默删字段。26 次 native pretty/compact round trips 另外核对节点数与固定点。

适配边界只包括：Yuku TemplateElement 的 start/end 是内容范围，对照 MoonBit 的 raw span，同时读取精确 UTF-16 TV/TRV；Yuku CommonJs wrapper 的 program.sourceType 为 script，MoonBit ParseResult 仍保留 CommonJs。ASCII 源使 upstream UTF-16 与本实现 byte coordinates 数值相同，不用于宣称 Unicode 坐标自动等价。其它节点直接对照，无未解释的字段或范围差异。

组合用例同时检查 conditional/sequence/assignment/template/array/object、constructor/logical/nullish/update/regexp 与 optional-chain 边界；语义比较保留每个 AST edge、flag、operator 和 raw leaf。普通 native 成功基准合并六份已验证的 syntax-family sources，每 bundle 743 nodes，source 在计时前生成；实际 options/observer/释放和 C/OS memory 由该任务原始 evidence 记录。

## G2 必需关闭事项

这些是依赖顺序中的必需工作，P2-01 完成不会把它们自动标为 DONE。

| 联调 | 负责工作包 | 当前证据/完成条件 |
| --- | --- | --- |
| FunctionExpression、ArrowFunctionExpression、async/generator/await/yield、cover parameters | P2-03.01～.04/.07 / P2-08.01 | grammar 与参数/context 核心已接入；locked non-async-arrow fixture 的 Script 拒绝/diagnostic span 已实际核对，Yuku 丢弃错误 statement 的恢复 AST 与本实现保留策略继续 .07/G2 验收；保持13个正例 AST pairs与1个负例诊断分别计数 |
| Object methods/get/set/async/generator 与 HomeObject/super | P2-03.05 / P2-08.01 | property forms、unique parameters/arity、super property/call、computed caller frame 与 lexical arrow 已接入；object_method_* 测试和 OBJECT_METHODS 合同记录实际验收，class derived-call 继续 P2-04.03 |
| Binding/destructuring/default/rest/assignment patterns | P2-03.01/.06 / P2-08.01 | simple assignment targets 不能关闭合法 destructuring patterns 的验收 |
| ClassExpression、private declarations/reference rules、super、static/field contexts | P2-04 / P4 / P2-08.01 | Headers/fields/methods/constructors已验收，static blocks与canonical private局部规则已接入；最新native验收见PROGRESS，综合class与P4引用/绑定继续必需子项 |
| Module goals、dynamic/meta imports、proposal switches 跨 context | P2-05 / P2-08.01 | Script/Module/CommonJs/function/arrow/class 按规则分别接受/拒绝 |
| RegExp pattern atoms/captures/names/u/v/Unicode properties | P2-06 / P2-08.01 | lexical rescan/flags 与 pattern validator 接入均必需 |
| Statements/ASI/directives/NoIn for heads、strict parameter/context obligations | P2-02/P2-03/P2-07 | P0 简单声明/block/function/return 仅为当前承载入口，完整 statements 单独验收 |
| Full JS grammar fuzz/coverage、预算/事务/生命周期、native metrics | P2-07/P2-08 / P8 | 当前 subset 和原生单机 evidence 不能替代 G2/G8；Linux/macOS 尚未验收 |

完整功能范围保持 PLAN / IMPLEMENTATION 定义；不以 ordinary expression 子集缩小 P0～P8 goal。
