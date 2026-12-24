///|
test "static block schema appends one stable kind and keeps statement NodeId zero" {
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
  assert_eq(@ast.NodeKind::StaticBlock.id(), 72U)
  assert_eq(@ast.NodeKind::from_id(72U), Some(StaticBlock))
  assert_eq(
    @ast.NodeKind::from_id(@ast.NODE_KIND_COUNT.reinterpret_as_uint() + 1U),
    None,
  )
  assert_eq(@ast.NodeKind::MethodDefinition.id(), 71U)
  assert_false(@ast.NodeKind::StaticBlock.is_statement_list_item())
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(source(b"x"))
  let statement = builder.empty_statement(span)
  assert_eq(statement.raw(), 0U)
  let statements = builder.statement_list([statement])
  let block = builder.static_block(statements, span)
  assert_eq(builder.data(block), StaticBlock(statements))
  assert_eq(builder.list([]).start(), 1)
  let empty = builder.static_block(builder.statement_list([]), span)
  let body = builder.class_body(builder.list([block, empty]), span)
  let declared = builder.class_declaration(None, None, body, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([declared]), span),
  )
  tree.validate()
  assert_eq(tree.node_count(), 6)
  assert_eq(tree.extras_count(), 4)
  assert_eq(tree.child_count(block), 1)
  assert_eq(tree.child_at(block, 0), statement)
  assert_eq(tree.child_count(empty), 0)
  assert_eq(tree.child_at(body, 0), block)
  assert_eq(tree.child_at(body, 1), empty)
  expect_error(() => ignore(tree.child_at(block, -1)), InvalidRange)
  expect_error(() => ignore(tree.child_at(block, 1)), InvalidRange)
  expect_error(() => ignore(tree.child_at(empty, 0)), InvalidRange)
  expect_error(
    () => ignore(builder.static_block(statements, span)),
    FrozenBuilder,
  )
}

///|
test "static block builder rejects nonstatement children reserved flags and capacity without writes" {
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(source(b"x"))
  let identifier = builder.identifier(span)
  let bad_list = builder.list([identifier])
  let empty = builder.list([])
  expect_error(
    () => ignore(builder.static_block(bad_list, span)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.static_block(empty, span, flags=@ast.ASYNC)),
    InvalidFlags(@ast.ASYNC),
  )
  let bad_span : @source.Span = { start: 0, end: 2, }
  expect_error(
    () => ignore(builder.static_block(empty, bad_span)),
    InvalidSpan(bad_span),
  )
  let block = builder.static_block(empty, span)
  assert_eq(block.raw(), 1U)
  expect_error(() => ignore(builder.statement_list([block])), InvalidPayload)
  expect_error(
    () => ignore(builder.static_block(builder.list([block]), span)),
    InvalidPayload,
  )
  let limited = @ast.Builder(source(b"x"), max_nodes=1)
  let first = limited.static_block(limited.list([]), span)
  assert_eq(first.raw(), 0U)
  expect_error(
    () => ignore(limited.static_block(limited.list([]), span)),
    CapacityLimit,
  )
}
