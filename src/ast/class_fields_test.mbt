///|
test "field schema preserves earlier IDs nullable NodeId zero and direct children without field extras" {
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
  assert_eq(@ast.NodeKind::PropertyDefinition.id(), 70U)
  assert_eq(@ast.NodeKind::from_id(70U), Some(PropertyDefinition))
  assert_eq(
    @ast.NodeKind::from_id(@ast.NODE_KIND_COUNT.reinterpret_as_uint() + 1U),
    None,
  )
  assert_eq(@ast.NodeKind::ClassDeclaration.id(), 67U)
  assert_eq(@ast.NodeKind::ClassBody.id(), 69U)
  assert_false(@ast.NodeKind::PropertyDefinition.is_statement_list_item())
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(source(b"x"))
  let value = builder.identifier(span)
  assert_eq(value.raw(), 0U)
  let key = builder.identifier(span, role=Name)
  let fields : Array[@ast.NodeId] = []
  for computed in [false, true] {
    for is_static in [false, true] {
      for initializer in [None, Some(value)] {
        let id = builder.property_definition(
          key,
          initializer,
          span,
          computed~,
          is_static~,
        )
        assert_eq(builder.list([]).start(), 0)
        assert_eq(
          builder.data(id),
          PropertyDefinition(key, initializer, computed, is_static),
        )
        fields.push(id)
      }
    }
  }
  let body = builder.class_body(builder.list(fields[:]), span)
  let declared = builder.class_declaration(Some(key), None, body, span)
  let tree = builder.finish(builder.program(builder.list([declared]), span))
  tree.validate()
  assert_eq(tree.extras_count(), fields.length() + 1)
  for index, id in fields {
    assert_eq(tree.child_at(body, index), id)
    assert_eq(tree.child_at(id, 0), key)
    let initialized = (index & 1) != 0
    assert_eq(tree.child_count(id), if initialized { 2 } else { 1 })
    if initialized {
      assert_eq(tree.child_at(id, 1), value)
    }
    expect_error(() => ignore(tree.child_at(id, -1)), InvalidRange)
    expect_error(
      () => ignore(tree.child_at(id, tree.child_count(id))),
      InvalidRange,
    )
  }
  expect_error(
    () => ignore(builder.property_definition(key, None, span)),
    FrozenBuilder,
  )
}

///|
test "field builder checks child kind IDs flags spans and node budget before append" {
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(source(b"x"), max_nodes=10)
  let key = builder.identifier(span, role=Name)
  let boolean = builder.boolean_literal(true, span)
  let error = builder.error_node(span)
  let missing = @ast.NodeId::from_index(100).unwrap()
  expect_error(
    () => ignore(builder.property_definition(boolean, None, span)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.property_definition(error, None, span)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.property_definition(missing, None, span)),
    InvalidNode(missing),
  )
  expect_error(
    () => ignore(builder.property_definition(key, Some(missing), span)),
    InvalidNode(missing),
  )
  expect_error(
    () => ignore(builder.property_definition(key, None, span, flags=@ast.ASYNC)),
    InvalidFlags(@ast.ASYNC),
  )
  let invalid_span : @source.Span = { start: 0, end: 2, }
  expect_error(
    () => ignore(builder.property_definition(key, None, invalid_span)),
    InvalidSpan(invalid_span),
  )
  let computed = builder.property_definition(
    boolean,
    Some(key),
    span,
    computed=true,
  )
  assert_eq(computed.raw(), 3U)
  let recovered = builder.property_definition(
    error,
    Some(error),
    span,
    flags=@ast.RECOVERED,
  )
  let private = builder.private_identifier(span)
  let private_field = builder.property_definition(
    private,
    None,
    span,
    is_static=true,
  )
  let body = builder.class_body(
    builder.list([computed, recovered, private_field]),
    span,
  )
  let declared = builder.class_declaration(None, None, body, span)
  let tree = builder.finish(builder.program(builder.list([declared]), span))
  tree.validate()
  assert_eq(tree.node_count(), 10)
  assert_eq(
    tree.data(recovered),
    PropertyDefinition(error, Some(error), false, false),
  )
  let limited = @ast.Builder(source(b"x"), max_nodes=1)
  let one = limited.identifier(span)
  expect_error(
    () => ignore(limited.property_definition(one, None, span)),
    CapacityLimit,
  )
}
