///|
test "type list checks retain the first structural error before child kinds" {
  let source = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = Builder(source)
  let span : @source.Span = { start: 0, end: 1, }
  let name = builder.identifier(span)
  let range = builder.list([name, name])
  let invalid = NodeId::from_index(19).unwrap()
  builder.extras[range.end() - 1] = invalid.raw()
  try builder.union_type(range, span) catch {
    InvalidNode(id) => assert_eq(id, invalid)
    error => raise error
  } noraise {
    _ => fail("type list accepted a missing child")
  }
  builder.extras[range.end() - 1] = NULL_NODE
  try builder.intersection_type(range, span) catch {
    InvalidPayload => ()
    error => raise error
  } noraise {
    _ => fail("type list accepted a null sentinel")
  }
  assert_eq(builder.hot.length(), 1)
  assert_eq(builder.extras.length(), 2)
}
