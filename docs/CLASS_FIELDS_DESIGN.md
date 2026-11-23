# P2-04.02 字段与 initializer 设计草稿

2026-11-23，在P2-04.01冻结采样期间整理的历史设计草稿；.01已完成，.02已实施并正在实际native验收。当前合同见 [CLASS_FIELDS.md](CLASS_FIELDS.md)，实际状态见 [P2-04.02证据](evidence/P2-04.02.md)，本草稿不单独算grammar验收。

1. 追加PropertyDefinition70，schema14保留1～69 IDs。HotNode仍16B：p0 required key、p1 nullable initializer、p2 computed/static bits；ClassBody继续共享ordered member range。NodeData临时projection应保持48B，需以实际native C断言核对。Builder先检key/value/range/flags与postorder，拒绝未定义bit；源位置和语法限制交给parser。
2. Key使用IdentifierName/private/String/Numeric/BigInt或bracketed AssignmentExpression；computed key继承caller Await/Yield/new.target/super/parameter上下文并恢复+In。普通name是Name角色，computed key与initializer是Reference表达式；private保留原始UTF8/canonical escape事实，完整private环境绑定与引用仍归P4。
3. Static只作为未转义keyword精确lookahead后认定：`static;`/`static=…`是instance name，`static x`/`static #x`/`static [key]`是modifier；`static()`是方法名、`static {}`归static block后续项。Async/get/set/accessor字样的field与后续method/proposal语法必须分开，不能默默接受未实现modifier。
4. Initializer只读AssignmentExpression/+In，使用自己的grammar frame：Await/Yield=false、in_parameters=false、strict=true、new.target=true、super property=true、super call=false，隔离caller loop/label/switch许可。普通nested function重建自身frame，arrow继承initializer的lexical target/HomeObject。完成/diagnostic/work-stop恢复caller与临时frontiers，不增加每field的heap Context。
5. Semicolon显式延长field span；class closing brace或合法LineTerminator可ASI。Initializer先消费合法call/member/operator续接，不能在newline上过早切field；逗号不是class member分隔符，computed comma key必须分组。空initializer要保留诊断、有效Error child及后续member/statement锚点。
6. Arrow普通cover转参数时，新增class computed keys仍属于caller parameter islands，需要补查Await/Yield；field initializer和method/function body按自身边界检查。不能把整个ClassBody当作普通expression subtree一概递归。
7. 非computedconstructor字段、static prototype、private constructor、initializer中arguments/super-call等局部规则要登记并实现；完整duplicate private/accessor配对与跨作用域引用按.04/P4分工，不将property-name检查伪装为完整scope binder。Unsupported methods/static blocks仍保留实际源范围与诊断，待.03/.04接入。
8. Printer保留raw keys/private spelling、computed grouping、static与nullable value及comments，输出必要semicolon；recovery/builder非法payload显式失败。增补独立field结构/roles/spans、Script/Module/CommonJs、UTF8/UTF16、key/initializer交叉、strict/new.target/super、ASI/static歧义、事务/预算/旧snapshot与pretty/compact语义往返。

Yuku固定commit的完整输入应在实施时导入并保留原始byte/snapshot/license：class-field-await.js在Script中允许field initializer把await作为Identifier，包含外层async function；class-field-yield.js仍被class strict拒绝；class-field-await-allowed-positions.module.js的computed Await和nested async arrow必须分别接受。含export或完整method的源不能截取，应由其完整依赖联调验收。

本项最终还需真实before/after、native debug/release/旧oracle、完整C definitions/ABI、成功field语料6,000 raw samples与六memory PID、冻结指纹复验及机器审核；当前草稿未完成这些工作。
