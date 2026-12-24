///|
test "function expressions append a stable kind with shared nullable cold fields" {
  let builder = @ast.Builder(source(b"f a b r"))
  let span : @source.Span = { start: 0, end: 7, }
  let name = builder.identifier({ start: 0, end: 1, }, role=Binding)
  let parameter = builder.identifier({ start: 2, end: 3, }, role=Binding)
  let type_parameter = builder.identifier({ start: 4, end: 5, })
  let return_type = builder.identifier({ start: 6, end: 7, })
  let body = builder.block(builder.statement_list([]), { start: 7, end: 7, })
  let parameters = builder.list([parameter])
  let types = builder.list([type_parameter])
  let flags = @ast.ASYNC | @ast.GENERATOR | @ast.SYNTHETIC
  let expression = builder.function_expression(
    Some(name),
    parameters,
    body,
    span,
    type_parameters=types,
    return_type~,
    flags~,
  )
  let declaration = builder.function_declaration(
    Some(name),
    parameters,
    body,
    span,
    type_parameters=types,
    return_type~,
    flags~,
  )
  let statement = builder.expression_statement(expression, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([declaration, statement]), span),
  )
  tree.validate()
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
  assert_eq(@ast.NodeKind::FunctionExpression.id(), 63U)
  assert_eq(@ast.NodeKind::from_id(63U), Some(FunctionExpression))
  assert_eq(@ast.NodeKind::FunctionDeclaration.id(), 12U)
  assert_eq(@ast.NodeKind::PatternProperty.id(), 62U)
  assert_false(@ast.NodeKind::FunctionExpression.is_statement_list_item())
  assert_eq(
    tree.data(expression),
    FunctionExpression(Some(name), types, parameters, Some(return_type), body),
  )
  assert_eq(
    tree.data(declaration),
    FunctionDeclaration(Some(name), types, parameters, Some(return_type), body),
  )
  assert_eq(builder.data(expression), tree.data(expression))
  assert_eq(builder.flags(expression), flags)
  assert_eq(tree.flags(expression), flags)
  let children = [name, type_parameter, parameter, return_type, body]
  assert_eq(tree.child_count(expression), children.length())
  for index, child in children {
    assert_eq(tree.child_at(expression, index), child)
  }
  expect_error(
    () => ignore(tree.child_at(expression, children.length())),
    InvalidRange,
  )
  expect_error(
    () => ignore(builder.function_expression(None, parameters, body, span)),
    FrozenBuilder,
  )
}

///|
test "anonymous functions preserve body child zero and reject statement-list placement" {
  let builder = @ast.Builder(source(b"{}"))
  let span : @source.Span = { start: 0, end: 2, }
  let empty = builder.list([])
  let body = builder.block(empty, span)
  assert_eq(body.raw(), 0U)
  let expression = builder.function_expression(None, empty, body, span)
  let before = builder.list([]).start()
  expect_error(
    () => ignore(builder.statement_list([expression])),
    InvalidPayload,
  )
  assert_eq(builder.list([]).start(), before)
  let statement = builder.expression_statement(expression, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([statement]), span),
  )
  assert_eq(
    tree.data(expression),
    FunctionExpression(None, empty, empty, None, body),
  )
  assert_eq(tree.child_count(expression), 1)
  assert_eq(tree.child_at(expression, 0).raw(), 0U)
  assert_eq(tree.extras_count(), 9)
  tree.validate()
}

///|
test "function cold records reject invalid flags children and ranges before writing" {
  let builder = @ast.Builder(source(b"x"))
  let span : @source.Span = { start: 0, end: 1, }
  let empty = builder.list([])
  let body = builder.block(empty, span)
  let before = builder.list([]).start()
  expect_error(
    () => {
      ignore(builder.function_expression(None, empty, body, span, flags=16U))
    },
    InvalidFlags(16U),
  )
  let invalid = @ast.NodeId::from_index(999).unwrap()
  expect_error(() => ignore(builder.flags(invalid)), InvalidNode(invalid))
  expect_error(
    () => ignore(builder.function_expression(Some(invalid), empty, body, span)),
    InvalidNode(invalid),
  )
  let range = @ast.IndexRange::checked(10, 1, 11).unwrap()
  expect_error(
    () => ignore(builder.function_expression(None, range, body, span)),
    InvalidRange,
  )
  assert_eq(builder.list([]).start(), before)
}
