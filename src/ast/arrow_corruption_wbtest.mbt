///|
test "arrow cold payload rejects names body bits reserved words and bounds" {
  let source = @source.SourceText(
    b"a{}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = Builder(source)
  let span : @source.Span = { start: 0, end: 3, }
  let name = builder.identifier({ start: 0, end: 1, })
  let block = builder.block(builder.list([]), span)
  let arrow = builder.arrow_function(
    builder.list([]),
    block,
    span,
    expression_body=false,
  )
  let tree = builder.finish(builder.program(builder.list([arrow]), span))
  let index = arrow.raw().reinterpret_as_int()
  let record = tree.hot[index]
  for
    corrupt in [
      { ..record, p0: 0xffffffffU, },
      { ..record, p1: 1U, },
      { ..record, p2: 1U, },
      {
        ..record,
        kind_flags: record.kind_flags | (ARROW_EXPRESSION_BODY << 16),
      },
    ] {
    tree.hot[index] = corrupt
    expect_invalid_tree(tree, InvalidPayload)
  }
  tree.hot[index] = record
  let first = record.p0.reinterpret_as_int()
  tree.extras[first] = name.raw()
  expect_invalid_tree(tree, InvalidPayload)
  tree.extras[first] = NULL_NODE
  tree.extras[first + 7] = 1U
  expect_invalid_tree(tree, InvalidPayload)
  tree.extras[first + 7] = 0U
  tree.validate()
}
