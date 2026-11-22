///|
test "validator rejects corrupted ranges, null list elements and forward edges" {
  let input = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = Builder(input)
  let id = builder.identifier({ start: 0, end: 1, })
  let root = builder.program(builder.list([id]), { start: 0, end: 1, })
  let tree = builder.finish(root)
  let root_index = root.raw().reinterpret_as_int()
  let record = tree.hot[root_index]
  tree.hot[root_index] = {
    kind_flags: record.kind_flags,
    p0: 0U,
    p1: 0xffffffffU,
    p2: 0U,
  }
  try tree.validate() catch {
    InvalidRange => ()
    _ => fail("unexpected range validation error")
  } noraise {
    _ => fail("invalid range accepted")
  }
  tree.hot[root_index] = record
  tree.extras[0] = NULL_NODE
  try tree.validate() catch {
    InvalidPayload => ()
    _ => fail("unexpected child validation error")
  } noraise {
    _ => fail("null required child accepted")
  }
  tree.extras[0] = root.raw()
  try tree.validate() catch {
    InvalidNode(_) => ()
    _ => fail("unexpected postorder validation error")
  } noraise {
    _ => fail("forward child accepted")
  }
  tree.extras[0] = id.raw()
  tree.validate()
  assert_false(IndexRange::{ start: 0, len: -1, }.fits(1))
  assert_false(IndexRange::{ start: -1, len: 1, }.fits(1))
}
