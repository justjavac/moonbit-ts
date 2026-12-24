# AST

`Tree` 持有原始源码和 AST。用 `kind`、`data`、`child_at`、`span` 读取节点，位置采用半开 UTF-8 字节区间。`Builder` 构造节点并验证边界。当前 schema 版本为 34。[TypeScript 节点](../../docs/TYPESCRIPT_ANNOTATIONS.md) · [JSX 节点](../../docs/JSX.md)

## 可运行示例

```mbt check
///|
test "export slots preserve source zero and explicit empty attributes" {
  let source = @source.SourceText(
    b"'m'",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let span : @source.Span = { start: 0, end: 3, }
  let module_source = builder.string_literal(span)
  let empty = builder.list([])
  let declared = builder.export_all_declaration(
    module_source,
    span,
    attributes=Present(empty),
  )
  let tree = builder.finish(
    builder.program(builder.statement_list([declared]), span),
  )
  tree.validate()
  assert_eq(module_source.raw(), 0U)
  assert_true(
    tree.data(declared)
    is ExportAllDeclaration(Absent, source, Present(entries)) &&
    source == module_source &&
    entries.length() == 0,
  )
  assert_eq(tree.child_at(declared, 0), module_source)
  let data = tree.data(declared)
  assert_eq(tree.child_count_data(declared, data), tree.child_count(declared))
  assert_eq(tree.child_at_data(declared, data, 0), module_source)
}
```

```mbt check
///|
test "build native explicit empty import attributes with source child zero" {
  let source = @source.SourceText(
    b"'m'",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let module_source = builder.string_literal({ start: 0, end: 3, })
  let empty = builder.list([])
  let declaration = builder.import_declaration(
    empty,
    module_source,
    { start: 0, end: 3, },
    attributes=Present(empty),
  )
  let tree = builder.finish(
    builder.program(builder.statement_list([declaration]), { start: 0, end: 3, }),
  )
  tree.validate()
  assert_true(
    tree.data(declaration) is ImportDeclaration(_, _, Present(entries)) &&
    entries.length() == 0,
  )
  assert_eq(tree.child_at(declaration, 0).raw(), 0U)
}
```

```mbt check
///|
test "typed native static block stores a direct empty statement range" {
  let input = @source.SourceText(
    b"class C{static{}}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(input)
  let name = builder.identifier({ start: 6, end: 7, }, role=Binding)
  let block = builder.static_block(builder.statement_list([]), {
    start: 8,
    end: 16,
  })
  let body = builder.class_body(builder.list([block]), { start: 7, end: 17, })
  let span : @source.Span = { start: 0, end: 17, }
  let declared = builder.class_declaration(Some(name), None, body, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([declared]), span),
  )
  tree.validate()
  assert_eq(tree.kind(block), StaticBlock)
  assert_eq(tree.child_count(block), 0)
  assert_eq(tree.extras_count(), 2)
}

///|
test "native class stores name zero and its body without a class extras record" {
  let source = @source.SourceText(
    b"class C{}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let name = builder.identifier({ start: 6, end: 7, }, role=Binding)
  let body = builder.class_body(builder.list([]), { start: 7, end: 9, })
  let span : @source.Span = { start: 0, end: 9, }
  let declared = builder.class_declaration(Some(name), None, body, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([declared]), span),
  )
  tree.validate()
  assert_eq(name.raw(), 0U)
  assert_eq(tree.data(declared), ClassDeclaration(Some(name), None, body))
  assert_eq(tree.child_at(declared, 0), name)
  assert_eq(tree.child_at(declared, 1), body)
  assert_eq(tree.extras_count(), 1)
}
```

```mbt check
///|
test "typed native getter uses existing property and anonymous function schema" {
  let source = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(source)
  let key = builder.identifier(span, role=Name)
  let empty = builder.list([])
  let body = builder.block(empty, span)
  let function = builder.function_expression(None, empty, body, span)
  let getter = builder.property(key, function, span, kind=Get)
  let object_node = builder.object_expression(builder.list([getter]), span)
  let statement = builder.expression_statement(object_node, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([statement]), span),
  )
  tree.validate()
  assert_eq(
    tree.data(getter),
    ObjectProperty(key, function, Get, false, false, false),
  )
  assert_eq(tree.child_at(getter, 1), function)
}
```

```mbt check
///|
test "build a checked native block statement list with child zero" {
  let source = @source.SourceText(
    b"{;a;}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let empty = builder.empty_statement({ start: 1, end: 2, })
  let name = builder.identifier({ start: 2, end: 3, })
  let statement = builder.expression_statement(name, { start: 2, end: 4, })
  let body = builder.statement_list([empty, statement])
  let block = builder.block(body, { start: 0, end: 5, })
  let root = builder.program(builder.statement_list([block]), {
    start: 0,
    end: 5,
  })
  let tree = builder.finish(root)
  assert_eq(tree.child_at(block, 0).raw(), 0U)
  assert_true(tree.kind(block).is_statement_list_item())
  tree.validate()
}
```

```mbt check
///|
test "build an anonymous native function with body child zero" {
  let source = @source.SourceText(
    b"function(){}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let parameters = builder.list([])
  let body = builder.block(builder.statement_list([]), { start: 10, end: 12, })
  let function = builder.function_expression(None, parameters, body, {
    start: 0,
    end: 12,
  })
  assert_eq(builder.flags(function), 0U)
  let statement = builder.expression_statement(function, { start: 0, end: 12, })
  let tree = builder.finish(
    builder.program(builder.statement_list([statement]), { start: 0, end: 12, }),
  )
  tree.validate()
  assert_eq(tree.kind(function), @ast.NodeKind::FunctionExpression)
  assert_eq(tree.child_count(function), 1)
  assert_eq(tree.child_at(function, 0).raw(), 0U)
  assert_eq(builder.data(function), tree.data(function))
}
```

```mbt check
///|
test "transactionally build a native expression arrow" {
  let source = @source.SourceText(
    b"x=>x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let checkpoint = builder.checkpoint()
  let parameter = builder.identifier({ start: 0, end: 1, }, role=Binding)
  let nested = builder.checkpoint()
  builder.recover_node(parameter, span={ start: 0, end: 4, })
  builder.rewind(nested)
  assert_eq(builder.span(parameter), { start: 0, end: 1, })
  let reference = builder.identifier({ start: 3, end: 4, })
  let arrow = builder.arrow_function(
    builder.list([parameter]),
    reference,
    { start: 0, end: 4, },
    expression_body=true,
  )
  builder.preflight_checkpoint(checkpoint, latest=true)
  builder.commit(checkpoint)
  let statement = builder.expression_statement(arrow, { start: 0, end: 4, })
  let tree = builder.finish(
    builder.program(builder.statement_list([statement]), { start: 0, end: 4, }),
  )
  assert_eq(tree.flags(arrow), @ast.ARROW_EXPRESSION_BODY)
  tree.validate()
}
```

```mbt check
///|
test "native suspension projections preserve child zero and an absent yield operand" {
  let source = @source.SourceText(
    b"yield await x;yield;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let value = builder.identifier({ start: 12, end: 13, })
  let awaited = builder.await_expression(value, { start: 6, end: 13, })
  let yielded = builder.yield_expression(Some(awaited), { start: 0, end: 13, })
  let bare = builder.yield_expression(None, { start: 14, end: 19, })
  let tree = builder.finish(
    builder.program(builder.list([yielded, bare]), { start: 0, end: 20, }),
  )
  tree.validate()
  assert_eq(value.raw(), 0U)
  assert_eq(tree.data(awaited), AwaitExpression(value))
  assert_eq(tree.data(bare), YieldExpression(None, false))
  assert_eq(tree.child_at(yielded, 0), awaited)
  assert_eq(tree.child_count(bare), 0)
  assert_eq(tree.extras_count(), 2)
}
```

```mbt check
///|
test "build native try finally while retaining block child zero" {
  let source = @source.SourceText(
    b"try{}finally{}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let body = builder.block(builder.statement_list([]), { start: 3, end: 5, })
  let finalizer = builder.block(builder.statement_list([]), {
    start: 12,
    end: 14,
  })
  let tried = builder.try_statement(body, None, Some(finalizer), {
    start: 0,
    end: 14,
  })
  let tree = builder.finish(
    builder.program(builder.statement_list([tried]), { start: 0, end: 14, }),
  )
  assert_eq(tree.data(tried), TryStatement(body, None, Some(finalizer)))
  assert_eq(tree.child_at(tried, 0).raw(), 0U)
  assert_eq(tree.child_at(tried, 1), finalizer)
  tree.validate()
}
```

```mbt check
///|
test "construct and retain a native AST" {
  let source = @source.SourceText(
    b"const answer = 1 + 2;",
    file_id=@source.FileId::from_index(7).unwrap(),
  )
  let builder = @ast.Builder(source)
  let name = builder.identifier({ start: 6, end: 12, })
  let one = builder.number({ start: 15, end: 16, })
  let two = builder.number({ start: 19, end: 20, })
  let expression = builder.binary(one, two, Add, { start: 15, end: 20, })
  let declaration = builder.declarator(name, Some(expression), {
    start: 6,
    end: 20,
  })
  let statements = builder.variables(Const, builder.list([declaration]), {
    start: 0,
    end: 21,
  })
  let root = builder.program(builder.list([statements]), { start: 0, end: 21, })
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.raw_text(name).to_owned(), b"answer")
  assert_eq(tree.kind(expression), BinaryExpression)
  assert_eq(tree.child_at(expression, 0), one)
}
```

```mbt check
///|
test "construct a typed optional member chain" {
  let source = @source.SourceText(
    b"a?.x;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let object_node = builder.identifier({ start: 0, end: 1, })
  let property = builder.identifier({ start: 3, end: 4, }, role=Name)
  let link = builder.member_access(
    object_node,
    property,
    { start: 0, end: 4, },
    optional=true,
  )
  let chain = builder.chain(link, { start: 0, end: 4, })
  let statement = builder.expression_statement(chain, { start: 0, end: 5, })
  let root = builder.program(builder.list([statement]), { start: 0, end: 5, })
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(
    tree.data(link),
    MemberExpression(object_node, property, false, true),
  )
  assert_eq(tree.child_at(chain, 0), link)
  assert_eq(tree.identifier_role(property), Name)
}
```
