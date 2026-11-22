///|
test "resource payload projections and validators reject corrupt kind and pattern records" {
  let source = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = Builder(source)
  let binding = builder.identifier({ start: 0, end: 1, }, role=Binding)
  let pattern = builder.array_pattern(builder.list([binding]), {
    start: 0,
    end: 1,
  })
  let declaration = builder.declarator(pattern, None, { start: 0, end: 1, })
  let statement = builder.variables(Var, builder.list([declaration]), {
    start: 0,
    end: 1,
  })
  let tree = builder.finish(
    builder.program(builder.list([statement]), { start: 0, end: 1, }),
  )
  let index = statement.raw().reinterpret_as_int()
  let record = tree.hot[index]
  for payload in [4U, 5U, 6U, 0U, 0xffffffffU] {
    tree.hot[index] = { ..record, p2: payload, }
    try tree.validate() catch {
      InvalidPayload => ()
      error => fail("wrong resource corruption failure: \{Repr(error)}")
    } noraise {
      _ => fail("corrupt resource declaration accepted")
    }
  }
  tree.hot[index] = record
  tree.validate()
}
