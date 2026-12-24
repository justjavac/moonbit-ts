///|
test "statement-list classification uses all stable kinds without changing their IDs" {
  let ids = [
    9U, 10U, 11U, 12U, 13U, 14U, 15U, 42U, 43U, 44U, 45U, 46U, 47U, 48U, 50U, 52U,
    53U, 54U, 55U, 56U, 57U, 67U, 73U, 78U, 79U, 80U, 120U, 121U, 122U, 123U, 124U,
    129U, 131U, 133U, 135U,
  ]
  for raw in 1..<=@ast.NODE_KIND_COUNT {
    let kind = @ast.NodeKind::from_id(raw.reinterpret_as_uint()).unwrap()
    assert_eq(kind.id(), raw.reinterpret_as_uint())
    assert_eq(kind.is_statement_list_item(), ids.contains(kind.id()))
  }
  assert_true(@ast.NodeKind::from_id(0xffffffffU) is None)
  assert_eq(@ast.SCHEMA_VERSION, 34U)
}

///|
test "checked statement lists retain all existing typed fields and input child order" {
  let input = source(b"f x")
  let builder = @ast.Builder(input)
  let span : @source.Span = { start: 0, end: 3, }
  let name = builder.identifier({ start: 0, end: 1, }, role=Binding)
  let reference = builder.identifier({ start: 2, end: 3, })
  let expression = builder.expression_statement(reference, span)
  let declarator = builder.declarator(name, None, span)
  let declarations = builder.list([declarator])
  let variables = builder.variables(Var, declarations, span)
  let empty = builder.empty_statement(span)
  let block_body = builder.statement_list([empty, expression])
  let block = builder.block(block_body, span)
  let parameters = builder.list([])
  let function = builder.function_declaration(
    Some(name),
    parameters,
    block,
    span,
  )
  let returned = builder.return_statement(Some(reference), span)
  let error = builder.error_node({ start: 3, end: 3, })
  let children = [
    variables, expression, block, function, returned, empty, error,
  ]
  let body = builder.statement_list(children[:])
  let root = builder.program(body, span)
  let tree = builder.finish(root)
  assert_eq(tree.data(root), Program(body, JavaScript, Module))
  assert_eq(tree.data(variables), VariableStatement(Var, declarations))
  assert_eq(tree.data(declarator), VariableDeclarator(name, None))
  assert_eq(tree.data(expression), ExpressionStatement(reference))
  assert_eq(tree.data(block), Block(block_body))
  let no_types = @ast.IndexRange::checked(0, 0, 0).unwrap()
  assert_eq(
    tree.data(function),
    FunctionDeclaration(Some(name), no_types, parameters, None, block),
  )
  assert_eq(tree.data(returned), ReturnStatement(Some(reference)))
  assert_eq(tree.child_count(root), children.length())
  for index, child in children {
    assert_eq(tree.child_at(root, index), child)
    assert_eq(tree.list_at(body, index), child)
  }
  assert_eq(tree.child_at(block, 0), empty)
  assert_eq(tree.child_at(block, 1), expression)
  assert_eq(tree.child_at(function, 0), name)
  assert_eq(tree.child_at(function, 1), block)
  tree.validate()
}

///|
test "checked statement lists preserve child zero and reject mixed lists atomically" {
  let builder = @ast.Builder(source(b"x"))
  let span : @source.Span = { start: 0, end: 1, }
  let empty = builder.empty_statement(span)
  assert_eq(empty.raw(), 0U)
  let identifier = builder.identifier(span)
  let before = builder.list([]).start()
  expect_error(
    () => ignore(builder.statement_list([empty, identifier])),
    InvalidPayload,
  )
  assert_eq(builder.list([]).start(), before)
  let outside = @ast.NodeId::from_index(999).unwrap()
  expect_error(
    () => ignore(builder.statement_list([empty, outside])),
    InvalidNode(outside),
  )
  assert_eq(builder.list([]).start(), before)
  let body = builder.statement_list([empty])
  let tree = builder.finish(builder.program(body, span))
  assert_eq(tree.list_at(body, 0).raw(), 0U)
  assert_eq(tree.extras_count(), 1)
  tree.validate()
  expect_error(() => ignore(builder.statement_list([])), FrozenBuilder)
}

///|
test "statement list capacity rejection leaves an empty range available" {
  let builder = @ast.Builder(source(b";"), max_extras=1)
  let statement = builder.empty_statement({ start: 0, end: 1, })
  expect_error(
    () => ignore(builder.statement_list([statement, statement])),
    CapacityLimit,
  )
  assert_eq(builder.statement_list([]).start(), 0)
  let body = builder.statement_list([statement])
  let tree = builder.finish(builder.program(body, { start: 0, end: 1, }))
  assert_eq(tree.extras_count(), 1)
  tree.validate()
}
