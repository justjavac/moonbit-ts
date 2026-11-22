///|
test "function expressions validate cold bounds reserved words and hot metadata" {
  let source = @source.SourceText(
    b"{}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = Builder(source)
  let span : @source.Span = { start: 0, end: 2, }
  let body = builder.block(builder.list([]), span)
  let function = builder.function_expression(None, builder.list([]), body, span)
  let statement = builder.expression_statement(function, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([statement]), span),
  )
  let index = function.raw().reinterpret_as_int()
  let record = tree.hot[index]
  for
    corrupt in [
      { ..record, p0: 0xffffffffU, },
      { ..record, p1: 1U, },
      { ..record, p2: 1U, },
    ] {
    tree.hot[index] = corrupt
    expect_invalid_tree(tree, InvalidPayload)
  }
  tree.hot[index] = record
  let reserved = record.p0.reinterpret_as_int() + 7
  tree.extras[reserved] = 1U
  expect_invalid_tree(tree, InvalidPayload)
  tree.extras[reserved] = 0U
  tree.validate()
}
