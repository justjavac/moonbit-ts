# Native parser

parse 的输入为 owning SourceText，内存入口显式指定 Lang，默认 SourceType 为 Module。返回 ParseResult 拥有 AST、SourceText 和结构化诊断，tokens / comments 是只读视图。默认 comments = Collect、tokens = false、preserve_parens = true。

静态export覆盖var/let/const、binding patterns、function/async/generator/class声明、default AssignmentExpression和具名/匿名function/class声明、local/named/star/namespace reexport、IdentifierName/string导出名及标准with属性。仅Module最外层许可；默认声明的匿名名称不会扩散到普通声明，parenthesized function/class保持expression身份。Local clause的local为Reference，有from时为Name；source与属性值保留UTF-16。错误名称在换行后的statement锚点前恢复，合法保留字Name仍按后续分隔符接受。静态布局与实际本项验收见[EXPORTS](../../docs/EXPORTS.md)，跨声明导出重复/引用绑定继续P4。

```mbt check
///|
test "native exports retain optional source names and anonymous default declaration identity" {
  let source = @source.SourceText(
    b"export {a as default} from 'm' with {};export default class{}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  let tree = result.tree
  tree.validate()
  assert_true(
    tree.data(tree.child_at(tree.root(), 0))
    is ExportNamedDeclaration(Absent, _, Present(_), Present(entries)) &&
    entries.length() == 0,
  )
  guard tree.data(tree.child_at(tree.root(), 1))
    is ExportDefaultDeclaration(child) else {
    fail("default export missing")
  }
  assert_true(tree.data(child) is ClassDeclaration(None, None, _))
}
```

静态import支持side-effect、default/named/namespace及组合、空named list、trailing comma、IdentifierName或字符串ModuleExportName和标准`with`属性。只在Module最外层语句列表合法；Script/CommonJs和所有嵌套入口返回InvalidModuleContext，动态import/import.meta仍使用表达式入口。Imported name与local binding分别保留Name/Binding角色，字符串导出名须显式alias并为well-formed Unicode；module source和attribute字符串值可保存孤立UTF-16单元。属性键按canonical UTF-16去重，缺失与显式`with {}`以`Absent/Present(empty)`区分。Source/defer/assert提案、export、TS和跨声明绑定按后续依赖验收，见[IMPORTS](../../docs/IMPORTS.md)。

```mbt check
///|
test "native static import retains aliases and explicit empty attributes" {
  let source = @source.SourceText(
    b"import {default as value} from 'm' with {};",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, source_type=Module)
  assert_false(result.has_errors())
  result.tree.validate()
  assert_true(
    result.tree.data(result.tree.child_at(result.tree.root(), 0))
    is ImportDeclaration(specifiers, _, Present(attributes)) &&
    specifiers.length() == 1 &&
    attributes.length() == 0,
  )
}
```

Lang/SourceType是公共ast owner的类型，本包只重导出。Program与ParseResult保留同一语言/goal，所有syntax/unsupported/budget的owning根也保持元数据；checked Tree访问器读取根值。`ParseResult::from_tree(tree)`默认采用root元数据，显式lang/source_type覆盖必须一致，否则抛出结构AstError::InvalidPayload；optional tables仍复制以隔离调用者scratch。这是外部AST组装合同，parse仍使用诊断值表达语法错误。[P2-05.01](../../docs/evidence/P2-05.01.md)已完成684双模式测试、16实际命令、三个C单元/107完整定义和本语料原生时间/内存验收；性能轮次漂移与跨系统检验按P8继续。

Class declaration/expression、LHS heritage、public/private/computed/static fields、constructors/methods/accessors、async/generator、super、static blocks与canonical private局部声明校验已接入。类整体strict，heritage与computed keys继承caller权限；field、method与static block各自恢复frame，derived constructor才开放super()。Static body限制arguments、return与直接await，arrow/function边界分别重建许可；同staticness的private getter/setter配对合法，其他同名冲突拒绝。修饰词不能带escape，async不能跨行；static/get/set可跨行，escaped words可作为ASI fields。退出、诊断与work停止恢复caller frame，private scratch在checkpoint frontier为空。综合class门禁已由P2-04.05验收，P4引用绑定继续后续阶段。详见 [static/private合同](../../docs/CLASS_STATIC.md)。

```mbt check
///|
test "native class strict frame restores its outer sloppy script" {
  let source = @source.SourceText(
    b"class C extends Base{};with(obj);",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, source_type=Script)
  assert_false(result.has_errors())
  result.tree.validate()
  assert_eq(
    result.tree.kind(result.tree.child_at(result.tree.root(), 0)),
    ClassDeclaration,
  )
}
```

顶层和 block 共用 source-order statement-list 入口；block 的 `}` 由所属 block 消费，EOF 缺失闭合符的恢复 block span 覆盖到 EOF，包括尾部 trivia。顶层多余 `}` 保存一个消费实际字节的 ErrorNode，并继续后续 statements。显式 semicolon 延长 statement span；EOF、closing brace 或 LineTerminator 的 ASI 不制造 EmptyStatement。表达式先消费合法 continuation，因此 `a\n(b)`、`a\n[b]` 和 `a\n/r/g` 仍分别是 call、member 和 division，`a\n++b` 则拆为两条语句。Strict directives、函数/复杂参数、普通/async arrows、async/generator/await/yield、对象 methods/accessors/HomeObject 与既有 Annex B 位置已接入；完整 class/for-head 和交叉 contexts 继续按依赖验收。

Root 与 function body 的 prologue 只接受未扩展的 StringLiteral expression statements；精确无转义的 `use strict` 激活 strict。转义、分组、非 prologue 的相同文字不激活，普通 block 也不是 directive scope。所有前置 legacy strings、函数名称和参数 binding names 在 strict 激活后补查；strict 或 non-simple 参数拒绝 canonical duplicates，non-simple 参数禁止直接 use-strict directive，即使外层已经 strict。内层函数退出恢复外层 strict。Sloppy if/else 与 label 允许普通 function declarations，loop/with 基础 Statement 仍拒绝。

`resource_management` 默认 Disabled；显式 Tc39V1 接入真实 using/await-using grammar、AST、tokens/comments 和 printer。Script 顶层资源声明报告 InvalidResourceScope（1050），Block/CaseBlock/for/function body、Module 顶层和同步 CommonJs wrapper 支持规定的位置；await-using 必须具备当前 Await 许可。普通 using 名称、newline/escape 与 await expression 不隐式成为声明。资源绑定仅接受 identifier，普通声明/classic-for 必需 initializer，for-of 单 binding 不带 initializer；禁止 canonical duplicates 和 let。释放 lowering 及类型协议由后续阶段实现。固定规范和原生开关见 [资源管理合同](../../docs/RESOURCE_MANAGEMENT.md)。

```mbt check
///|
test "native strict function directive checks headers and restores outer Script" {
  let source = @source.SourceText(
    b"function f(a){'use strict';return a;}with(x);",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, source_type=Script)
  assert_false(result.has_errors())
  let invalid = @parser.parse(
    source.revise(b"function f(a,a){'use strict';}").unwrap(),
    lang=JavaScript,
    source_type=Script,
  )
  assert_true(
    invalid
    .diagnostics()
    .any(diagnostic => diagnostic.code == DuplicateParameter),
  )
}
```

普通 var/let/const 接受 Unicode/escaped BindingIdentifier 和 nested array/object patterns，保留 Binding 角色、initializer 和逗号列表。实际 strict frame 拒绝 eval/arguments 及 strict 保留名称，Module 还限制 await；let/const 禁止 binding 名为 let。缺失 const 或 destructuring initializer 使用 MissingInitializer，非法 binding 使用 InvalidBindingIdentifier。Script/CommonJs 的 `let=1`、`let.x`、`let in obj` 和 `let(...)` 是 IdentifierReference；`let [` / `let {` 或 BindingIdentifier lookahead 才进入声明。Lookahead 的 work/token/trivia 在预算及去重合同内；普通函数参数已使用同一 binding primitive，完整 for-head/context 联调继续在 P2-03.06。

Array/object/default/rest/property patterns 共用 source-local cover 输入并保持原 NodeId/span。Binding 的 target names 为 Binding，assignment names 为 Reference，非 computed key 为 Name；computed key/default RHS 是普通 +In expression islands。Rest 必须是无 initializer/无 trailing comma 的最后一项，object binding rest 只接受 Identifier，assignment rest 接受 simple target。省略括号时仍保留分组来源和角色限制。未转换的 object CoverInitializedName 和重复 __proto__ 在 root 完成时报告，真正的 patterns 采用自身规则。详见 [pattern 合同](../../docs/PATTERNS.md)。

普通 function declaration 要求 name，FunctionExpression 接受具名或匿名。参数可为 Identifier、array/object binding pattern、plain default 或最后一个 rest，rest 可以包含 binding pattern。函数 frame 在参数前进入，default 中允许 new.target；收集 BoundNames 时跳过 computed key/default RHS/嵌套函数，重复名称使用可复用 inline digest/index 槽并在碰撞后比较 canonical bytes。退出恢复 strict、function depth、loop/switch/label 和共享 scratch。完整合同见 [FUNCTIONS](../../docs/FUNCTIONS.md)。

```mbt check
///|
test "ordinary native function parameters allow new target before the body" {
  let source = @source.SourceText(
    b"const f=function(a=new.target,...rest){return a;};",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  result.tree.validate()
  guard result.tree.data(result.tree.child_at(result.tree.root(), 0))
    is VariableStatement(_, declarations) else {
    fail("declaration")
  }
  guard result.tree.data(result.tree.list_at(declarations, 0))
    is VariableDeclarator(_, Some(function)) else {
    fail("initializer")
  }
  guard result.tree.data(function)
    is FunctionExpression(None, _, parameters, None, _) else {
    fail("function")
  }
  assert_eq(parameters.length(), 2)
}
```

普通/async arrow 支持单 identifier 和 parenthesized 参数、空列表、patterns/default/final rest、expression/block body。参数始终禁止 canonical duplicates；actual use-strict 与 non-simple 的限制沿用函数合同。Header 的 In islands 与 body 的 caller In 许可分开，async/head/=> 的换行限制包含注释。Arrow 隔离 loop/switch/label，允许自己的 return，new.target 继承普通函数/CommonJs环境。普通 covers 解析一次后转换 targets，async-call 歧义使用 scanner/AST/parser 同步事务与最多4096个 entries 的内联标量拒绝缓存；work/nonce/cache 不回滚。详细合同见 [ARROWS](../../docs/ARROWS.md)。

```mbt check
///|
test "native async arrow retains complex parameters and block body fields" {
  let source = @source.SourceText(
    b"const f=async({x:a=1},...rest)=>{return a;};",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  let tree = result.tree
  guard tree.data(tree.child_at(tree.child_at(tree.root(), 0), 0))
    is VariableDeclarator(_, Some(arrow)) else {
    fail("initializer")
  }
  guard tree.data(arrow)
    is ArrowFunctionExpression(_, parameters, None, body, false) else {
    fail("arrow fields")
  }
  assert_eq(parameters.length(), 2)
  assert_eq(tree.kind(body), @ast.NodeKind::Block)
  assert_eq(tree.flags(arrow), @ast.ASYNC)
  tree.validate()
}
```

原生 `max_depth` 默认及有效上限为128；更大的请求仍使用128，防止提高工作预算时越过宿主 C 栈允许的递归深度。超深输入返回 WorkBudgetExceeded 与 owning empty Program，保留 source 与结构化诊断。节点/工作预算继续使用各自的显式参数；该上限是资源合同，不是语言接受范围的承诺。

if/else、while、do/while、classic for、for-in、for-of 已接入 source-order AST。Else 绑定最近的 if；条件括号不生成 ParenthesizedExpression。单条 body 共用 Statement 入口，拒绝 lexical declarations；只有 sloppy if/else 的普通 function 位置按 Annex B 允许，block 内允许 list declarations。Missing body 保留 closing brace/else/EOF，使用空-span ErrorNode。Do 完成 body 后才消费自己的结尾 while，条件后允许同一行 semicolon insertion。

Classic for 必需两个 semicolons；initializer 为 NoIn，condition/update 恢复 +In，空 clause 保存 NULL_NODE。For-in 右侧接受 Expression，for-of 接受 AssignmentExpression；loop owner 检查单 declarator、initializer、binding/assignment patterns 和 literal let/async lookahead。Annex B `for(var x=0 in obj)` 只在实际 sloppy frame 的单 Identifier binding 接受，Module、directive strict、destructuring 或资源声明不放宽。For-await 只接受 of，并检查当前 Await 许可；async function/arrow/method 和 Module 支持，普通内层 function/arrow 不继承 Await。Using4/AwaitUsing5 与 ForOf 的 FOR_AWAIT 分别保存资源 hint 和迭代方式，见 [完整 head 合同](../../docs/HEADS_AND_RESOURCES.md)。

Switch 保留 ordered cases、可空 default test 和 consequent 的 statement-list，拒绝重复 default；case/default/closing brace 留给 switch。Try 要求 catch 或 finally，检查 clause order；catch 支持可空 parameter、BindingIdentifier 和基本 array/object pattern，共用 declaration binding hook；跨函数/for-context 与局部名称义务仍按 P2-03.06/P2-07 联调。With 在实际 strict frame 拒绝，包括 Module 和 directive strict。Throw 后禁止 LineTerminator，包括注释换行；missing argument 保存空-span ErrorNode，保留下一语句/clause。

Break/continue 的可选 label 遵守 no-LineTerminator；return 使用相同的既有 newline/ASI 合同，函数内及 CommonJs wrapper 允许 return。Unlabelled break 要求 loop 或 switch，continue 要求 loop；labelled break 可指向活动 label，labelled continue 要求该 label 的最终 body 为 iteration statement。连续 labels 一次收集后分类，普通 block/if/with 的 label 不是 iteration target。Label 与 jump 使用 Name 角色，raw names 按源字节比较，escape 候选按需解码；不做 Unicode normalization。进入函数时隔离外层 loop/switch/label，退出恢复调用者。Label lookahead、名称比较和深度都计入单调 work budget。

```mbt check
///|
test "native clause parsing retains labels and optional catch binding" {
  let source = @source.SourceText(
    b"L:while(x){switch(y){default:break L;}}try{}catch{}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  let tree = result.tree
  assert_true(
    tree.data(tree.child_at(tree.root(), 0)) is LabeledStatement(_, _),
  )
  guard tree.data(tree.child_at(tree.root(), 1))
    is TryStatement(_, Some(handler), None) else {
    fail("expected try with catch")
  }
  assert_true(tree.data(handler) is CatchClause(None, _))
  tree.validate()
}
```

```mbt check
///|
test "native controls preserve nullable for clauses and nearest else" {
  let source = @source.SourceText(
    b"if(ok)for(;active;)step();else done();",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, preserve_parens=false)
  assert_false(result.has_errors())
  let tree = result.tree
  guard tree.data(tree.child_at(tree.root(), 0))
    is IfStatement(_, consequent, Some(_)) else {
    fail("expected if with alternate")
  }
  guard tree.data(consequent) is ForStatement(None, Some(condition), None, _) else {
    fail("expected only condition clause")
  }
  assert_eq(tree.raw_text(condition), b"active"[:])
  tree.validate()
}
```

```mbt check
///|
test "native declarations retain binding lists and sloppy let references" {
  let source = @source.SourceText(
    b"let a,b=(c,d);",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  guard result.tree.data(result.tree.child_at(result.tree.root(), 0))
    is VariableStatement(Let, declarations) else {
    fail("expected lexical declaration")
  }
  assert_eq(declarations.length(), 2)
  let reference = @parser.parse(
    source.revise(b"let=1;").unwrap(),
    lang=JavaScript,
    source_type=Script,
  )
  assert_false(reference.has_errors())
  assert_eq(
    reference.tree.kind(reference.tree.child_at(reference.tree.root(), 0)),
    ExpressionStatement,
  )
}
```

```mbt check
///|
test "statement lists retain ASI and caller-owned block boundaries" {
  let source = @source.SourceText(
    b"{a\nb;}c\n++d",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  let tree = result.tree
  assert_eq(tree.child_count(tree.root()), 3)
  let block = tree.child_at(tree.root(), 0)
  assert_eq(tree.kind(block), Block)
  assert_eq(tree.child_count(block), 2)
  assert_eq(tree.span(block), { start: 0, end: 6, })
  tree.validate()
}
```

此阶段支持 Unicode / escaped / contextual 标识符、ordinary literals、regexp 词法边界/flags、全部 22 binary / 3 logical / 7 unary / 2 update / 16 assignment positions、conditional/sequence，以及成员访问、call/spread/new、optional chain、array/object/template/tagged template、meta/dynamic import 框架、declarations/blocks/functions/arrows/复杂 parameters/return、async/generator/await/yield 和 ASI。Methods/accessors、class 与完整 for-head contexts 等按后续子项接入。所有扫描区域执行 UTF-8 合法性检查；原文无需先转成整份 UTF-16 String。

Regexp 的 pattern grammar 由 P2-06 验证；当前通过词法边界/flags 不代表完整 pattern 已合法。JSX、完整 JS / TS grammar、作用域 early errors、类型检查与 lowering 仍待后续阶段。超出当前支持集的 keyword / syntax 会返回诊断；TypeScript / JSX / TSX 入口返回 UnsupportedLanguage。Module 默认 strict，拒绝 legacy octal / non-octal 前导零数字与 string escape；Script / CommonJs 的完整 strict directive 在 P2 实施。Literal 的 legacy facts 保存在 AST flags，关闭 token 表也不会丢失。普通字符串完整 escape 已扫描验证，AST / printer 保持 raw；需要值时用 owning CookedStore 显式请求 UTF-16 units。

Primary 位置将最近的 Slash/SlashEquals 以 RegExp 重新解释；binary 后续仍用 Div，trivia 和 token 表只保留一次。元数据只读取已验证 token 的最多八个 ASCII flag 后缀，没有调用重新扫描整个 pattern 的公开 parts helper。Regexp body 的 UTF-8 由 scanner 检查，body span 为字节，Tree.raw_text 保留 delimiters/flags。Escaped true/false/null/this 不作为 keyword primary，普通 escaped IdentifierReference 保留正确角色。

操作符绑定力/结合性来自共享 metadata，power 右结合；未经分组的 UnaryExpression 不能位于 power 左侧，?? 不能直接与 &&/|| 混用。分组事实独立于 ParenthesizedExpression 节点，因此 preserve_parens 两种模式接受结果一致。Postfix ++/-- 前不允许 LineTerminator，prefix 可跨换行；simple target、Module 中 eval/arguments target 和 unqualified delete 均有独立诊断。Escaped keyword operators 拒绝；尚待 function/class/strict-frame 联调的边界由后续子项负责。

## Async、generator 与 suspension expressions

Async function declaration/expression、function* 与 async function* 保存独立 ASYNC/GENERATOR flags。Async prefix 与 function 之间禁止 LineTerminator，包含 block comment 中的换行；escaped async 不充当前缀。Declaration name 用 caller Yield/Await，expression name 用函数自身许可，参数与 body 用自身许可，退出恢复 caller。Async/generator 参数始终拒绝 canonical duplicates；actual use-strict 与 non-simple 参数仍按函数合同检查，Annex B 单 Statement 仅允许 sloppy ordinary function。

AwaitExpression 使用 unary operand，未分组的 await 不能作 exponentiation 左侧；YieldExpression 位于 AssignmentExpression，区分 bare / plain / delegated yield。Yield 后的 LineTerminator 使 operand 缺省，yield* 必须有 operand，NoIn 继承自对应 assignment production。函数参数中的 await/yield expression 被诊断；普通 cover 成为 arrow 时补查 default/computed islands，并跳过 nested function/arrow 自身边界。普通 arrow body 重置 Await/Yield，async arrow 只启用 Await，new.target 保持 lexical 继承。Module 顶层支持 await；完整 for-await/using/class 联调见后续任务。详细合同见 [ASYNC_GENERATORS](../../docs/ASYNC_GENERATORS.md)。

```mbt check
///|
test "native async generator grammar and parameter expression obligations" {
  let source = @source.SourceText(
    b"async function* f(){yield await value;yield* values;yield;}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  let function = result.tree.child_at(result.tree.root(), 0)
  assert_eq(result.tree.flags(function), @ast.ASYNC | @ast.GENERATOR)
  result.tree.validate()
  let invalid = @parser.parse(
    source.revise(b"async function f(a=await value){}").unwrap(),
    lang=JavaScript,
  )
  assert_true(invalid.diagnostics().any(d => d.code == AwaitInParameters))
  invalid.tree.validate()
}
```

## 使用

Template/tagged template 保留 raw content、NoSubstitution/Head/Middle/Tail 与 invalid-escape marker。Parser 用 shared expression/quasi scratch，在 substitution 完成后只重扫当前 `}`；nested template、object braces、regexp 与后续 calls/new 不重复生成 token。Untagged invalid escape 返回 InvalidTemplateEscape，tagged 模式保留 undefined TV；非法 UTF-8/EOF 始终是错误。TV/TRV 通过 owning lexer API 按需读取，解析不创建每个 quasi 的 String/CookedText。Substitution 已支持完整 comma/conditional/assignment 表达式；function/class 等后续 primary 按 G2 联调。

赋值与条件分支按右结合解析，条件节点保留 test/consequent/alternate 三个 source-order children。逗号表达式使用一个 SequenceExpression 和共享列表，分组中的嵌套 sequence 保持独立。变量初始化、参数、数组元素、object value 使用 AssignmentExpression，逗号在这些位置分隔列表；括号、computed key/member、template substitution 使用完整 Expression。NoIn 是内部 expression 入口的标量许可：受限调用停止外层 in，条件 consequent 和括号/列表等语法岛恢复 +In，alternate 继承调用者许可；classic for initializer 已使用该入口。

```mbt check
///|
test "native assignments distinguish declaration commas and conditional arms" {
  let source = @source.SourceText(
    b"const x=a,y=(b,c);a?b+=c:d??=e;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, preserve_parens=false)
  assert_false(result.has_errors())
  let tree = result.tree
  assert_eq(tree.child_count(tree.child_at(tree.root(), 0)), 2)
  let expression = tree.child_at(tree.child_at(tree.root(), 1), 0)
  guard tree.data(expression) is ConditionalExpression(_, consequent, alternate) else {
    fail("expected conditional")
  }
  assert_true(tree.data(consequent) is AssignmentExpression(_, _, AddAssign))
  assert_true(tree.data(alternate) is AssignmentExpression(_, _, NullishAssign))
  tree.validate()
}
```

Array/object literals 保留 explicit ArrayHole、spread 与 source-order properties。普通 key 为 Name、shorthand value 为独立 Reference、computed key 为 AssignmentExpression（逗号表达式须分组）；string/number/BigInt key 保持 raw。空列表、尾逗号与数组孔洞分别表示，非 computed 的 __proto__ setter 使用 raw 快路径，候选 escape 按需 canonical decode；同一对象内重复 setter 拒绝。Cover/pattern 转换已接入，method/get/set 不能转为 pattern。

对象 method/get/set 复用匿名 FunctionExpression；普通方法为 Init/method=true，访问器为 Get/Set/method=false，function span 从参数左括号起。Async 前缀禁止换行，get/set 前缀允许换行；`async()`/`get()`/`set()` 是普通方法名。所有方法参数都禁止 canonical duplicates；getter 无参数，setter 恰好一个非 rest 参数，允许 default 或 destructuring。Computed key 保持 caller 许可，参数/body 拥有自身 async/generator 与 HomeObject；super property 允许，super() 拒绝，普通 nested function 清除 super，箭头词法继承。详细合同见 [OBJECT_METHODS](../../docs/OBJECT_METHODS.md)。

```mbt check
///|
test "native object methods share anonymous functions and lexical super" {
  let source = @source.SourceText(
    b"const o={get x(){return super.x;},set x(v=1){super.x=v;},async *m(v){yield await super.m(v);}};",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  result.tree.validate()
  let declaration = result.tree.child_at(
    result.tree.child_at(result.tree.root(), 0),
    0,
  )
  let object_node = result.tree.child_at(declaration, 1)
  let getter = result.tree.child_at(object_node, 0)
  assert_true(
    result.tree.data(getter) is ObjectProperty(_, _, Get, false, false, false),
  )
  let method_node = result.tree.child_at(object_node, 2)
  let function = result.tree.child_at(method_node, 1)
  assert_true(
    result.tree.data(function) is FunctionExpression(None, _, _, None, _),
  )
  assert_eq(result.tree.flags(function), @ast.ASYNC | @ast.GENERATOR)
  let invalid = @parser.parse(
    source.revise(b"const o={m(){super();}};").unwrap(),
    lang=JavaScript,
  )
  assert_true(invalid.has_errors())
}
```

Member 的普通属性保存 IdentifierRole.Name，接受 reserved / contextual / escaped IdentifierName；computed 属性使用 expression，private spelling 保存含 # 的 raw 区间。私有名称先接入 member 和 private-in 角色，所属 class / private scope 的合法性由 P2-04/P4 验收；delete private member 已拒绝。Call/new 接受 spread 和尾逗号，共用 parser scratch；dynamic import 直接保存 source/options IDs，不保留无用的参数 extras。

每段连续 optional chain 只包一个 ChainExpression，call 的 optional 位和 member 的 optional 位分别保留；括号结束该段。可赋值的 `(a?.b).c` 与不可赋值的 `a?.b.c` 在两种 parens 模式下区别一致。New 保留有/无参数括号并检查未分组 optional/import 构造目标。import.meta 仅 Module，new.target 允许当前普通函数与 CommonJs wrapper；完整 arrow/class/function context 按后续工作包联调。ImportCall 接受一或两个非 spread 参数，错误恢复仍给出结构化诊断。

```mbt check
///|
test "native parse result owns its source and tree" {
  let source = @source.SourceText(
    b"/* comment */const x=(1+2);",
    file_id=@source.FileId::from_index(9).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, tokens=true)
  assert_false(result.has_errors())
  result.tree.validate()
  assert_eq(result.comments().length(), 1)
  assert_eq(result.tokens().length(), 10)
  assert_eq(result.tree.node_count(), 8)
}
```

FileId / Generation 由所属会话分配，NodeId 只在其 Tree 内有效。source.revise 发布新 generation；保留旧 ParseResult 可继续读取旧源码，旧 NodeRef 不能解析到新树。

```mbt check
///|
test "native primary literals and legacy facts require no token table" {
  let source = @source.SourceText(
    b"077;true;0xffn;/x/giu;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, source_type=Script)
  assert_false(result.has_errors())
  assert_eq(result.tokens().length(), 0)
  let tree = result.tree
  tree.validate()
  let number = tree.child_at(tree.child_at(tree.root(), 0), 0)
  assert_eq(tree.flags(number), @ast.LEGACY_OCTAL_NUMBER)
  let regexp = tree.child_at(tree.child_at(tree.root(), 3), 0)
  assert_eq(tree.data(regexp), RegExpLiteral({ start: 16, end: 17, }, 38U))
}
```

```mbt check
///|
test "operator grammar retains grouping without parenthesis nodes" {
  let source = @source.SourceText(
    b"(-a)**b;(a??b)||c;a++;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, preserve_parens=false)
  assert_false(result.has_errors())
  result.tree.validate()
  assert_eq(result.tree.child_count(result.tree.root()), 3)
  let first = result.tree.child_at(
    result.tree.child_at(result.tree.root(), 0),
    0,
  )
  assert_true(result.tree.data(first) is BinaryExpression(_, _, Exponent))
}
```

## 诊断与预算

```mbt check
///|
test "native collections retain holes and distinct shorthand roles" {
  let source = @source.SourceText(
    b"[a,,...b];({x,[key]:value});",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=JavaScript, preserve_parens=false)
  assert_false(parsed.has_errors())
  let tree = parsed.tree
  tree.validate()
  let array = tree.child_at(tree.child_at(tree.root(), 0), 0)
  assert_eq(tree.kind(tree.child_at(array, 1)), ArrayHole)
  let object_node = tree.child_at(tree.child_at(tree.root(), 1), 0)
  let shorthand = tree.child_at(object_node, 0)
  assert_eq(tree.identifier_role(tree.child_at(shorthand, 0)), Name)
  assert_eq(tree.identifier_role(tree.child_at(shorthand, 1)), Reference)
}
```

```mbt check
///|
test "optional call and grouped chain retain explicit native AST boundaries" {
  let source = @source.SourceText(
    b"a?.b?.();(a?.b).c;new C;new C();",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, preserve_parens=false)
  assert_false(result.has_errors())
  let tree = result.tree
  tree.validate()
  let chain = tree.child_at(tree.child_at(tree.root(), 0), 0)
  guard tree.data(chain) is ChainExpression(inner) else {
    fail("expected chain")
  }
  assert_true(tree.data(inner) is CallExpression(_, _, true))
  let grouped = tree.child_at(tree.child_at(tree.root(), 1), 0)
  assert_true(tree.data(grouped) is MemberExpression(_, _, false, false))
  assert_eq(tree.kind(tree.child_at(grouped, 0)), ChainExpression)
  let without = tree.child_at(tree.child_at(tree.root(), 2), 0)
  let with_empty = tree.child_at(tree.child_at(tree.root(), 3), 0)
  assert_true(tree.data(without) is NewExpression(_, _, false))
  assert_true(tree.data(with_empty) is NewExpression(_, _, true))
}
```

语法失败返回诊断及可恢复的 ErrorNode，不通过 panic 表示。缺失表达式或成员名保留 caller-owned colon、comma、closing delimiter 与后续 operator/postfix token；ErrorNode 使用 RECOVERED 和空 byte span 表示缺失内容。例如 a?b.:c 保留原冒号，只报告缺失的 property name。恢复循环必须消费 token 或退出；root / block 都检查实际输入进度。return 的换行限制和 operator precedence 由共同定义控制。

max_nodes 默认 1,000,000；max_work 默认 10,000,000，计入输入字节、grammar advance、regexp/template 重读的 delimiter 字节与 metadata 后缀工作；max_depth 默认 128。输入字节在 scanner 构造前计入预算，预算不足时不扫描未消费区域。max_nodes <= 0 返回 NodeBudgetExceeded，max_work 不足或 max_depth <= 0 返回 WorkBudgetExceeded；失败结果保留 owning SourceText 和一个空 Program。正常及非终止恢复返回后，两份 shared scratch 与 depth 恢复到调用者的 checkpoint；终止预算丢弃整个未发布 Context，不将其继续复用。旧 ParseResult 保持可读。实际 OOM 遵循 native runtime；P0 的资源/批量基线与每个新增子项的真实 native 基准分别保留。

scanner 在一个 token 消费路径上收集注释，EOF token 仅收集一次。完整 lookahead / rewind 和模式切换在 P1-10 实现。
