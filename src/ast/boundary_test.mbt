///|
test "invalid builder capacities and empty raw literals fail before mutating storage" {
  let input = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  for (nodes, extras) in [(0, 0), (0x10000000, 0), (1, -1), (1, 0x20000000)] {
    expect_error(
      () => ignore(@ast.Builder(input, max_nodes=nodes, max_extras=extras)),
      CapacityLimit,
    )
  }
  expect_error(
    () => ignore(@ast.Builder(input, node_capacity=-1)),
    CapacityLimit,
  )
  expect_error(
    () => ignore(@ast.Builder(input, extras_capacity=-1)),
    CapacityLimit,
  )
  let builder = @ast.Builder(input)
  let empty : @source.Span = { start: 0, end: 0, }
  expect_error(() => ignore(builder.identifier(empty)), InvalidSpan(empty))
  expect_error(() => ignore(builder.number(empty)), InvalidSpan(empty))
  expect_error(() => ignore(builder.string_literal(empty)), InvalidSpan(empty))
  let x = builder.identifier({ start: 0, end: 1, })
  expect_error(
    () => ignore(builder.binary(x, x, Assign, { start: 0, end: 1, })),
    InvalidPayload,
  )
  let outside = @ast.IndexRange::checked(2, 0, 2).unwrap()
  expect_error(
    () => ignore(builder.program(outside, { start: 0, end: 1, })),
    InvalidRange,
  )
  let root = builder.program(builder.list([x]), { start: 0, end: 1, })
  let tree = builder.finish(root)
  assert_eq(tree.node_count(), 2)
  assert_eq(tree.extras_count(), 1)
  expect_error(() => ignore(builder.list([])), FrozenBuilder)
}
