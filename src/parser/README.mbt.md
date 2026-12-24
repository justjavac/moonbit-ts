# 原生解析器

`parse` 接收拥有 UTF-8 字节的 `SourceText`，返回 AST 和原输入坐标的结构化诊断。`Lang` 选择语法，`SourceType` 选择 Module、Script 或 CommonJs。可以独立保留 token、注释和括号，并限制节点数、工作量和深度。[语法范围](../../docs/COMPATIBILITY.md) · [源码目标](../../docs/SOURCE_GOALS.md) · [预算](../../docs/JS_BUDGETS.md)

## 可运行示例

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
