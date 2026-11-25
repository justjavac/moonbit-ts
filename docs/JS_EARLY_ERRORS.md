# JS parser 局部 early errors 合同

P2-07.01 DONE，基线730b552；规则来源为固定ECMA-262第16版和Unicode17。原文、SHA及五个完整条款见docs/evidence/p2-07-01-rules-first.json；832双模式/2589完整规范-VM-native/144存储/6ABI-8C/36000raw-6PID-738SHA独立验收见P2-07.01证据，不以VM单次接受结果改变规范。恢复/预算整体联调及全JS门禁继续P2-07.02～P2-08。

## 角色与上下文

BindingIdentifier、IdentifierReference、LabelIdentifier与IdentifierName分别判断。Member/key/imported/reexported名称允许IdentifierName关键字；shorthand引用仍是IdentifierReference。Binding/assignment严格代码拒绝canonical eval/arguments；严格保留字和Await/Yield按对应角色和frame判断。Unicode escapes取StringValue，不使用raw spelling代替canonical名字。

Module自动strict；Script/CommonJs只有实际directive prologue的精确无转义use-strict启用。Grouped、escaped、extended、非prologue字符串及普通block不启用。函数/class退出恢复caller，Await/Yield declaration-name使用caller、function-expression-name使用自身许可；arrow header继承caller、body按自身async重新设置。Class code为strict，fields/static block的arguments和suspension限制仍由独立frame负责。

## FormalParameters与UniqueFormalParameters

ECMA-262 15.2.1、15.5.1、15.6.1、15.8.1中的普通/async/generator/async-generator declaration/expression均使用FormalParameters，strict时应用UniqueFormalParameters规则。非strict且simple的列表允许canonical重复参数；non-simple列表的重复仍禁止。Methods和arrows的语法直接使用UniqueFormalParameters，所有模式禁止重复。Class code严格，constructor/method不获得sloppy例外。

这修正了P2-03.04实现将async/generator一律视为unique的错误；既有原始证据保留，当前功能与后续G2验收必须使用正确规则。实际use-strict和non-simple组合仍错误；参数default/computed expression中的Await/Yield以及nested boundaries保持既有合同。

| 输入 | Sloppy Script/CommonJs | Module或显式strict |
| --- | --- | --- |
| function / async function / function* / async function* f(a,a){} | 允许 | 拒绝 |
| function* f(a,\u0061){} | 允许，两者StringValue相同 | 拒绝 |
| function* f([a],a){} | 拒绝，non-simple | 拒绝 |
| function* f(a,a){'use strict';} | 拒绝 | 拒绝 |
| (a,a)=>0 / async(a,a)=>0 / object method(a,a) | 拒绝 | 拒绝 |

## 诊断、预算与原生验证

局部诊断保留既有Code/params和半开byte Span；正确名字角色不因同一raw token在其他位置受限而被误拒绝。规则只检查当前生产式能够确认的事实，跨声明作用域、hoisting、参数与函数body lexical declarations冲突、引用解析归P4。恢复/缺失节点和诊断顺序整体合同在P2-07.02，全面预算与生命周期在.03。

重复查找沿用source-backed token、canonical bytes、可复用scalar slots和monotonic work；sloppy simple函数不建立无须使用的duplicate table。完整解析/消费/释放与严格名字/多目标/collector/Unicode/owning/前置回归均要实际native验证。

当前Node26默认lazy VM漏报36个转义strict参数错误；--no-lazy的compile-only VM消除此差异，未执行任何输入函数。所有VM版本和flags必须记录；剩余差异先核对固定条款再处理。旧default-lazy观察和一次外层/内层command路径冲突的失败均保留，不计为通过。
