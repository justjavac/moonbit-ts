///|
test "Program reserved bits and unknown source goal reject before projecting metadata" {
  let source = @source.SourceText(
    b"",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = Builder(source, max_nodes=1, max_extras=0)
  let root = builder.program(builder.statement_list([]), { start: 0, end: 0, })
  let tree = builder.finish(root)
  let index = root.raw().reinterpret_as_int()
  let original = tree.hot[index]
  assert_eq(original.p2, 0U)
  let invalid = [3U, 7U, 11U, 15U, 16U, 31U, 0x10000U, 0xffffffffU]
  let mut rejected = 0
  for word in invalid {
    tree.hot[index] = { ..original, p2: word, }
    expect_invalid_tree(tree, InvalidPayload)
    for mode in 0..<3 {
      try {
        match mode {
          0 => ignore(tree.data(root))
          1 => ignore(tree.lang())
          _ => ignore(tree.source_type())
        }
      } catch {
        AstError::InvalidPayload => ()
        error => fail("unexpected corrupted Program error \{Repr(error)}")
      } noraise {
        _ => fail("invalid Program metadata was projected")
      }
      rejected += 1
    }
  }
  tree.hot[index] = original
  tree.validate()
  assert_eq(tree.lang(), JavaScript)
  assert_eq(tree.source_type(), Module)
  assert_eq(rejected, 24)
  println("program-root-corruption words=8 projections=24")
}
