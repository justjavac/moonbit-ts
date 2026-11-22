///|
test "facade aliases retain public type method ownership" {
  let file = match @ts.FileId::from_index(0) {
    Some(file) => file
    None => fail("valid file index rejected")
  }
  let text = @ts.SourceText(b"abc"[:], file_id=file)
  assert_eq(text.length(), 3)
  assert_eq(text.file_id().raw(), 0U)
  let node = match @ts.NodeId::from_index(0) {
    Some(node) => node
    None => fail("valid node index rejected")
  }
  let reference = @ts.NodeRef(text, node)
  assert_true(reference.belongs_to(text))
}
