///|
test "suspension scalars reject reserved bits absent delegates and invalid children" {
  let input = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let span : @source.Span = { start: 0, end: 1, }
  let builder = Builder(input)
  let name = builder.identifier(span)
  let awaited = builder.await_expression(name, span)
  let yielded = builder.yield_expression(Some(name), span)
  let tree = builder.finish(
    builder.program(builder.list([awaited, yielded]), span),
  )
  for
    (id, p0, p1, p2) in [
      (awaited, name.raw(), 1U, 0U),
      (awaited, name.raw(), 0U, 1U),
      (yielded, name.raw(), 2U, 0U),
      (yielded, name.raw(), 0U, 1U),
      (yielded, NULL_NODE, 1U, 0U),
    ] {
    let index = id.raw().reinterpret_as_int()
    let original = tree.hot[index]
    tree.hot[index] = { kind_flags: original.kind_flags, p0, p1, p2, }
    expect_invalid_tree(tree, InvalidPayload)
    tree.hot[index] = original
    tree.validate()
  }
  for id in [awaited, yielded] {
    let index = id.raw().reinterpret_as_int()
    let original = tree.hot[index]
    tree.hot[index] = { ..original, p0: tree.root().raw(), }
    expect_invalid_tree(tree, InvalidNode(tree.root()))
    tree.hot[index] = original
    tree.validate()
  }
}
