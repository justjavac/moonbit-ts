# P2-06.07 RegExp literal 原生接入草案

状态：设计草案；P2-06.06正在最终验收，尚未修改parser或将.07计为IN_PROGRESS。当前入口、布局和资源行为由`src/parser/literals.mbt`、`context.mbt`、`parse.mbt`及`src/ast/expression_builder.mbt`核对。正式实施时按实际测试冻结合同。

## 输入和恢复

`Context::primary_token`继续在primary位置重解释Slash/SlashEquals；Scanner负责literal delimiter、完整flag spelling与源UTF-8。仅对已形成RegExpLiteral的token执行完整validator，其他Unknown/unterminated/invalid-flags路径保持已有词法诊断。反向读取最多八个flags得到mask和pattern的半开byte Span，保持与token collector相同的source/generation。

将同一SourceText和pattern Span直接传入regexp包；不调用会重新扫描整个body的`Token::regexp_parts`，不创建pattern String，不保存匹配IR。每个literal都验证完整Legacy/u/v规则，包括前向名字、同名alternative、Unicode17别名及v strings。

Valid发布原有16B hot/8B Span节点与mask，capture/depth只是验证事实。Invalid发布带RECOVERED的RegExpLiteral，保留raw body/mask/whole token span，产生原pattern诊断并继续到后面的suffix、statement与delimiter。现有printer已拒绝RECOVERED，因此错误pattern不会被作为有效输出发布。Source错误保持InvalidUtf8；无效pattern不映射为InvalidAst。AST kind/字段和builder结构验证责任保持现有合同。

## 共享预算

parser先从max_work扣除source.length，Context.steps单调收费token操作、metadata、重扫描与推测。validator的max_work使用当前`max_steps - steps`，max_depth使用当前`max_depth - depth`；校验返回后先以实际成功work收费，再处理Valid/Invalid/Limited。回滚保留已耗work与nonce，不保存新的可变regexp工作区或验证结果。

capture记录各自收费，literal入口可用剩余work作为max_captures的上界，避免让一个literal的捕获数量消耗AST节点配额。此选择须由边界测试证明捕获资源受总work约束，standalone仍保留调用者显式max_captures。所有限额在调用前保证非负。Limited转换为parser资源停止，发布已有owning空Program和结构诊断；工作停止不得继续提交一个尚未验证的literal。原子charge可能留下未能使用的少量预算，不能要求work恰好填满limit。

## 诊断合同

为pattern错误追加稳定的parser diagnostic身份，并保留可读取的RegExp原因参数；实施时选择无字符串分配的稳定整数映射，记录所有原因ID及消息。预算原因与源UTF-8仍使用各自类别；现有1013/1014等词法ID不改变。diagnostics schema递增，新增API由moon info生成并审查。

诊断span在完整source的pattern范围内，错误指向escape、quantifier、range、name、property或set片段。source/file/generation及旧diagnostic参数由ParseResult拥有。恢复后的diagnostics沿现有start/end/code稳定排序，推测回滚清理已弃参数引用；按token/comment collector开关逐项验证相同语言结果。

## 验收矩阵

| 责任 | 证据 |
| --- | --- |
| 所有literal调用完整validator | Legacy/u/v正负、前向capture、同名alternative、modifier、全部属性和v strings；body/flags/source/token逐项核对 |
| 词法与grammar边界 | 空constructor pattern与`//`comment分开；raw换行/未转义delimiter/未知flag/坏UTF8由独立literal规则判定，不把standalone语料机械包装为literal |
| grammar交叉路径 | return/arrow/async-call推测、function/default参数、array/object/class/computed keys、template substitutions、import expressions和for heads；后续division保持Div goal |
| 恢复与诊断 | 错pattern后继续语句/后缀；RECOVERED节点与有效Span；old generation、diagnostic view与源revision；无InvalidAst |
| 预算与事务 | work逐阈值、深度组合、captures上界、node limit、恶意嵌套；checkpoint rewind重复真实work，诊断/collector/AST前沿恢复 |
| 独立oracle | 固定完整Yuku源及原snapshot；独立literal模型按词法规则生成期望，VM仅compile-only，规范/版本差异保留原因和失败原件 |
| Native性能 | standalone和完整parser分开，collector开关、core/完整消费释放/print/batch分别统计；固定实际C/EXE和所有输入；raw样本、不同PID与source在q后消费 |

完整native检查、接口、当前C、测量期SHA和独立review通过后才关闭.07及P2-06父项。随后进入P2-07的局部义务/恢复/资源整体联调，再验收G2。完整TS、checker、emit、project与跨系统仍按P3～P8推进。
