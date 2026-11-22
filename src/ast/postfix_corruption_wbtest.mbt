///|
test "new argument bit and recovered static property are checked after publication" {
  let source = @source.SourceText(
    b"f.",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = Builder(source)
  let span : @source.Span = { start: 0, end: 2, }
  let f = builder.identifier({ start: 0, end: 1, })
  let constructed = builder.new_expression(f, builder.list([f]), span)
  let missing = builder.error_node({ start: 2, end: 2, })
  let property = builder.member_access(f, missing, span, flags=RECOVERED)
  let root = builder.program(builder.list([constructed, property]), span)
  let tree = builder.finish(root)
  tree.validate()
  for (id, bit) in [(constructed, NEW_WITH_ARGUMENTS), (property, RECOVERED)] {
    let index = id.raw().reinterpret_as_int()
    let original = tree.hot[index]
    tree.hot[index] = {
      ..original,
      kind_flags: original.kind_flags ^ (bit << 16),
    }
    expect_invalid_tree(tree, InvalidPayload)
    tree.hot[index] = original
    tree.validate()
  }
}
