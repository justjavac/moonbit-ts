///|
test "control schema appends six stable kinds without changing earlier IDs" {
  let kinds : Array[@ast.NodeKind] = [
    IfStatement,
    WhileStatement,
    DoWhileStatement,
    ForStatement,
    ForInStatement,
    ForOfStatement,
  ]
  for index, kind in kinds {
    let raw = (index + 42).reinterpret_as_uint()
    assert_eq(kind.id(), raw)
    assert_eq(@ast.NodeKind::from_id(raw), Some(kind))
    assert_true(kind.is_statement_list_item())
  }
  assert_eq(@ast.NodeKind::PrivateIdentifier.id(), 41U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
  assert_eq(@ast.SCHEMA_VERSION, 34U)
}

///|
test "control fields retain source child order optional slots and separate await syntax" {
  let builder = @ast.Builder(source(b"a b c;"))
  let span : @source.Span = { start: 0, end: 6, }
  let a = builder.identifier({ start: 0, end: 1, })
  let b = builder.identifier({ start: 2, end: 3, })
  let c = builder.identifier({ start: 4, end: 5, })
  let body = builder.empty_statement({ start: 5, end: 6, })
  let while_node = builder.while_statement(a, body, span)
  let do_node = builder.do_while_statement(body, b, span)
  let if_node = builder.if_statement(a, while_node, Some(do_node), span)
  let for_node = builder.for_statement(Some(a), Some(b), Some(c), body, span)
  let in_node = builder.for_in_statement(a, b, body, span)
  let of_node = builder.for_of_statement(a, b, body, span, is_await=true)
  let root = builder.program(
    builder.statement_list([
      if_node, while_node, do_node, for_node, in_node, of_node,
    ]),
    span,
  )
  let tree = builder.finish(root)
  assert_eq(tree.data(if_node), IfStatement(a, while_node, Some(do_node)))
  assert_eq(tree.data(while_node), WhileStatement(a, body))
  assert_eq(tree.data(do_node), DoWhileStatement(body, b))
  assert_eq(tree.data(for_node), ForStatement(Some(a), Some(b), Some(c), body))
  assert_eq(tree.data(in_node), ForInStatement(a, b, body))
  assert_eq(tree.data(of_node), ForOfStatement(a, b, body, true))
  assert_eq(tree.flags(of_node), @ast.FOR_AWAIT)
  for
    (id, children) in [
      (if_node, [a, while_node, do_node]),
      (while_node, [a, body]),
      (do_node, [body, b]),
      (for_node, [a, b, c, body]),
      (in_node, [a, b, body]),
      (of_node, [a, b, body]),
    ] {
    assert_eq(tree.child_count(id), children.length())
    for index, child in children {
      assert_eq(tree.child_at(id, index), child)
    }
    expect_error(
      () => ignore(tree.child_at(id, children.length())),
      InvalidRange,
    )
  }
  tree.validate()
}

///|
test "all for optional-slot combinations retain child zero and empty if alternate" {
  for bits in 0..<8 {
    let builder = @ast.Builder(source(b"x;"))
    let span : @source.Span = { start: 0, end: 2, }
    let first = builder.identifier({ start: 0, end: 1, })
    assert_eq(first.raw(), 0U)
    let body = builder.empty_statement({ start: 1, end: 2, })
    let initializer = if (bits & 1) != 0 { Some(first) } else { None }
    let condition = if (bits & 2) != 0 { Some(first) } else { None }
    let update = if (bits & 4) != 0 { Some(first) } else { None }
    let loop_node = builder.for_statement(
      initializer, condition, update, body, span,
    )
    let if_node = builder.if_statement(first, loop_node, None, span)
    let tree = builder.finish(
      builder.program(builder.statement_list([if_node]), span),
    )
    assert_eq(
      tree.data(loop_node),
      ForStatement(initializer, condition, update, body),
    )
    let count = (if initializer is Some(_) { 1 } else { 0 }) +
      (if condition is Some(_) { 1 } else { 0 }) +
      (if update is Some(_) { 1 } else { 0 })
    assert_eq(tree.child_count(loop_node), count + 1)
    for index in 0..<count {
      assert_eq(tree.child_at(loop_node, index).raw(), 0U)
    }
    assert_eq(tree.child_at(loop_node, count), body)
    assert_eq(tree.child_count(if_node), 2)
    assert_eq(tree.extras_count(), 5)
    tree.validate()
  }
}

///|
test "failed control builders append neither hot nodes nor four-word cold prefixes" {
  let builder = @ast.Builder(source(b"x;"))
  let span : @source.Span = { start: 0, end: 2, }
  let name = builder.identifier({ start: 0, end: 1, })
  let body = builder.empty_statement({ start: 1, end: 2, })
  let outside = @ast.NodeId::from_index(99).unwrap()
  let before = builder.list([]).start()
  expect_error(
    () => ignore(builder.for_statement(Some(outside), None, None, body, span)),
    InvalidNode(outside),
  )
  expect_error(
    () => ignore(builder.for_statement(None, None, None, outside, span)),
    InvalidNode(outside),
  )
  expect_error(
    () => ignore(builder.if_statement(name, body, Some(outside), span)),
    InvalidNode(outside),
  )
  expect_error(
    () => {
      ignore(builder.while_statement(name, body, span, flags=@ast.FOR_AWAIT))
    },
    InvalidFlags(@ast.FOR_AWAIT),
  )
  assert_eq(builder.list([]).start(), before)
  let tree = builder.finish(
    builder.program(builder.statement_list([body]), span),
  )
  assert_eq(tree.node_count(), 3)
  assert_eq(tree.extras_count(), 1)
  expect_error(
    () => ignore(builder.for_statement(None, None, None, body, span)),
    FrozenBuilder,
  )
  let limited = @ast.Builder(source(b";"), max_extras=3)
  let empty = limited.empty_statement({ start: 0, end: 1, })
  expect_error(
    () => {
      ignore(
        limited.for_statement(None, None, None, empty, { start: 0, end: 1, }),
      )
    },
    CapacityLimit,
  )
  assert_eq(limited.list([]).start(), 0)
}
