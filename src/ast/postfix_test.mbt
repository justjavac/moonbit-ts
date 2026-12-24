///|
test "schema 4 call optional and new parentheses are typed bits without new kinds" {
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
  assert_eq(@ast.NodeKind::CallExpression.id(), 16U)
  assert_eq(@ast.NodeKind::NewExpression.id(), 29U)
  let input = source(b"f x")
  let builder = @ast.Builder(input)
  let span : @source.Span = { start: 0, end: 3, }
  let f = builder.identifier({ start: 0, end: 1, })
  let x = builder.identifier({ start: 2, end: 3, })
  let empty = builder.list([])
  let values = builder.list([x])
  let call = builder.call(f, values, span)
  let optional = builder.call(f, values, span, optional=true)
  let without = builder.new_expression(f, empty, span, has_arguments=false)
  let with_empty = builder.new_expression(f, empty, span)
  let with_values = builder.new_expression(f, values, span)
  expect_error(
    () => ignore(builder.new_expression(f, values, span, has_arguments=false)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.call(f, values, span, flags=@ast.NEW_WITH_ARGUMENTS)),
    InvalidFlags(512U),
  )
  let root = builder.program(
    builder.list([call, optional, without, with_empty, with_values]),
    span,
  )
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.data(call), CallExpression(f, values, false))
  assert_eq(tree.data(optional), CallExpression(f, values, true))
  assert_eq(tree.data(without), NewExpression(f, empty, false))
  assert_eq(tree.data(with_empty), NewExpression(f, empty, true))
  assert_eq(tree.data(with_values), NewExpression(f, values, true))
  assert_eq(tree.flags(optional), @ast.OPTIONAL_CALL)
  assert_eq(tree.flags(with_values), @ast.NEW_WITH_ARGUMENTS)
  assert_eq(tree.flags(without), 0U)
  assert_eq(tree.child_count(optional), 2)
  assert_eq(tree.child_at(optional, 0), f)
  assert_eq(tree.child_at(optional, 1), x)
}

///|
test "a recovered static member explicitly permits its missing ErrorNode property" {
  let builder = @ast.Builder(source(b"f."))
  let f = builder.identifier({ start: 0, end: 1, })
  let missing = builder.error_node({ start: 2, end: 2, })
  let span : @source.Span = { start: 0, end: 2, }
  expect_error(
    () => ignore(builder.member_access(f, missing, span)),
    InvalidPayload,
  )
  let recovered = builder.member_access(f, missing, span, flags=@ast.RECOVERED)
  let root = builder.program(builder.list([recovered]), span)
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.data(recovered), MemberExpression(f, missing, false, false))
  assert_eq(tree.flags(recovered), @ast.RECOVERED)
  assert_eq(tree.child_at(recovered, 1), missing)
}
