# 对象方法、访问器与 HomeObject 合同

P2-03.05 合同，基线 4c48cf3；纯 MoonBit native。复用 P2-03.01–.04 的 pattern、formal parameters、FunctionExpression、strict 校验、单次 cover 与同步事务。实际验收状态、命令与性能证据见 PROGRESS 对应任务记录。

## 语法范围

支持普通、async、generator、async generator 对象方法及 get/set 访问器，键可为 IdentifierName、字符串、数字/BigInt 或 computed expression。`async()`、`get()`、`set()` 是普通方法名；async/star 后的 get/set 是键。Async 前缀与后续键/star 之间禁止 LineTerminator，含注释内换行；get/set 前缀没有该限制。转义前缀不能代替语法关键字，但转义键保持 IdentifierName 许可。

普通方法与访问器使用 UniqueFormalParameters，始终拒绝 canonical duplicate BoundNames。Getter 必须没有参数；setter 必须恰好有一个非 rest 参数，允许单个 default 或 destructuring parameter。实际 use-strict 与 non-simple 参数、strict 名称以及 Await/Yield 参数初始化义务继续共用函数合同。对象方法本身不自动启用 strict。

Computed key 使用 caller 的 Yield/Await、new.target、super 许可；方法参数/body 使用自身 async/generator 许可，new.target=true、super property=true、super call=false。普通嵌套函数清除两种 super 许可，箭头按词法继承。方法退出与 parser rewind 恢复所有许可，arrow rejection key 包括它们。循环、switch、labels、return 和各 scratch frontier 沿用现有独立 frame。

Computed PropertyName 使用 AssignmentExpression；逗号表达式须写成 `[(a,b)]`。本项修正旧 `[a,b]` 过度接受，并把当前 assignment/combined-expression generators 改为 v2。历史 P2-01.08/.10 v1 bytes/报告保留，其成功语料声明的此项限制记录在 EXPRESSION_CAPABILITIES，不与新成功语料做速度比。

`super` 只能直接跟 `.name`、`[expression]` 或参数列表，后者还要求独立 call 许可。拒绝 bare/grouped bare super、direct optional super、super private property、new super()、new super 以及对象方法中的 super()。允许 `new super.name()`、`super.name?.()`、`super[name]`，成员结果遵守既有赋值/update/delete/chain 规则。Derived class 的 call 许可由 P2-04.03 接入；本项不提前实现 class。

对象 pattern 继续拒绝 method/get/set；computed 与 default expression 中嵌套的合法对象方法保持 expression 角色。Method/accessor 名为 __proto__ 不计 prototype setter，只有普通 noncomputed colon property 沿用重复 setter 检查。

## AST 与打印

复用现有 schema11/66 kinds：ObjectProperty34、FunctionExpression63、SuperExpression22。普通方法为 Init/method=true，访问器为 Get/Set/method=false，均 shorthand=false；value 为匿名 FunctionExpression，ASYNC/GENERATOR 使用现有 flags 和八 word shared record。Property span 从 prefix/key 起，function value span 从参数左括号起；键/参数/body child 顺序与 byte-based 半开 span 可独立验证。

Printer 根据 property kind/method 写 prefix、key、参数/body；共享函数 header/body 输出，不打印 function 关键字。保留 pretty/compact、必要分组、注释与 token 分隔，`super` 使用现有 member/call/new 输出。新增诊断若必要则追加稳定 ID，并同步 schema 与测试；不更改旧 ID 或历史证据。

## 验收与性能

先记录实际 native CLI before/after。合法非法矩阵覆盖三 source goals、两种 parens、token/comment 保留策略；核对 prefixes/newline/escaped words、所有 property forms、arity、strict/canonical duplicates、computed/parameter/body 许可、ordinary function 与 lexical arrows、super member/call/new/private/chain，以及 pattern 拒绝。

核对真实 AST flags/nullability/child order/UTF-8 spans 与 UTF-16 显示、pretty/compact round trips、错误后锚点、frame/scratch/checkpoint/cache、深度/节点/工作预算和 owning 生命周期。复验既有固定 expression/statement 与 generated oracle。全部 native debug/release、生成 mbti、实际 C ABI/关键完整定义、成功 source corpus 的原始时间/独立 PID 内存与测量前后文件指纹均需记录才标 DONE。

HotNode/Span/NodeData 不增加存储列；super 许可只增加 scalar frame 字段。普通 function/method 共用参数与 body validation，避免复制上下文、AST 或临时 child 数组。测量当前 C 的 GrammarFrame/ParserState/ParserCheckpoint 尺寸，不能沿用旧尺寸。真实 allocation/RC、tails、batch 分组和 OS retained/after-release counters 保留 P8-01；本项完成不代表完整 JS/TS 或跨系统验收。

规范依据：<https://tc39.es/ecma262/#sec-method-definitions>、<https://tc39.es/ecma262/#sec-super-keyword>；参考实现是已固定的 Yuku `syntax/object.zig`、`syntax/functions.zig` 的 checkAccessorArity 和 `syntax/expressions.zig` 的 super/new 规则。实际验收文件在完成时追加。
