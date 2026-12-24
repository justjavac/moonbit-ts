///|
test "object methods reuse existing property bits and eight word anonymous function records" {
  let builder = @ast.Builder(source(b"x v"))
  let span : @source.Span = { start: 0, end: 3, }
  let base = builder.super_expression({ start: 0, end: 1, })
  assert_eq(base.raw(), 0U)
  let key = builder.identifier({ start: 0, end: 1, }, role=Name)
  let parameter = builder.identifier({ start: 2, end: 3, }, role=Binding)
  let empty = builder.list([])
  let body = builder.block(builder.statement_list([]), span)
  let properties : Array[@ast.NodeId] = []
  let expected : Array[(@ast.PropertyKind, Bool, UInt32)] = [
    (Init, true, @ast.ASYNC | @ast.GENERATOR),
    (Get, false, 0U),
    (Set, false, 0U),
  ]
  for (kind, is_method, flags) in expected {
    let parameters = if kind == Set { builder.list([parameter]) } else { empty }
    let before = builder.list([]).start()
    let value = builder.function_expression(
      None,
      parameters,
      body,
      span,
      flags~,
    )
    assert_eq(builder.list([]).start(), before + 8)
    let before = builder.list([]).start()
    let property = builder.property(
      key,
      value,
      span,
      kind~,
      is_method~,
      computed=true,
    )
    assert_eq(builder.list([]).start(), before)
    assert_eq(
      builder.data(property),
      ObjectProperty(key, value, kind, is_method, false, true),
    )
    assert_eq(
      builder.data(value),
      FunctionExpression(None, empty, parameters, None, body),
    )
    properties.push(property)
  }
  let object_node = builder.object_expression(builder.list(properties), span)
  let statement = builder.expression_statement(object_node, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([statement]), span),
  )
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
  assert_eq(@ast.NodeKind::SuperExpression.id(), 22U)
  assert_eq(@ast.NodeKind::ObjectProperty.id(), 34U)
  assert_eq(@ast.NodeKind::FunctionExpression.id(), 63U)
  assert_eq(tree.data(base), SuperExpression)
  assert_eq(tree.child_count(base), 0)
  for property in properties {
    assert_eq(tree.child_count(property), 2)
    assert_eq(tree.child_at(property, 0), key)
    let value = tree.child_at(property, 1)
    assert_eq(tree.child_at(value, tree.child_count(value) - 1), body)
  }
  tree.validate()
}
