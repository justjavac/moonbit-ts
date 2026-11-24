# Native printer

Export printer保留local/reference与reexport/name角色、source与属性存在性、字符串原始字节、default声明身份和必要的expression分组。Default function/class declaration直接输出，不增加EmptyStatement；default expression输出自己的semicolon。Pretty/compact沿用共享with属性和源顺序注释输出，拒绝recovered或耦合字段不一致的export节点。模块代码仅生成字节，不解析或加载依赖。

```mbt check
///|
test "native export printer preserves grouped function expressions and empty with clauses" {
  let source = @source.SourceText(
    b"export default (function(){});export * as ns from 'm' with {};",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, preserve_parens=false)
  assert_false(result.has_errors())
  let output = @codegen.print(result.tree, compact=true)
  let again = @parser.parse(
    source.revise(output).unwrap(),
    lang=JavaScript,
    preserve_parens=false,
  )
  assert_false(again.has_errors())
  guard again.tree.data(again.tree.child_at(again.tree.root(), 0))
    is ExportDefaultDeclaration(child) else {
    fail("default export missing")
  }
  assert_eq(again.tree.kind(child), FunctionExpression)
  assert_eq(@codegen.print(again.tree, compact=true), output)
}
```

Class printer保存nullable name/heritage、raw/private/computed keys与comments，分派PropertyDefinition、MethodDefinition和StaticBlock。字段输出显式semicolon，方法输出static/async/star/get/set及共享formals/body，static block直接输出实际statement list。省略parens时恢复必要分组，static字符串保持普通语句；拒绝recovered成员、private冲突、不一致的accessor参数和输出预算溢出。方法前缀的注释在输出修饰符之前按源顺序消费，保证含换行的块注释不会进入async与method key之间。完整语义往返覆盖function flags、member bits、StaticBlock、source roles与注释原文；综合class正确性、恢复、native测量证据见CLASS_TESTING与PROGRESS。

```mbt check
///|
test "native class heritage keeps update grouping when paren nodes are omitted" {
  let source = @source.SourceText(
    b"class C extends (++value){}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=JavaScript, preserve_parens=false)
  assert_false(parsed.has_errors())
  let output = @codegen.print(parsed.tree, compact=true)
  assert_eq(output, b"class C extends (++value){}")
  assert_false(
    @parser.parse(
      source.revise(output).unwrap(),
      lang=JavaScript,
      preserve_parens=false,
    ).has_errors(),
  )
}
```

Directive flags 保存真实 prologue 语法；省略 parentheses 时，printer 为 prologue 中非 directive 的 StringLiteral 恢复分组，防止误激活 strict。普通 block 和已结束 prologue 的文字不受该规则影响。

```mbt check
///|
test "native printer preserves grouped non-directive with paren nodes omitted" {
  let source = @source.SourceText(
    b"('use strict');with(x);",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(
    source,
    lang=JavaScript,
    source_type=Script,
    preserve_parens=false,
  )
  assert_false(parsed.has_errors())
  let output = @codegen.print(parsed.tree, compact=true)
  assert_eq(output, b"('use strict');with(x);")
  assert_false(
    @parser.parse(
      source.revise(output).unwrap(),
      lang=JavaScript,
      source_type=Script,
    ).has_errors(),
  )
}
```

print 接收 immutable Tree，返回连续 Bytes。它直接复制源区间和注释；输出使用 core/buffer，避免把每个 token 构造为 String。compact 只改变空白，保留必需的 token 分隔与 line-comment 换行。

当前支持 ordinary primary、全部 binary/logical/unary/update/assignment、conditional/sequence、members/calls/spread/new/optional chain、array/object/template/tagged template、meta/import，以及普通变量/block/function declarations/expressions/复杂参数。Boolean/null/this 使用语义值输出，regexp/String/BigInt/private name 保留 raw 源区间。输出重建 power 左侧 unary、nullish/logical、constructor、numeric member 与已完成 chain 作为新 postfix base 的必要分组；即使输入省略 paren nodes 也保持语义。无效 assignment/update targets、recovery nodes、TS payload 等返回 AstError；完整 printer/maps 在 P4 验收。

普通 var/let/const 的 initializer 使用 AssignmentExpression，逗号分隔 declarators；array/object binding patterns、解构赋值、default/rest 和基本 catch patterns 已接入。Pattern printer 保留 holes、原始 name/key spelling、computed fields 与默认值的普通表达式，leading object-pattern assignment 在 statement 位置恢复括号。Script/CommonJs 的合法 let reference 由 parser source-goal 决定；省略括号时 `(let)[x]` 输出 `(let[x]);`，保持 statement lookahead。Scope/strict 合法性仍由 parse result/后续语义阶段提供。

两个函数 kinds 共用 header/body 输出，支持 named/anonymous expression、pattern/default/rest 参数、call/member/tagged/new 位置和实际 directive prologue。Bare function-expression postfix 在 initializer 内沿用合法语法，statement prefix 才恢复必要分组。Raw Unicode/escaped names、参数/body 注释、nullable fields 和 ASYNC/GENERATOR flags 保留；async/generator/async generator grammar 已接入 parser，具体进度与证据见 P2-03.04。

对象 method/get/set 输出 prefix、key、共享 parameters 和 body；FunctionExpression value 的 function keyword 由 property 语法替代。Computed key 的逗号表达式恢复必要分组，保留 method/accessor/async/generator 事实及注释。`super.name`、`super[key]`、成员 optional call 和 `new super.Factory()` 使用既有 member/call/new 打印，接受规则与 lexical HomeObject 由 parser 校验。

```mbt check
///|
test "native method printer preserves getter setter async generator and lexical super" {
  let source = @source.SourceText(
    b"const o={get x(){return super.x;},set x(v=1){super.x=v;},async *m(v){yield await super.m(v);}};",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  let output = @codegen.print(
    result.tree,
    comments=result.comments(),
    compact=true,
  )
  let again = @parser.parse(source.revise(output).unwrap(), lang=JavaScript)
  assert_false(again.has_errors())
  assert_eq(again.tree.node_count(), result.tree.node_count())
  assert_eq(
    @codegen.print(again.tree, comments=again.comments(), compact=true),
    output,
  )
}
```

```mbt check
///|
test "native function printer preserves a bare expression call and complex parameters" {
  let source = @source.SourceText(
    b"const f=function(a=new.target,...rest){return a;};const x=function(){}();",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  let output = @codegen.print(result.tree, compact=true)
  assert_eq(output, source.bytes().to_owned())
  assert_false(
    @parser.parse(source.revise(output).unwrap(), lang=JavaScript).has_errors(),
  )
}
```

六种普通控制语句保留 header/body 的源顺序和注释，支持 pretty/compact。Classic for 输出实际 nullable clauses 并保留两个 semicolons；initializer 在需要时恢复 NoIn 分组。完整 binding/assignment patterns 可用于 in/of heads，computed pattern key 的 comma expression 保留必要括号。For-in 的 let-bracket、for-of 的 literal let prefix 和普通 bare async 恢复必要分组；for-await 允许 bare async。Using/AwaitUsing 共享 declaration/header printer，保持 initializer、空格和 raw 名称，并分别输出资源 hint 与迭代 await。非法 resource for-in、literal using-of binding 和带 initializer 的资源 iteration head 被拒绝。任意 builder 树的 dangling if consequent 会增加 block 保持 else 的绑定。

Switch/case、try/catch/finally、with、throw/debugger 和 labels/break/continue 已接入同一 statement printer。Default/catch/jump 的空字段不制造 placeholder；source-order comments 和 label 的原始 escape spelling 保留。With 和 label 的 tails 参与 dangling-else 检查。Throw 与 jumps 使用必要空格和显式 semicolon；catch printer 接受 Identifier 和基本 array/object pattern parameters。新 missing-block recovery 使用 RECOVERED，statement printer 拒绝该 flag，避免把已诊断的缺失 block 打印成合法源码。

```mbt check
///|
test "native clause printer retains optional catch and ordered finalizer" {
  let source = @source.SourceText(
    b"try{}catch{}finally{debugger;}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  let output = @codegen.print(result.tree, compact=true)
  assert_eq(output, b"try{}catch{}finally{debugger;}")
  assert_false(
    @parser.parse(source.revise(output).unwrap(), lang=JavaScript).has_errors(),
  )
}
```

```mbt check
///|
test "native control printer restores NoIn grouping without paren nodes" {
  let source = @source.SourceText(
    b"for(var x=(a in b);;);",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=JavaScript, preserve_parens=false)
  assert_false(parsed.has_errors())
  let output = @codegen.print(parsed.tree, compact=true)
  assert_eq(output, b"for(var x=(a in b);;);")
  assert_false(
    @parser.parse(source.revise(output).unwrap(), lang=JavaScript).has_errors(),
  )
}
```

```mbt check
///|
test "native printer restores required let statement grouping" {
  let source = @source.SourceText(
    b"(let)[x];",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(
    source,
    lang=JavaScript,
    source_type=Script,
    preserve_parens=false,
  )
  assert_false(parsed.has_errors())
  let output = @codegen.print(parsed.tree, compact=true)
  assert_eq(output, b"(let[x]);")
  assert_false(
    @parser.parse(
      source.revise(output).unwrap(),
      lang=JavaScript,
      source_type=Script,
      preserve_parens=false,
    ).has_errors(),
  )
}
```

```mbt check
///|
test "native parser and printer preserve grouping" {
  let source = @source.SourceText(
    b"const x=(1+2)*3;",
    file_id=@source.FileId::from_index(4).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  assert_eq(@codegen.print(result.tree), b"const x = (1 + 2) * 3;\n")
  assert_eq(@codegen.print(result.tree, compact=true), b"const x=(1+2)*3;")
}
```

调用时显式传入 result.comments() 以保留注释；skip 收集的结果不含注释。除号紧邻 comment 或 regexp opener 时插入安全分隔，compact 输出如 6/ /x/ 保留两个 slash 的词法角色。右子树同优先级的分组得到必要括号，赋值按右结合打印。

Operator bytes 不转换为逐节点 String；word operators 保留分隔，连续 + 或 - 不合并成 update token。例如 a + +b 输出 a+ +b，a++ + b 输出 a++ +b。Unary/update 与 exponent 的语法分组和 metadata binding strengths 分开处理。

Conditional 的 test 使用高于 conditional 的绑定力，两个分支使用 AssignmentExpression；每个 sequence item 也使用 AssignmentExpression，因此 `(a,b)` 在参数、条件分支、数组元素、赋值右侧等位置自动保留必要括号。所有 assignment positions 使用共同的 simple target 校验和右结合输出，continuous optional chain 不能作为目标；grouped chain 后的新 member 可以作为目标。

```mbt check
///|
test "native conditional printer keeps comma grouping and assignment precedence" {
  let source = @source.SourceText(
    b"a?(b,c):d??=e;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=JavaScript, preserve_parens=false)
  assert_false(parsed.has_errors())
  let output = @codegen.print(parsed.tree, compact=true)
  assert_eq(output, b"a?(b,c):d??=e;")
  assert_false(
    @parser.parse(source.revise(output).unwrap(), lang=JavaScript).has_errors(),
  )
}
```

Await 按 unary 绑定力输出，Yield 按 AssignmentExpression 绑定力保存 nullable argument 和 delegate Bool；必要的 postfix/new/exponent grouping 即使省略 paren nodes 也会恢复。Bare yield 后会输出语句 semicolon，保留注释不改变其 operand 缺省语义。NoIn initializer 中的 yield operand 沿对应 production 检查 In，pretty/compact 的打印结果再解析保持字段和 flags。完整语法与原生证据见 [ASYNC_GENERATORS](../../docs/ASYNC_GENERATORS.md)。

```mbt check
///|
test "native suspension printer preserves function flags and yield forms" {
  let source = @source.SourceText(
    b"async function* f(){yield await value;yield* values;yield;}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  assert_eq(
    @codegen.print(result.tree, compact=true),
    b"async function* f(){yield await value;yield* values;yield;}",
  )
}
```

max_output 默认 64,000,000 bytes，max_depth 默认 512；任意 builder 图也受输出 / 深度限制。达到限制返回 CapacityLimit；包含 ErrorNode 的恢复树返回 InvalidPayload。失败的输出 buffer 丢弃，原 Tree 与 SourceText 仍可读取和再次打印。打印不产生类型擦除或运行时 lowering，不能用它替代 TS 转译。

Template printer 直接复制 quasi raw bytes，保留 CR/CRLF、escape 与 surrogate spelling；每个 substitution 使用 expression printer。Tagged 允许 invalid-escape 的 undefined TV，untagged/recovered template 拒绝。Constructor、grouped chain 与连续 tag/call 的分组按同一 AST 边界恢复，不把字符串内容当作注释或普通 token 格式化。

Array/object 输出保留孔洞、shorthand、computed/spread 和必要的 statement 分组；最后一个孔洞额外输出 comma，普通尾逗号可省略。字面量 key 使用源字节，shorthand key/value 必须对应同一 raw spelling；不完整 method/accessor 或 recovery payload 会返回 AstError。

```mbt check
///|
test "native collection printing preserves holes and object grouping" {
  let source = @source.SourceText(
    b"[a,,];({x,[k]:v,...rest});",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=JavaScript, preserve_parens=false)
  assert_false(parsed.has_errors())
  let output = @codegen.print(parsed.tree, compact=true)
  assert_eq(output, b"[a,,];({x,[k]:v,...rest});")
  assert_false(
    @parser.parse(source.revise(output).unwrap(), lang=JavaScript).has_errors(),
  )
}
```

```mbt check
///|
test "native printer restores grouped chain and constructor callee syntax" {
  let source = @source.SourceText(
    b"new (f().Ctor)(x);(a?.b).c;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=JavaScript, preserve_parens=false)
  assert_false(parsed.has_errors())
  let output = @codegen.print(parsed.tree, compact=true)
  assert_eq(output, b"new (f().Ctor)(x);(a?.b).c;")
  assert_false(
    @parser.parse(source.revise(output).unwrap(), lang=JavaScript).has_errors(),
  )
}
```
