///|
test "class method schema preserves IDs and key zero with direct payload and source ordered children" {
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
  assert_eq(@ast.NodeKind::MethodDefinition.id(), 71U)
  assert_eq(@ast.NodeKind::from_id(71U), Some(MethodDefinition))
  assert_eq(
    @ast.NodeKind::from_id(@ast.NODE_KIND_COUNT.reinterpret_as_uint() + 1U),
    None,
  )
  assert_eq(@ast.NodeKind::PropertyDefinition.id(), 70U)
  assert_false(@ast.NodeKind::MethodDefinition.is_statement_list_item())
  for
    (form, id) in [
      (@ast.MethodKind::Method, 0U),
      (Get, 1U),
      (Set, 2U),
      (Constructor, 3U),
    ] {
    assert_eq(form.id(), id)
    assert_eq(@ast.MethodKind::from_id(id), Some(form))
  }
  assert_eq(@ast.MethodKind::from_id(4U), None)
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(source(b"x"))
  let key = builder.identifier(span, role=Name)
  assert_eq(key.raw(), 0U)
  let block = builder.block(builder.list([]), span)
  let function = builder.function_expression(
    None,
    builder.list([]),
    block,
    span,
  )
  let extras = builder.list([]).start()
  assert_eq(extras, 8)
  let methods : Array[@ast.NodeId] = []
  for form in [@ast.MethodKind::Method, Get, Set, Constructor] {
    for computed in [false, true] {
      for is_static in [false, true] {
        if form == Constructor && (computed || is_static) {
          continue
        }
        let element = builder.method_definition(
          key,
          function,
          span,
          kind=form,
          computed~,
          is_static~,
        )
        assert_eq(
          builder.data(element),
          MethodDefinition(key, function, form, computed, is_static),
        )
        assert_eq(builder.list([]).start(), extras)
        methods.push(element)
      }
    }
  }
  assert_eq(methods.length(), 13)
  let body = builder.class_body(builder.list(methods[:]), span)
  let declared = builder.class_declaration(None, None, body, span)
  let tree = builder.finish(builder.program(builder.list([declared]), span))
  tree.validate()
  assert_eq(tree.extras_count(), 8 + methods.length() + 1)
  for index, element in methods {
    assert_eq(tree.child_at(body, index), element)
    assert_eq(tree.child_count(element), 2)
    assert_eq(tree.child_at(element, 0), key)
    assert_eq(tree.child_at(element, 1), function)
    expect_error(() => ignore(tree.child_at(element, -1)), InvalidRange)
    expect_error(() => ignore(tree.child_at(element, 2)), InvalidRange)
  }
  expect_error(
    () => ignore(builder.method_definition(key, function, span)),
    FrozenBuilder,
  )
}

///|
test "method builder rejects bad keys values forms flags and spans atomically with explicit recovered form" {
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(source(b"x"))
  let key = builder.identifier(span, role=Name)
  let boolean = builder.boolean_literal(true, span)
  let block = builder.block(builder.list([]), span)
  let plain = builder.function_expression(None, builder.list([]), block, span)
  let named = builder.function_expression(
    Some(key),
    builder.list([]),
    block,
    span,
  )
  let async_function = builder.function_expression(
    None,
    builder.list([]),
    block,
    span,
    flags=@ast.ASYNC,
  )
  let error = builder.error_node(span)
  let missing = @ast.NodeId::from_index(100).unwrap()
  let extras = builder.list([]).start()
  for key in [boolean, error] {
    expect_error(
      () => ignore(builder.method_definition(key, plain, span)),
      InvalidPayload,
    )
  }
  for value in [key, boolean, block, named] {
    expect_error(
      () => ignore(builder.method_definition(key, value, span)),
      InvalidPayload,
    )
  }
  expect_error(
    () => ignore(builder.method_definition(missing, plain, span)),
    InvalidNode(missing),
  )
  expect_error(
    () => ignore(builder.method_definition(key, missing, span)),
    InvalidNode(missing),
  )
  expect_error(
    () => {
      ignore(
        builder.method_definition(
          key,
          plain,
          span,
          kind=Constructor,
          computed=true,
        ),
      )
    },
    InvalidPayload,
  )
  expect_error(
    () => {
      ignore(
        builder.method_definition(
          key,
          plain,
          span,
          kind=Constructor,
          is_static=true,
        ),
      )
    },
    InvalidPayload,
  )
  for form in [@ast.MethodKind::Get, Set, Constructor] {
    expect_error(
      () => {
        ignore(builder.method_definition(key, async_function, span, kind=form))
      },
      InvalidPayload,
    )
  }
  expect_error(
    () => ignore(builder.method_definition(key, plain, span, flags=@ast.ASYNC)),
    InvalidFlags(@ast.ASYNC),
  )
  let invalid_span : @source.Span = { start: 0, end: 2, }
  expect_error(
    () => ignore(builder.method_definition(key, plain, invalid_span)),
    InvalidSpan(invalid_span),
  )
  assert_eq(builder.list([]).start(), extras)
  let computed = builder.method_definition(boolean, plain, span, computed=true)
  assert_eq(computed.raw(), 7U)
  let recovered = builder.method_definition(
    error,
    async_function,
    span,
    kind=Constructor,
    flags=@ast.RECOVERED,
  )
  let body = builder.class_body(builder.list([computed, recovered]), span)
  let declared = builder.class_declaration(None, None, body, span)
  let tree = builder.finish(builder.program(builder.list([declared]), span))
  tree.validate()
  assert_eq(
    tree.data(recovered),
    MethodDefinition(error, async_function, Constructor, false, false),
  )
  let limited = @ast.Builder(source(b"x"), max_nodes=3)
  let key = limited.identifier(span, role=Name)
  let block = limited.block(limited.list([]), span)
  let function = limited.function_expression(
    None,
    limited.list([]),
    block,
    span,
  )
  expect_error(
    () => ignore(limited.method_definition(key, function, span)),
    CapacityLimit,
  )
}
