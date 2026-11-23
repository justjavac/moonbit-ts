///|
test "field storage validates reserved bits noncomputed key kinds and postorder edges" {
  let source = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let span : @source.Span = { start: 0, end: 1, }
  let builder = Builder(source)
  let key = builder.identifier(span, role=Name)
  let boolean = builder.boolean_literal(true, span)
  let field = builder.property_definition(key, Some(boolean), span)
  let body = builder.class_body(builder.list([field]), span)
  let declared = builder.class_declaration(None, None, body, span)
  let tree = builder.finish(builder.program(builder.list([declared]), span))
  tree.validate()
  let index = field.raw().reinterpret_as_int()
  let original = tree.hot[index]
  for
    (p0, p1, p2, error) in [
      (key.raw(), boolean.raw(), 4U, AstError::InvalidPayload),
      (boolean.raw(), NULL_NODE, 0U, InvalidPayload),
      (NULL_NODE, NULL_NODE, 0U, InvalidNode(NodeId(NULL_NODE))),
      (tree.root().raw(), NULL_NODE, 1U, InvalidNode(tree.root())),
      (key.raw(), tree.root().raw(), 0U, InvalidNode(tree.root())),
    ] {
    tree.hot[index] = { ..original, p0, p1, p2, }
    expect_invalid_tree(tree, error)
    tree.hot[index] = original
    tree.validate()
  }
  tree.hot[index] = {
    ..original,
    kind_flags: original.kind_flags | (ASYNC << 16),
  }
  expect_invalid_tree(tree, InvalidFlags(ASYNC))
  tree.hot[index] = original
  let body_index = body.raw().reinterpret_as_int()
  let original_body = tree.hot[body_index]
  let offset = original_body.p0.reinterpret_as_int()
  let original_child = tree.extras[offset]
  tree.extras[offset] = key.raw()
  expect_invalid_tree(tree, InvalidPayload)
  tree.extras[offset] = original_child
  tree.validate()
}
