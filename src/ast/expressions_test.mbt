///|
test "v2 expression fields lists and source-order projections survive publication" {
  let input = source(b"a b #p true false null 1n /x/g `q${a}r` ``")
  let whole : @source.Span = { start: 0, end: input.length(), }
  let builder = @ast.Builder(input, node_capacity=64, extras_capacity=128)
  let a = builder.identifier({ start: 0, end: 1, })
  let b = builder.identifier({ start: 2, end: 3, }, role=Binding)
  let key = builder.identifier({ start: 0, end: 1, }, role=Name)
  let private = builder.private_identifier({ start: 4, end: 6, })
  let yes = builder.boolean_literal(true, { start: 7, end: 11, })
  let no = builder.boolean_literal(false, { start: 12, end: 17, })
  let null = builder.null_literal({ start: 18, end: 22, })
  let bigint = builder.bigint_literal({ start: 23, end: 25, })
  let regexp = builder.regexp_literal({ start: 27, end: 28, }, 2U, {
    start: 26,
    end: 30,
  })
  let this_value = builder.this_expression(whole)
  let super_value = builder.super_expression(whole)
  let negated = builder.unary(a, Negate, whole)
  let update = builder.update(a, Increment, whole)
  let postfix = builder.update(b, Decrement, whole, prefix=false)
  let logical = builder.logical(a, b, Nullish, whole)
  let assigned = builder.assignment(a, b, whole, operator=AddAssign)
  let conditional = builder.conditional(yes, a, b, whole)
  let values = builder.list([a, b])
  let sequence = builder.sequence(values, whole)
  let member_link = builder.member_access(a, private, whole, optional=true)
  let computed = builder.member_access(a, yes, whole, computed=true)
  let new_value = builder.new_expression(a, values, whole)
  let chain = builder.chain(member_link, whole)
  let hole = builder.array_hole({ start: 11, end: 11, })
  let spread = builder.spread(b, whole)
  let elements = builder.list([hole, a, spread])
  let array = builder.array_expression(elements, whole)
  let property = builder.property(key, a, whole, shorthand=true)
  let getter = builder.property(
    key,
    b,
    whole,
    kind=Get,
    is_method=true,
    computed=true,
  )
  let setter = builder.property(key, b, whole, kind=Set)
  let properties = builder.list([property, getter, setter, spread])
  let object_value = builder.object_expression(properties, whole)
  let head = builder.template_element({ start: 32, end: 33, }, Head, {
    start: 31,
    end: 35,
  })
  let tail = builder.template_element(
    { start: 37, end: 38, },
    Tail,
    { start: 36, end: 39, },
    invalid_escape=true,
  )
  let expression = builder.identifier({ start: 35, end: 36, })
  let quasis = builder.list([head, tail])
  let expressions = builder.list([expression])
  let template = builder.template_literal(quasis, expressions, {
    start: 31,
    end: 39,
  })
  let empty = builder.template_element(
    { start: 41, end: 41, },
    NoSubstitution,
    { start: 40, end: 42, },
  )
  let empty_quasis = builder.list([empty])
  let empty_expressions = builder.list([])
  let empty_template = builder.template_literal(
    empty_quasis,
    empty_expressions,
    { start: 40, end: 42, },
  )
  let tagged = builder.tagged_template(a, template, whole)
  let imported = builder.import_expression(a, Some(object_value), whole)
  let bare_import = builder.import_expression(a, None, whole)
  let meta = builder.meta_property(key, b, whole)
  let expected : Array[(@ast.NodeId, @ast.NodeData, Array[@ast.NodeId])] = [
    (private, PrivateIdentifier({ start: 4, end: 6, }), []),
    (yes, BooleanLiteral(true), []),
    (no, BooleanLiteral(false), []),
    (null, NullLiteral, []),
    (bigint, BigIntLiteral({ start: 23, end: 25, }), []),
    (regexp, RegExpLiteral({ start: 27, end: 28, }, 2U), []),
    (this_value, ThisExpression, []),
    (super_value, SuperExpression, []),
    (negated, UnaryExpression(a, Negate), [a]),
    (update, UpdateExpression(a, Increment, true), [a]),
    (postfix, UpdateExpression(b, Decrement, false), [b]),
    (logical, LogicalExpression(a, b, Nullish), [a, b]),
    (assigned, AssignmentExpression(a, b, AddAssign), [a, b]),
    (conditional, ConditionalExpression(yes, a, b), [yes, a, b]),
    (sequence, SequenceExpression(values), [a, b]),
    (member_link, MemberExpression(a, private, false, true), [a, private]),
    (computed, MemberExpression(a, yes, true, false), [a, yes]),
    (new_value, NewExpression(a, values, true), [a, a, b]),
    (chain, ChainExpression(member_link), [member_link]),
    (hole, ArrayHole, []),
    (array, ArrayExpression(elements), [hole, a, spread]),
    (property, ObjectProperty(key, a, Init, false, true, false), [key, a]),
    (getter, ObjectProperty(key, b, Get, true, false, true), [key, b]),
    (setter, ObjectProperty(key, b, Set, false, false, false), [key, b]),
    (
      object_value,
      ObjectExpression(properties),
      [property, getter, setter, spread],
    ),
    (spread, SpreadElement(b), [b]),
    (head, TemplateElement({ start: 32, end: 33, }, Head, false), []),
    (tail, TemplateElement({ start: 37, end: 38, }, Tail, true), []),
    (template, TemplateLiteral(quasis, expressions), [head, expression, tail]),
    (empty_template, TemplateLiteral(empty_quasis, empty_expressions), [empty]),
    (tagged, TaggedTemplateExpression(a, template), [a, template]),
    (imported, ImportExpression(a, Some(object_value)), [a, object_value]),
    (bare_import, ImportExpression(a, None), [a]),
    (meta, MetaProperty(key, b), [key, b]),
  ]
  let all_nodes = expected.map(item => item.0)
  let root = builder.program(builder.list(all_nodes), whole)
  let tree = builder.finish(root)
  tree.validate()
  for (id, data, children) in expected {
    assert_eq(tree.data(id), data)
    assert_eq(tree.child_count(id), children.length())
    for index, child in children {
      assert_eq(tree.child_at(id, index), child)
    }
    expect_error(
      () => ignore(tree.child_at(id, children.length())),
      InvalidRange,
    )
  }
  assert_eq(tree.identifier_role(a), Reference)
  assert_eq(tree.identifier_role(b), Binding)
  assert_eq(tree.identifier_role(key), Name)
  expect_error(() => ignore(tree.identifier_role(private)), InvalidPayload)
  assert_eq(tree.raw_text(private), b"#p")
  assert_eq(tree.raw_text(bigint), b"1n")
  assert_eq(tree.raw_text(regexp), b"/x/g")
  assert_eq(tree.raw_text(head), b"q")
  assert_eq(tree.raw_text(yes), b"true")
  assert_eq(tree.raw_text(null), b"null")
  assert_true((tree.flags(hole) & @ast.SYNTHETIC) != 0U)
  assert_true(
    tree.reserved_payload_bytes() >= tree.node_count().to_uint64() * 24UL,
  )
}

///|
test "v2 invalid operator positions and typed keys do not mutate published buffers" {
  let input = source(b"a true")
  let builder = @ast.Builder(input)
  let a = builder.identifier({ start: 0, end: 1, })
  let yes = builder.boolean_literal(true, { start: 2, end: 6, })
  let whole : @source.Span = { start: 0, end: 6, }
  let operations : Array[() -> Unit raise @ast.AstError] = [
    () => ignore(builder.binary(a, a, Negate, whole)),
    () => ignore(builder.unary(a, Add, whole)),
    () => ignore(builder.logical(a, a, Multiply, whole)),
    () => ignore(builder.update(a, Void, whole)),
    () => ignore(builder.assignment(a, a, whole, operator=Equal)),
    () => ignore(builder.member_access(a, yes, whole)),
    () => ignore(builder.meta_property(yes, a, whole)),
    () => ignore(builder.tagged_template(a, yes, whole)),
    () => ignore(builder.sequence(builder.list([]), whole)),
    () => ignore(builder.regexp_literal({ start: 0, end: 1, }, 256U, whole)),
  ]
  for operation in operations {
    expect_error(operation, InvalidPayload)
  }
  let root = builder.program(builder.list([a, yes]), whole)
  let tree = builder.finish(root)
  assert_eq(tree.node_count(), 3)
  tree.validate()
  expect_error(
    () => ignore(builder.logical(a, a, LogicalAnd, whole)),
    FrozenBuilder,
  )
}

///|
test "template extras budgets fail atomically and synthetic literal spans stay explicit" {
  let input = source(b"`a${b}c`")
  let builder = @ast.Builder(input, max_extras=3)
  let head = builder.template_element({ start: 1, end: 2, }, Head, {
    start: 0,
    end: 4,
  })
  let value = builder.identifier({ start: 4, end: 5, })
  let tail = builder.template_element({ start: 6, end: 7, }, Tail, {
    start: 5,
    end: 8,
  })
  let quasis = builder.list([head, tail])
  let values = builder.list([value])
  expect_error(
    () => {
      ignore(builder.template_literal(quasis, values, { start: 0, end: 8, }))
    },
    CapacityLimit,
  )
  let root = builder.program(quasis, { start: 0, end: 8, })
  let tree = builder.finish(root)
  assert_eq(tree.extras_count(), 3)
  assert_eq(tree.node_count(), 4)
  tree.validate()
  let synthetic = @ast.Builder(source(b""))
  let empty : @source.Span = { start: 0, end: 0, }
  expect_error(
    () => ignore(synthetic.boolean_literal(true, empty)),
    InvalidSpan(empty),
  )
  let yes = synthetic.boolean_literal(true, empty, flags=@ast.SYNTHETIC)
  let null = synthetic.null_literal(empty, flags=@ast.SYNTHETIC)
  let root = synthetic.program(synthetic.list([yes, null]), empty)
  let tree = synthetic.finish(root)
  tree.validate()
}
