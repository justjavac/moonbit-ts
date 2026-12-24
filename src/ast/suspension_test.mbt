///|
test "await and yield append stable kinds and inline source-order children" {
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
  assert_eq(@ast.NodeKind::ArrowFunctionExpression.id(), 64U)
  assert_eq(@ast.NodeKind::AwaitExpression.id(), 65U)
  assert_eq(@ast.NodeKind::YieldExpression.id(), 66U)
  assert_eq(@ast.NodeKind::from_id(65U), Some(AwaitExpression))
  assert_eq(@ast.NodeKind::from_id(66U), Some(YieldExpression))
  assert_eq(
    @ast.NodeKind::from_id(@ast.NODE_KIND_COUNT.reinterpret_as_uint() + 1U),
    None,
  )
  let input = source(b"x")
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(input, max_extras=0)
  let zero = builder.identifier(span)
  assert_eq(zero.raw(), 0U)
  let awaited = builder.await_expression(zero, span)
  let bare = builder.yield_expression(None, span)
  let yielded = builder.yield_expression(Some(zero), span)
  let delegated = builder.yield_expression(Some(awaited), span, delegate=true)
  let root = builder.program(builder.list([]), span)
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.node_count(), 6)
  assert_eq(tree.extras_count(), 0)
  for
    (id, data, children) in [
      (awaited, @ast.NodeData::AwaitExpression(zero), [zero]),
      (bare, YieldExpression(None, false), []),
      (yielded, YieldExpression(Some(zero), false), [zero]),
      (delegated, YieldExpression(Some(awaited), true), [awaited]),
    ] {
    assert_eq(tree.data(id), data)
    assert_eq(tree.child_count(id), children.length())
    assert_eq(tree.span(id), span)
    for index, child in children {
      assert_eq(tree.child_at(id, index), child)
    }
    expect_error(() => ignore(tree.child_at(id, -1)), InvalidRange)
    expect_error(
      () => ignore(tree.child_at(id, children.length())),
      InvalidRange,
    )
  }
}

///|
test "suspension builders preflight missing operands flags references and capacity" {
  let input = source(b"x")
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(input, max_nodes=3, max_extras=0)
  let zero = builder.identifier(span)
  let missing = @ast.NodeId::from_index(100).unwrap()
  expect_error(
    () => ignore(builder.yield_expression(None, span, delegate=true)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.await_expression(missing, span)),
    InvalidNode(missing),
  )
  expect_error(
    () => ignore(builder.yield_expression(Some(missing), span)),
    InvalidNode(missing),
  )
  expect_error(
    () => ignore(builder.await_expression(zero, span, flags=@ast.ASYNC)),
    InvalidFlags(@ast.ASYNC),
  )
  expect_error(
    () => ignore(builder.yield_expression(None, span, flags=@ast.GENERATOR)),
    InvalidFlags(@ast.GENERATOR),
  )
  let awaited = builder.await_expression(zero, span)
  assert_eq(awaited.raw(), 1U)
  let root = builder.program(builder.list([]), span)
  let tree = builder.finish(root)
  assert_eq(tree.node_count(), 3)
  assert_eq(tree.extras_count(), 0)
  expect_error(
    () => ignore(builder.await_expression(zero, span)),
    FrozenBuilder,
  )
  expect_error(
    () => ignore(builder.yield_expression(None, span)),
    FrozenBuilder,
  )
  let limited = @ast.Builder(input, max_nodes=1)
  let id = limited.identifier(span)
  expect_error(() => ignore(limited.await_expression(id, span)), CapacityLimit)
  expect_error(
    () => ignore(limited.yield_expression(None, span)),
    CapacityLimit,
  )
  let empty = @ast.Builder(input, max_nodes=2)
  expect_error(
    () => ignore(empty.yield_expression(None, { start: -1, end: 0, })),
    InvalidSpan({ start: -1, end: 0, }),
  )
}

///|
test "suspension nodes rewind with their owner while published snapshots stay owning" {
  let input = source(b"x")
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(input)
  let name = builder.identifier(span)
  let checkpoint = builder.checkpoint()
  ignore(builder.await_expression(name, span))
  ignore(builder.yield_expression(Some(name), span, delegate=true))
  builder.rewind(checkpoint)
  let bare = builder.yield_expression(None, span)
  assert_eq(bare.raw(), 1U)
  let tree = builder.finish(builder.program(builder.list([bare]), span))
  tree.validate()
  let revised = input.revise(b"y").unwrap()
  let other = @ast.Builder(revised)
  let other_name = other.identifier(span)
  let other_await = other.await_expression(other_name, span)
  let next = other.finish(other.program(other.list([other_await]), span))
  next.validate()
  assert_eq(tree.data(bare), YieldExpression(None, false))
  assert_eq(tree.source().bytes(), b"x")
  assert_eq(next.source().bytes(), b"y")
}
