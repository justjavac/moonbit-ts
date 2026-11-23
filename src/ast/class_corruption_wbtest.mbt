///|
test "class storage detects malformed nullable fields body kinds member ranges and forward edges" {
  let source = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let span : @source.Span = { start: 0, end: 1, }
  let builder = Builder(source)
  let name = builder.identifier(span, role=Binding)
  let number = builder.number(span)
  let body = builder.class_body(builder.list([]), span)
  let declared = builder.class_declaration(Some(name), Some(name), body, span)
  let tree = builder.finish(builder.program(builder.list([declared]), span))
  for
    (id, p0, p1, p2, expected) in [
      (declared, number.raw(), name.raw(), body.raw(), AstError::InvalidPayload),
      (declared, name.raw(), name.raw(), name.raw(), InvalidPayload),
      (body, 100U, 1U, 0U, InvalidRange),
      (body, 0U, 0U, 1U, InvalidPayload),
    ] {
    let index = id.raw().reinterpret_as_int()
    let original = tree.hot[index]
    tree.hot[index] = { kind_flags: original.kind_flags, p0, p1, p2, }
    expect_invalid_tree(tree, expected)
    tree.hot[index] = original
    tree.validate()
  }
  let index = declared.raw().reinterpret_as_int()
  let original = tree.hot[index]
  tree.hot[index] = { ..original, p1: tree.root().raw(), }
  expect_invalid_tree(tree, InvalidNode(tree.root()))
  tree.hot[index] = {
    ..original,
    kind_flags: original.kind_flags | (ASYNC << 16),
  }
  expect_invalid_tree(tree, InvalidFlags(ASYNC))
  tree.hot[index] = original
  tree.validate()
}
