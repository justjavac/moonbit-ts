# Native JS parser 实施合同

本文件落实JS parser的设计与生成合同。P2-01/P2-02/P2-03/P2-04已验收，root goals、static imports/exports及dynamic/meta/版本化扩展在P2-05.01～.04通过；P2-05.05正在接受完整模块综合验收。当前schema20/81kinds保留旧IDs、16B hot/8B Span与共享extras；diagnostics schema26。各语法合同见ARROWS、CLASSES、SOURCE_GOALS、IMPORTS、EXPORTS、MODULE_EXPRESSIONS与MODULE_TESTING；完整JS/regexp和后续P3～P8依IMPLEMENTATION的47个P2子项及PROGRESS继续，不将局部通过视为G2完成。

## 规则来源与语法归属

基线为 ECMA-262 2025 的 grammar 与局部 early errors，Unicode 数据固定 17.0.0。TS 6.0.3、JSX/TSX 在 P3 接入；using、decorators、source/defer 等新规范/扩展按固定版本与 feature 状态登记。Lexer 的 keyword 分类本身不启用扩展。

[资源管理合同](RESOURCE_MANAGEMENT.md) 固定 Tc39V1 草案快照/协议/SHA256；resource_management 默认 Disabled，显式 Tc39V1 当前返回明确 UnsupportedSyntax。Grammar/AST/printer 在 P2-03.06，class/module/export contexts 在 P2-04/P2-05/G2，释放/类型语义在 P5/P6/P7 验收。

P2-02.05 的 prologue 使用 scalar strict frame 与共享 legacy-span/parameter-token scratch：raw 精确无转义的 use-strict 激活；escaped/grouped/extended/非 prologue 文字不激活，普通 block 不引入 directive scope。Strict 后补查前置 legacy directive、简单函数 header 名称与 canonical duplicate params；退出函数恢复 caller frame。ExpressionStatement flags DIRECTIVE / USE_STRICT_DIRECTIVE 让 printer 在省略 parens 时保持相同的 directive 语义；Annex B 普通 if/label functions 只在 sloppy 接受。

| grammar | 初次实现 / 接入 | 完整联调 |
| --- | --- | --- |
| 普通 literals、unary/update/binary/logical、conditional/sequence/assignment、members/calls/new/chain、array/object/template | P2-01 | P2-08 |
| blocks/declarations/loops/conditionals/clauses/jumps、ASI、directives与 statement context | P2-02 | P2-03/P2-08 |
| binding/assignment patterns、functions/arrows/async/generator、object methods/accessors | P2-03 | P2-08 |
| class expression/declaration、fields/private/methods/static blocks、super contexts | P2-04 | P2-08 |
| Script/Module/CommonJs、imports/exports/attributes、dynamic import/meta | P2-05 | P2-08 |
| regexp pattern 的 legacy/u/v grammar、captures/backrefs/properties/UnicodeSets | P2-06 | 每个 regexp literal / P2-08 |
| recovery、context obligations与资源/推测预算 | P2-07 | P2-08 |

P2-01 的 primary 框架先接入普通 forms；P2-03.02 的普通 function expression 已进入共同框架，async/generator/arrow/class/method 分支继续按依赖实施。G2 要求全部分支与交叉 cases 验收，不能用阶段内的普通 primary 成绩代替完整语言能力。

## 单一操作符定义

schema/ast.operators.tsv 维护稳定 AST ID、变体名、TokenKind 名、位置、拼写、绑定力和 infix 右结合标记。verify_parser_contract.mbtx 独立检查所有非 TS / 非 dedicated-node lexical operator 位置均存在，并保留 ID 1～5。

| 位置 | 项数 | 合同 |
| --- | ---: | --- |
| binary | 22 | arithmetic、comparison、equality、bitwise、shift、in/instanceof；power 右结合 |
| logical | 3 | && / \|\| / ??；NodeData 区分短路表达式；未经分组的 nullish/logical 混用诊断 |
| assignment | 16 | =、全部 arithmetic/bitwise/shift/logical/nullish compounds；右结合与目标角色 |
| unary | 7 | + / - / ! / ~ / typeof / void / delete；+/- 独立于 binary，绑定力 15 |
| update | 2 | ++ / --、prefix/postfix、换行与 simple target，绑定力 16 |

Comma/conditional/member/call 属于各自 productions；await/yield 是 context nodes。TS as/satisfies 留 P3。生成器同时输出 AST metadata 与 token position adapters，parser 与 printer 使用相同绑定力尺度：sequence=1、assignment=2、conditional=3、logical=4/5、binary=6～14、unary=15、update=16、member/call=17。

P2-01.02 必须迁移 P0 的五个 operator/call/assignment 绑定力，保留原有 AST/spans 和 parse/print round trips。仅有 metadata 不自动开启尚未实施的 grammar。Printer 的 word operators 与 `+ +`、`- -`、`/ /` 等拼接边界另有测试，不能在 compact 输出形成另一 token。

## AST v2 字段与物理布局

沿用已有 16 B HotNode（kind_flags + p0/p1/p2）和 8 B cold Span；字段都为值/ID/范围/位，SourceText 拥有 raw UTF-8。下面是 P2-01.02 已落实的新增稳定 IDs，原 NodeKind 1～16 保留。每个公共 projection 由 ast 包拥有，根 facade 重导出，不通过 internal 类型补接口。

| ID / kind | 逻辑字段 | hot / extras 合同 | source-order children |
| --- | --- | --- | --- |
| 17 BooleanLiteral | value | p0 为 0/1，cold Span 保存 raw | 无 |
| 18 NullLiteral | 无 | 空 payload、raw cold Span | 无 |
| 19 BigIntLiteral | raw Span | p0/p1 | 无 |
| 20 RegExpLiteral | pattern Span、flags | p0/p1 为 body byte范围，p2 为 flags；cold Span 包含 delimiters/flags | 无 |
| 21 ThisExpression | 无 | 空 payload | 无 |
| 22 SuperExpression | 无 | 空 payload；grammar 限定 property/call位置 | 无 |
| 23 UnaryExpression | argument、Operator | p0/p1；operator只允许unary位置 | argument |
| 24 UpdateExpression | argument、Operator、prefix | p0/p1/p2，prefix 0/1 | argument |
| 25 LogicalExpression | left、right、Operator | p0/p1/p2，仅logical位置 | left、right |
| 26 ConditionalExpression | test、consequent、alternate | 三个NodeId | test、consequent、alternate |
| 27 SequenceExpression | expressions | IndexRange 两词 | 列表顺序 |
| 28 MemberExpression | object、property、computed、optional | 两个NodeId + 两个bits | object、property |
| 29 NewExpression | callee、arguments、has_arguments | NodeId + IndexRange；v4 flag 保存括号位 | callee、arguments |
| 30 ChainExpression | expression | 一个NodeId，保留连续chain边界 | expression |
| 31 ArrayExpression | elements | IndexRange | 列表顺序 |
| 32 ArrayHole | 无 | 显式孔洞节点，允许zero-width Span；列表不存null sentinel | 无 |
| 33 ObjectExpression | properties | IndexRange | 列表顺序 |
| 34 ObjectProperty | key、value、kind、method/shorthand/computed | 两个NodeId + packed bits；kind 为 init/get/set | key、value |
| 35 SpreadElement | argument | 一个NodeId | argument |
| 36 TemplateLiteral | quasis、expressions | p0 引用四词 extras记录；其余保留；quasis.len=expressions.len+1 | q0、e0、q1、e1…、qn |
| 37 TemplateElement | raw content Span、role、invalid_escape | p0/p1+packed role/bits；cold Span为完整lexical region | 无 |
| 38 TaggedTemplateExpression | tag、quasi | 两个NodeId；p2保留 | tag、quasi |
| 39 ImportExpression | source、options? | 两个ID，missing用NULL_NODE；p2为基线保留 | source、存在的options |
| 40 MetaProperty | meta、property | 两个IdentifierName节点 | meta、property |
| 41 PrivateIdentifier | raw Span | 两词raw范围包含#；canonical name按需去前缀 | 无 |

现有 AssignmentExpression 在 v2 增加 Operator projection，Builder::assignment 默认 Assign；两子节点顺序不变。BinaryExpression 只允许 binary 位置，LogicalExpression / UnaryExpression / UpdateExpression / assignment 分别验证所属位置。FunctionDeclaration 的八词复杂记录沿用 P0 布局，function/class/arrow 新 kinds 后续追加 ID，不重排已有身份。

常见 ranges/children 不复制数组，child_count/child_at按 schema 返回；complex payload 校验 reserved words、有效范围、required/optional children和 postorder。Parser 产生的每个 root都能 Tree::validate，缺失/恢复节点显式表示。Raw span 与 flags 的结构校验不代替整个 grammar：赋值目标、super与private作用域、property/parameter角色由对应阶段检查。

生成 C 验收继续分别核对 stored records 和 transient NodeData/Parsed。NodeData 的最大 function payload 使投影值占 48 B；它是临时值，HotNode 不增加。P2-01.02 保存 v2 接口、C ABI 和全部 kind 的构造/read/release、容量/独立进程内存证据；这些是 schema stress，完整 parser 性能归 P2-08。

P2-01.03 的 schema v3 增加 NumericLiteral 的 LEGACY_OCTAL_NUMBER / LEGACY_NON_OCTAL_NUMBER（16/32）与 StringLiteral 的 LEGACY_OCTAL_STRING_ESCAPE / LEGACY_NON_OCTAL_STRING_ESCAPE（64/128）。只允许在对应 kind 使用，lexer flags 显式翻译，Token 表关闭也保留后续 strict 义务。物理大小不增加。真实 native C 中的 consumed-token public rescan Some[Token] 仍有一个临时 heap box，已在该项证据登记，后续 parser 性能收敛用实际数据选择优化。

P2-01.05 的 schema v4 为现有 CallExpression / NewExpression 增加 typed bool，分别由 OPTIONAL_CALL=256 / NEW_WITH_ARGUMENTS=512 的 kind-specific flag 读取；原 IDs、p0/p1/p2 与子节点顺序不变。Builder.call(optional=false) / new_expression(has_arguments=true) 保留普通调用的默认行为，无参数括号的 new 只能使用空列表。RECOVERED static member 允许缺失 ErrorNode property，普通 member 仍要求 Identifier / PrivateIdentifier。

MemberExpression head 先处理 raw primary/new 与 . / []，排除 constructor callee 的未分组 call/optional/import 目标；完整 suffix 再接入 call/optional 并在边界包一个 ChainExpression。Arguments 使用 assignment 绑定力和 shared scratch，spread 是实际 child。ImportExpression 直接消费 first/second IDs 与 count，不将自己的参数写入 extras；nested call 参数仍按原有 scratch 生命周期发布。Private 名称接入 member/private-in 与 delete 限制，scope/class 联调仍归后续工作包。

## Parsed facts、上下文与 lexical goals

Parsed 保持 compact value record：NodeId、start/end 和 UInt32 facts；准确 ABI 由实际 C 验证。facts 描述 simple assignment target、显式分组、unary/power边界、未分组logical/nullish、continuous optional chain，以及尚需转换的 pattern/parameter cover状态。值不保留 per-node String、递归对象或整份 token列表。

P2-01.04 已落实 assignable=1、grouped=2、identifier=4、unary=8、logical=16、nullish=32、restricted-target=64。分组保留 target/identifier 事实，清除未分组 unary/logical/nullish；两种 preserve_parens 模式接受结果一致。Module 中 eval/arguments target、delete identifier 与 escaped word operators 使用稳定诊断；完整 strict/function/class 上下文继续按后续任务联调。

P2-01.05 增加 chain=128、new-forbidden=256、private-member=512、bare-private=1024、missing-property=2048。分组清除 continuous-chain / ungrouped import 事实并保留 private-delete 义务；新的 member 重置 identifier/restricted-target 角色。import.meta / new.target 检查精确未转义 spelling 和当前 Module / 普通 function / CommonJs wrapper；arrow、class 与完整 context frame 由 P2-03/P2-04/P2-05 联调。

P2-01.06 接入 ArrayExpression / ObjectExpression、explicit ArrayHole、spread 与 init/shorthand/computed properties。Key 的 Name 与 shorthand value 的 Reference 是不同 nodes；computed key 使用 expression。Prototype-setter=4096 只用于完成的 property facts，在 object frame 内检查非 computed 的重复 __proto__；raw 快路径和候选 escape 的按需解码区分，已存在的词法错误不会升级成 InvalidAst。Methods/accessors 和 cover/pattern contexts 按 P2-03 联调。Printer 保留 holes/property bits 和 source-order，恢复 object literal 与 statement block 的语法边界。AST schema 4 的物理/typed 字段不变，诊断 schema 10 增加 IDs 1027/1028。

preserve_parens 只决定是否保留 ParenthesizedExpression 节点；grammar 一直记录分组事实。例如 `(-a)**b`、`(a??b)||c`、`(a?.b).c` 与 `a?.b.c` 的边界在关闭 parens 节点时仍然有效。ChainExpression 给后续 AST使用者保留整段短路范围；P4 printer恢复必要括号，验收同一输入在两种模式下的接受与输出语义。

| context | 根 / 进入条件 | 必需行为 |
| --- | --- | --- |
| Script | 默认sloppy，directive可开启strict | 禁止基线顶层return/new.target；await/yield按角色处理 |
| Module | 初始strict与top-level await | static import/export与import.meta允许；顶层return/new.target禁止 |
| CommonJs | 显式目标的函数wrapper语义 | 顶层return/new.target、sloppy/strict与await identifier规则单验 |
| NoIn | for等受限 productions | 停止in operator；嵌套允许in的括号/特定grammar正确恢复 |
| Function / arrow | parameters与body分别进入 | return/new.target、lexicalthis/super、strict参数义务；恢复外层context |
| Async / generator | 分开控制await/yield许可与binding角色 | parameters/body不同限制、nestedarrow/function、yield* |
| Class / HomeObject | heritage/key/initializer/method/static block分开 | class strict、super property/call、private name、await/yield/new.target边界 |
| Directive prologue | literal expression statements | raw `use strict`与escape区别；前置legacy文字/参数的retroactive义务 |

Div/RegExp、template continuation 与嵌套 brace由 parser 选择已实现的七种 lexer goals，不让 lexer猜expression位置。正则 literal从词法边界接入 P2-06 的 pattern validator；JSX modes仍交P3。Source UTF-8 的 consumed区域与max_work提前停止责任沿用LEXER.md。

## 事务、恢复与预算

P2-01.07 接入 source-backed template/tagged template。Context.quasi_scratch 为 parser-wide 第二列表，与普通 scratch 各自保存/恢复长度；nested substitutions 不分配临时 quasis/expressions arrays。Head 后使用 Div expression，closing RightBrace 已消费时以 rescan_template 重解释并计入一个重复字节的 work。NoSubstitution/Head/Middle/Tail 与 invalid_escape 位直接存入 TemplateElement，TV/TRV 不提前创建。缺失/非法 tail 用 RECOVERED synthetic Tail 完成可验证列表，printer 拒绝恢复树；untagged invalid escape 使用 diagnostic 1029/schema 11。普通 template 表达式的 comma/conditional/context 完整联调归 P2-01.08/.09/G2。

P2-01.08 接入 conditional、sequence 和全部 16 assignment positions，AST/schema4/diagnostics11 的 IDs 与物理字段不变。Conditional consequent 使用 AssignmentExpression[+In]，alternate 使用 AssignmentExpression[?In]；infix 右操作数继承 expression 的 allow_in 标量，不修改共享 Context。括号、computed member/key、array/object/call/import 参数与 template substitutions 的特定入口使用 +In。变量 initializer 与其他列表项使用 assignment 绑定力，完整 Expression 的 comma 才生成一个 flat shared-extras SequenceExpression；分组 sequence 不跨边界合并。Parsed 的 conditional/sequence/assignment 结果清除 simple-target/ungrouped operator facts，目标检查仍区别连续 chain 与分组后的新 member。NoIn 的真实 for-header 联调归 P2-02，binding/destructuring assignment patterns 归 P2-03.01。Printer 使用同一绑定力在 test/arms/items/postfix boundaries 恢复必要括号。

P2-03.01 的 FACT_PATTERN_COVER=4194304 保持在既有 Parsed facts word，plain assignment 在 RHS 前转换 ungrouped cover。Builder/Tree 共用纯 typed projection，未发布编辑保持 NodeId/span；group/rest-comma/CoverError 使用 source-local inline scratch，source-context work 单调计费。普通声明/catch 的 binding hook 先接入，函数参数与完整 for heads/await 仍按后续子项验收。详见 [PATTERNS.md](PATTERNS.md)。

P2-01.09 的 missing-property 恢复保留 caller-owned colon/question/operator/postfix/closing tokens，使用空-span RECOVERED ErrorNode，避免 a?b.:c 的假 missing-colon cascade。非法 node budget 单独返回 NodeBudgetExceeded；source work 在 scanner 创建前预付，charge/enter 失败不重置已耗 work/depth。正常或非终止错误返回恢复 scratch/quasi_scratch/depth；终止预算丢弃整个未发布 Context，发布 constant-size owning empty Program。两种 parens、token/comment policies 分别比较除显式 parens 外的所有节点字段、raw bytes、source-order、spans、diagnostics 与 token traces；终止预算不承诺原 Context 可复用。旧 source/AST snapshots 和失败后的 printer inputs 保持只读。

在 speculative grammar 扫描之前保存 scanner checkpoint、未发布AST hot/span/extras长度、diagnostic/scratch长度和context frame有效状态。失败同步truncate/恢复，成功结束事务；公开 Tree仍由 finish一次发布，旧source、owning值和NodeRef保留已有generation契约。AST/scanner nonce、已耗work与拒绝缓存不回滚。

普通 parenthesized covers 在同一表达式入口解析一次，=> 出现才重分类 binding targets；async/call 歧义先预检全部 scanner/AST/parser owners 再 commit/rewind。Nested AST edits 记录旧 HotNode 与 cold span，prefix/nonce/latest 规则在写入前检查，finish 拒绝 open transactions。原生入口的有效 max_depth 上限128；更大的请求仍返回安全的结构化 stop，不提高宿主 C 栈深度。

拒绝缓存的key包含source-local offset、Lang/source_type、lexicalgoal和影响该production的strict/await/yield/NoIn/class/cover等bits；不同context可以在同一位置尝试。budget计入实际推测/lookahead工作，既不复位计数，也不把重复扫描当成免费操作。默认不构建cookedStore；按需cache保持source-local，不能只truncate文字buffer而保留悬空intern映射。

每个错误路径要消费token、退出production或返回受上层管理的synchronization token。root/block/list都检查进度；诊断保留稳定code/span/params，最后排序/展示。parser局部early errors与P4 binder作用域错误分层登记。深度/节点/extras/scratch/工作预算失败返回明确结构化结果，native OOM不假定可以捕获。

## 参考 fixtures 与验收

third_party/yuku_parser/manifest.json 固定14对实际 source/snapshot与MIT，共29个文件。来源为 Yuku commit f215d1f 的 Git blobs，11对preserve-parens-disabled，另含dynamic import call、非async arrow中的await和CommonJs return。导出选定ASCII blobs以保留canonical bytes；snapshot UTF-16 offsets对这些输入与byte offsets一致，源未做换行/Unicode归一。后续Unicode/BOM输入必须提供相应精确坐标适配。

原始snapshot保留接受/AST/comments/diagnostics和选项，不在本步骤执行Yuku，也不宣称这些语法已由MoonBit实现。Yuku版本扩展、parser/semantic诊断与本地稳定codes需要在对照时明确归类。native固定/生成grammar oracle、raw mutations、shrinker和正式bench按各P2子项添加；不能从当前parser自动生成其独立预期。

每个实现子项先做修改包native tests，再完成全量check/build/info/fmt与所需C/性能验证。G2额外验收全部交叉grammar、fixed参考零未解释差异、95%核心手写coverage、有界恶意输入、真实构造/read/release与source/工具链/语料指纹。生产跨系统与Yuku同机比值继续由P8完成。

```powershell
moon run --release --target native --deny-warn tools/verify_parser_contract.mbtx self-test
moon run --release --target native --deny-warn tools/lock_parser_fixtures.mbtx --check
moon run --release --target native --deny-warn tools/progress.mbtx check
```
