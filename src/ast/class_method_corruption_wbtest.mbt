///|
test "method storage validates reserved bits function shape postorder edges and class members" {
  let source = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let span : @source.Span = { start: 0, end: 1, }
  let builder = Builder(source)
  let key = builder.identifier(span, role=Name)
  let boolean = builder.boolean_literal(true, span)
  let block = builder.block(builder.list([]), span)
  let function = builder.function_expression(
    None,
    builder.list([]),
    block,
    span,
  )
  let element = builder.method_definition(key, function, span)
  let body = builder.class_body(builder.list([element]), span)
  let declared = builder.class_declaration(None, None, body, span)
  let tree = builder.finish(builder.program(builder.list([declared]), span))
  tree.validate()
  let index = element.raw().reinterpret_as_int()
  let original = tree.hot[index]
  for
    (p0, p1, p2, error) in [
      (key.raw(), function.raw(), 16U, AstError::InvalidPayload),
      (key.raw(), function.raw(), 7U, InvalidPayload),
      (key.raw(), function.raw(), 11U, InvalidPayload),
      (boolean.raw(), function.raw(), 0U, InvalidPayload),
      (key.raw(), key.raw(), 0U, InvalidPayload),
      (NULL_NODE, function.raw(), 0U, InvalidNode(NodeId(NULL_NODE))),
      (key.raw(), NULL_NODE, 0U, InvalidNode(NodeId(NULL_NODE))),
      (tree.root().raw(), function.raw(), 4U, InvalidNode(tree.root())),
      (key.raw(), tree.root().raw(), 0U, InvalidPayload),
    ] {
    tree.hot[index] = { ..original, p0, p1, p2, }
    expect_invalid_tree(tree, error)
    tree.hot[index] = original
    tree.validate()
  }
  tree.hot[index] = {
    ..original,
    kind_flags: original.kind_flags | (GENERATOR << 16),
  }
  expect_invalid_tree(tree, InvalidFlags(GENERATOR))
  tree.hot[index] = original
  let offset = tree.hot[function.raw().reinterpret_as_int()].p0.reinterpret_as_int()
  tree.extras[offset] = key.raw()
  expect_invalid_tree(tree, InvalidPayload)
  tree.extras[offset] = NULL_NODE
  tree.validate()
  let body_offset = tree.hot[body.raw().reinterpret_as_int()].p0.reinterpret_as_int()
  tree.extras[body_offset] = key.raw()
  expect_invalid_tree(tree, InvalidPayload)
  tree.extras[body_offset] = element.raw()
  tree.validate()
}
