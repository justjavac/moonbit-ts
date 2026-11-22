///|
fn control_record() -> (Tree, NodeId) raise {
  let source = @source.SourceText(
    b"x;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = Builder(source)
  let name = builder.identifier({ start: 0, end: 1, })
  let body = builder.empty_statement({ start: 1, end: 2, })
  let node = builder.for_statement(None, Some(name), None, body, {
    start: 0,
    end: 2,
  })
  let root = builder.program(builder.statement_list([node]), {
    start: 0,
    end: 2,
  })
  (builder.finish(root), node)
}

///|
test "for cold-record projection rejects short negative and high-bit offsets" {
  for offset in [2U, 0x80000000U, 0xffffffffU] {
    let (tree, id) = control_record()
    let index = id.raw().reinterpret_as_int()
    let node = tree.hot[index]
    tree.hot[index] = { ..node, p0: offset, }
    try tree.data(id) catch {
      InvalidPayload => ()
      _ => fail("unexpected cold-record error")
    } noraise {
      _ => fail("invalid cold offset was accepted")
    }
  }
}

///|
test "control validation rejects reserved hot words and invalid postorder cold edges" {
  for word in [1, 2] {
    let (tree, id) = control_record()
    let index = id.raw().reinterpret_as_int()
    let node = tree.hot[index]
    tree.hot[index] = if word == 1 {
      { ..node, p1: 1U, }
    } else {
      { ..node, p2: 1U, }
    }
    try tree.validate() catch {
      InvalidPayload => ()
      _ => fail("unexpected reserved-word error")
    } noraise {
      _ => fail("reserved control word was accepted")
    }
  }
  for slot in 0..<4 {
    let (tree, id) = control_record()
    tree.extras[slot] = id.raw()
    try tree.validate() catch {
      InvalidNode(actual) => assert_eq(actual, id)
      _ => fail("unexpected postorder error")
    } noraise {
      _ => fail("self edge was accepted")
    }
  }
}
