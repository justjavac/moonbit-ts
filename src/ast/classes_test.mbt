///|
test "classes append stable direct IDs nullable zero and source-order children without extras records" {
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
  for
    (kind, raw) in [
      (@ast.NodeKind::ClassDeclaration, 67U),
      (ClassExpression, 68U),
      (ClassBody, 69U),
    ] {
    assert_eq(kind.id(), raw)
    assert_eq(@ast.NodeKind::from_id(raw), Some(kind))
  }
  assert_eq(@ast.NodeKind::YieldExpression.id(), 66U)
  assert_eq(
    @ast.NodeKind::from_id(@ast.NODE_KIND_COUNT.reinterpret_as_uint() + 1U),
    None,
  )
  assert_true(@ast.NodeKind::ClassDeclaration.is_statement_list_item())
  assert_false(@ast.NodeKind::ClassExpression.is_statement_list_item())
  assert_false(@ast.NodeKind::ClassBody.is_statement_list_item())
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(source(b"x"), max_extras=0)
  let name = builder.identifier(span, role=Binding)
  assert_eq(name.raw(), 0U)
  let body = builder.class_body(builder.list([]), span)
  let anonymous = builder.class_expression(None, None, body, span)
  let named = builder.class_expression(Some(name), None, body, span)
  let derived = builder.class_expression(None, Some(name), body, span)
  let declared = builder.class_declaration(Some(name), Some(name), body, span)
  let root = builder.program(builder.list([]), span)
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.extras_count(), 0)
  assert_eq(tree.data(anonymous), ClassExpression(None, None, body))
  assert_eq(tree.data(declared), ClassDeclaration(Some(name), Some(name), body))
  for
    (id, children) in [
      (body, []),
      (anonymous, [body]),
      (named, [name, body]),
      (derived, [name, body]),
      (declared, [name, name, body]),
    ] {
    assert_eq(tree.child_count(id), children.length())
    for index, child in children {
      assert_eq(tree.child_at(id, index), child)
    }
    expect_error(() => ignore(tree.child_at(id, -1)), InvalidRange)
    expect_error(
      () => ignore(tree.child_at(id, children.length())),
      InvalidRange,
    )
  }
  expect_error(
    () => ignore(builder.class_expression(None, None, body, span)),
    FrozenBuilder,
  )
}

///|
test "class builder preflight rejects malformed kinds flags ranges and budgets without appending" {
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(source(b"x"), max_nodes=7)
  let number = builder.number(span)
  let name = builder.identifier(span, role=Binding)
  let block = builder.block(builder.list([]), span)
  let body = builder.class_body(builder.list([]), span)
  let missing = @ast.NodeId::from_index(100).unwrap()
  expect_error(
    () => ignore(builder.class_declaration(Some(number), None, body, span)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.class_expression(None, None, block, span)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.class_expression(None, Some(missing), body, span)),
    InvalidNode(missing),
  )
  expect_error(
    () => {
      ignore(builder.class_expression(None, None, body, span, flags=@ast.ASYNC))
    },
    InvalidFlags(@ast.ASYNC),
  )
  let invalid = @ast.IndexRange::checked(100, 1, 101).unwrap()
  expect_error(() => ignore(builder.class_body(invalid, span)), InvalidRange)
  let expression_members = builder.list([name])
  expect_error(
    () => ignore(builder.class_body(expression_members, span)),
    InvalidPayload,
  )
  let error = builder.error_node(span)
  assert_eq(error.raw(), 4U)
  let errors = builder.list([error])
  expect_error(() => ignore(builder.class_body(errors, span)), InvalidPayload)
  let recovered = builder.class_body(errors, span, flags=@ast.RECOVERED)
  assert_eq(recovered.raw(), 5U)
  let root = builder.program(builder.list([]), span)
  expect_error(
    () => ignore(builder.class_expression(None, None, body, span)),
    CapacityLimit,
  )
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.child_at(recovered, 0), error)
}
