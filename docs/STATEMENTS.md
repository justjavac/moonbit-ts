# 原生 statement 框架与后续语法合同

P2-02.01 实施列表/ASI，.02 接入 declarations，.03 接入 if/loops，.04 接入 clauses/jumps，.05 接入 strict directives/Annex B 位置与 using 扩展合同。P2-03.01 的 AST schema 8 / 62 kinds 保持旧 IDs、16 B hot、8 B Span 和共享 extras，追加五种 pattern shapes；普通声明/catch 的基本 binding hook 已接入。完整 JS statement grammar 的实际状态以 PROGRESS.md 为准。

## 现有字段与顺序

| Kind / ID | 物理字段 | source-order children | 验证入口 |
| --- | --- | --- | --- |
| Program / 1 | body start/len，p2=0 | body 的输入顺序 | Builder.program、Tree.data/child_at |
| VariableDeclarator / 8 | binding / initializer 或 NULL_NODE / 0 | binding，存在时 initializer | P0 carry，P2-02.02 完整 declarations，P2-03 patterns |
| VariableStatement / 9 | declarations start/len / Var/Let/Const | declarators 的输入顺序 | P0 carry，P2-02.02 完整接受/拒绝矩阵 |
| ExpressionStatement / 10 | expression / 0 / 0 | expression | expression 完成后才调用 semicolon |
| Block / 11 | body start/len / 0 | body 的输入顺序 | 共用 statement_list，owner 消费 closing brace |
| FunctionDeclaration / 12 | extras 指向八-word record | name?、types、parameters、return type?、body | P0 carry，完整 functions/Annex B 归 P2-03/P2-02.05 |
| ReturnStatement / 13 | argument 或 NULL_NODE / 0 / 0 | 存在时 argument | no-LineTerminator / ASI；函数内或 CommonJs wrapper；完整 functions 归 P2-03 |
| EmptyStatement / 14 | 0 / 0 / 0 | 无 | 只有显式 semicolon 生成 |
| ErrorNode / 15 | 0 / 0 / 0，RECOVERED | 无 | missing 内容为空 span；实际多余 token 为消费范围 |
| IfStatement / 42 | condition / consequent / alternate? | condition、consequent、alternate? | nearest else；单条 body 限制 |
| WhileStatement / 43 | condition / body / 0 | condition、body | 必需条件括号；单条 body |
| DoWhileStatement / 44 | body / condition / 0 | body、condition | owner 消费 while；结束条件后允许同一行 insertion |
| ForStatement / 45 | extras 指向 initializer?/condition?/update?/body 四词 record | initializer?、condition?、update?、body | 两个必需 semicolons；init NoIn，其余 +In |
| ForInStatement / 46 | left / right / body | left、right、body | 单 declaration 或 simple target；right Expression |
| ForOfStatement / 47 | left / right / body；FOR_AWAIT=1024 | left、right、body | right AssignmentExpression；for-await 仍 UnsupportedSyntax |
| SwitchStatement / 48 | discriminant / cases start/len | discriminant、cases | ordered clauses；每个 child 为 SwitchCase |
| SwitchCase / 49 | condition? / consequent start/len | condition?、statements | default 为 None；clause 不能当 statement-list item |
| TryStatement / 50 | Block / CatchClause? / finalizer Block? | block、catch?、finally? | 正常至少一 clause；RECOVERED 允许 diagnosed missing clause |
| CatchClause / 51 | parameter? / Block / 0 | parameter?、body | optional catch binding；BindingIdentifier 或基本 array/object pattern；上下文/名称义务后续联调 |
| WithStatement / 52 | object / body / 0 | object、body | 基础 Statement；Module strict 拒绝 |
| ThrowStatement / 53 | argument / 0 / 0 | argument | 禁止换行；missing 为 ErrorNode |
| BreakStatement / 54 | label? / 0 / 0 | label? | no-LineTerminator；loop/switch/label target |
| ContinueStatement / 55 | label? / 0 / 0 | label? | no-LineTerminator；iteration target |
| LabeledStatement / 56 | label / body / 0 | label、body | Name 角色；活动 label 不重复 |
| DebuggerStatement / 57 | 0 / 0 / 0 | 无 | 共用 semicolon/ASI |

NodeId 与范围仍是 source-local；节点按 postorder 构造，列表保持传入顺序而不另建 child arrays。Builder.statement_list 验证 child/kind、容量和生命周期后写共享 extras，invalid input 不写任何前缀。NodeKind.is_statement_list_item 是结构分类，包括 declarations/recovery，不替代语法或 scope 检查。通用 Builder.list 和 Program/block 的已有 schema-fragment 构造合同保留，完整 builder/walk 校验由 P4 按字段职责扩展。

## Parser 与恢复边界

Context.statement_list 返回内联 StatementList（body range、end），用同一 scratch 保存 nested statements/expressions，完成后恢复调用者的长度。Block mode 在当前 `}`/EOF 前退出；Program mode 的额外 `}` 报 UnexpectedToken，消费一次并保存 ErrorNode，然后继续解析后续 source。各轮必须消费 token 或退出，work/node/depth 失败仍返回 owning bounded result。

Context.statement 的 declarations 参数区分 StatementListItem 与基础 Statement：var 是 Statement，let/const 在单条位置产生错误，block 内允许 list declarations。P2-02.05 的 annex_function 参数只在 sloppy if/else 分支允许普通 function declarations；label 的同类位置也按 strict 检查。Loop/with 基础 Statement 仍拒绝 function declarations。完整 async/generator/Annex B 在 P2-03 联调；contextual let 歧义由 P2-02.02 处理。

P2-02.02 的普通 declarations 已接入：BindingIdentifier 保持 raw byte span 和 Binding 角色，Module 拒绝 strict/await 保留名称与 eval/arguments（含 escape spelling），let/const 禁止 binding 名为 let。Initializer 使用 AssignmentExpression，逗号留给 declaration list。MissingInitializer/InvalidBindingIdentifier 为追加的稳定 diagnostics 1031/1030，schema 12 不改已有 IDs。Keyword let 的一次 cached lookahead 区分 declarations 与 sloppy IdentifierReference，跨换行同样适用，escape keyword 不代替 literal declaration keyword。

For-head 入口令 initializer 的外层为 NoIn，不消费 semicolon，返回 scalar declaration facts；P2-02.03 的 loop owner 检查 classic for 的 const initializer、for-in/of 的单 declarator 与 initializer 限制，追加 InvalidForHead 1032（diagnostics schema 13）。Conditional consequent、parentheses、arguments、array/object 等语法岛按 expression 合同恢复 +In。In 的 RHS 是 Expression，of 的 RHS 是 AssignmentExpression，classic for condition/update 为 +In。Literal let/async 的 Of lookahead 与 escape/grouped spelling 分开判断。Sloppy Script/CommonJs 允许 legacy `for(var x=0 in obj)`，Module/directive strict 拒绝。P2-03.01 支持普通 declaration/catch patterns 和 classic-for 的解构赋值 expression；declaration/in/of heads 的完整 patterns 与 for-await 仍归 P2-03.06。

If 的 else 绑定最近 if；while/for bodies 和 if branches 共用基础 Statement。缺失 body 在 EOF、closing brace 或 else 前留下空-span ErrorNode，让 owner 继续消费。Do 的 body 本身可为 while statement，完整 body 之后才消费 do 的结尾 while。For 的缺省三项用 NULL_NODE 表示，NodeId 0 仍可是真实 child；observer 单独读取三个 nullable slots 的 presence mask，避免同 edges 但不同 clause 的树具有相同语法校验和。

Printer 统一检查 statement prefix；省略 parentheses 时，为未转义 `let [` 恢复必要分组，同时保留现有 object/postfix/optional-chain 的打印边界。Classic for initializer 按 NoIn 恢复必要括号，for-of 的 literal let prefix/bare async 恢复分组；builder 构造的 dangling else 沿 statement tail 检测并用 block 保持绑定。Script/CommonJs let reference 可以继续赋值、member/call/sequence/tagged template；Module 仍按 strict goal 拒绝不合法的 IdentifierReference。

Switch consequent 的 statement-list 在 case/default/closing brace 前结束，保留 input order，default 可位于任意 case 之间但不能重复。Try/catch/finally 使用必需 Block 入口，缺失 block 不吞跟随 clause keyword，而保存 RECOVERED 空 block；正常 try 至少有一个 handler/finalizer。Catch parameter 共用 BindingIdentifier/基本 array/object pattern hook，strict 名称限制继承 source goal；完整上下文/局部名字与作用域冲突由后续工作包接入。

Labels 使用 source-backed、内联 LabelFrame；连续 chain 先收集，再按最终 body 是否为 while/do/for 分类。Unlabelled break 要求 loop 或 switch，continue 要求 loop；labelled break 可以结束普通 labeled block，labelled continue 只允许 iteration label。比较 raw names 的字节，escape 候选按需 canonical decode，不做 NFC/NFKC；Label 与 jump 的 Identifier 角色为 Name。重复活动 label 拒绝，同一 spelling 可以在退出 label 后或另一个函数内重新使用。函数入口保存并隔离 loop/switch/label_base，出口恢复，外层 target 不穿越函数。

Throw、break、continue、return 的 LineTerminator 来自 token flags，覆盖全部行终止符和注释换行。Throw 换行总是错误，保留后续 statement；其余三者在换行前结束，不把后面的 identifier 当 argument/label。当前 return 允许函数体和 CommonJs wrapper，完整 function/arrow/strict 参数合同由 P2-03/P2-07 联调。With 仅在当前非 strict source goal 接受；Script/CommonJs 的 directive strict 在 P2-02.05 接入。

Diagnostics schema 14 追加 InvalidJumpTarget 1033、DuplicateLabel 1034、LineTerminatorAfterThrow 1035、DuplicateDefault 1036、StrictWith 1037、InvalidTry 1038，旧 IDs 保留。Label lookahead、名称比较、grammar advance 和 depth 都计入单调预算；正常及非终止恢复会恢复 scratch/quasi/label/loop/switch/function checkpoints，终止预算丢弃未发布 Context。Printer 保留 clauses、optional fields、escaped label raw bytes 与 comments，with/label tails 参与 dangling else；RECOVERED statements 明确拒绝打印。

Semicolon production 先等待 expression/return/declaration 完成，再接受显式 `;` 或当前 EOF/`}`/LineTerminator 的 insertion。显式符号延长 span，insertion 保留 production end；不会插入 EmptyStatement，也不会代替 for-head 中必需的 semicolons。缺失同一行 semicolon 诊断在当前 token 上，不消费下一 statement。Block 缺失 `}` 时，在 EOF 诊断并让恢复 block span 覆盖全部已扫描字节，包括尾部 comments/whitespace。

所有 source spans 是 half-open byte coordinates。LineTerminator 通过 lexer flags 判定，包括 block/line comments 的换行；不靠扫描整份 String。`a\n(b)`、`a\n[b]`、`a\n+b`、`a\n/r/g` 继续同一 expression；`a\n++b` 拆成两条 statements。Printer 继续输出必要的显式 semicolons，pretty/compact 重新解析保持结构和 fixed point。

## 必需后续实现

P2-02.05 的 root/function prologue 识别 exact raw use-strict，并把此前所有 legacy string spans 暂存在 shared scratch，strict 激活时补查。简单函数 header 名称/参数使用 source-backed Token scratch；严格名称与 canonical duplicate params 在 body 后验证，退出函数恢复外层 strict/targets/scratch。普通 block、grouped/escaped/extended/非 prologue 文字不激活。Schema 7 的 DIRECTIVE=2048 / USE_STRICT_DIRECTIVE=4096 保存 membership，printer 恢复可能误变成 directive 的必要分组。Diagnostics schema 15 追加 DuplicateParameter 1039；既有 literals/bindings/targets/delete/with/labels/Annex B for-init 均使用实际 strict frame。[using 合同](RESOURCE_MANAGEMENT.md) 默认关闭，完整 extension grammar 归 P2-03.06。

| 子项 | production 与验收 |
| --- | --- |
| P2-02.02 | var/let/const、initializer/comma/NoIn/binding roles、let 歧义、lexical positions；pattern hooks 交 P2-03 |
| P2-02.03 | if/while/do/for/for-in/for-of、必需 delimiters、single bodies、NoIn 和局部 target；最终 destructuring/for-await 交 P2-03 |
| P2-02.04 | switch/case、try/catch/finally、with、throw/debugger、labels/break/continue/return、newline/target/clause order |
| P2-02.05 | directive raw/escape、retroactive strict obligations、Annex B、using 扩展的显式版本合同 |
| P2-02.06 | 完整登记 statement oracle、source-order/span/ASI/NoIn、recovery 与 native 性能 |
| P2-03/P2-07/P2-08 | functions/parameters/patterns/class/source goals 联调、全 grammar fuzz/预算和 G2 |

固定 tests、真实 native corpus、C ABI 和进程证据按 P2-02 子项封存。Windows 单机结果不替代 Linux/macOS 或 P8 的性能/生命周期验收。

[P2-02.06 statement testing](STATEMENT_TESTING.md) 记录 12 固定 pairs、19,008 次独立 generated fields/spans/roles/tables 检查、9,504 次打印往返，以及 768 固定 recovery/3,174 terminal budgets/6,048 raw mutation 组合。综合成功 Script 语料覆盖五家 statements、真实 UTF-8 bindings、strict/sloppy headers/With/Annex B；全量 native/C/性能的最终状态仍以 PROGRESS 与原始报告为准。
