# 原生打印器

`print` 将 AST 写成对应语言的源码。可传入解析收集的注释，或使用 compact 模式缩小输出。需要保留原始布局的 TypeScript 类型擦除使用根包的 `strip_types`。[类型擦除语义](../../docs/TYPESCRIPT_ANNOTATIONS.md)

## 可运行示例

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
