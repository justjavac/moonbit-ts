///|
test "static storage validates reserved words ranges list kinds and postorder edges" {
  let source = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let span : @source.Span = { start: 0, end: 1, }
  let builder = Builder(source)
  let name = builder.identifier(span)
  let statement = builder.expression_statement(name, span)
  let block = builder.static_block(builder.statement_list([statement]), span)
  let body = builder.class_body(builder.list([block]), span)
  let declared = builder.class_declaration(None, None, body, span)
  let tree = builder.finish(builder.program(builder.list([declared]), span))
  tree.validate()
  let index = block.raw().reinterpret_as_int()
  let original = tree.hot[index]
  for
    (p0, p1, p2, error) in [
      (original.p0, original.p1, 1U, AstError::InvalidPayload),
      (0xffffffffU, original.p1, 0U, InvalidRange),
      (original.p0, 0xffffffffU, 0U, InvalidRange),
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
  let offset = original.p0.reinterpret_as_int()
  let child = tree.extras[offset]
  tree.extras[offset] = name.raw()
  expect_invalid_tree(tree, InvalidPayload)
  tree.extras[offset] = tree.root().raw()
  expect_invalid_tree(tree, InvalidPayload)
  tree.extras[offset] = declared.raw()
  expect_invalid_tree(tree, InvalidNode(declared))
  tree.extras[offset] = child
  tree.validate()
}
