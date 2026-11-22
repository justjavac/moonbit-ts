///|
test "control corpus covers six actual statement kinds and cold for clauses" {
  for groups in [1, 3, 64] {
    let source = @ts.SourceText(
      @frontend.control_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let result = @ts.parse(source, lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    let tree = result.tree
    assert_eq(tree.node_count(), groups * 53 + 1)
    assert_eq(tree.child_count(tree.root()), groups)
    let kinds : Map[UInt32, Unit] = Map([])
    for index in 0..<tree.node_count() {
      kinds[tree.kind(@ts.NodeId::from_index(index).unwrap()).id()] = ()
    }
    for raw in 42..<=47 {
      assert_true(kinds.contains(raw.reinterpret_as_uint()))
    }
    tree.validate()
    for compact in [false, true] {
      let output = @ts.print(tree, comments=result.comments(), compact~)
      let again = @ts.parse(source.revise(output).unwrap(), lang=JavaScript)
      assert_false(again.has_errors())
      assert_eq(again.tree.node_count(), tree.node_count())
      assert_eq(
        @ts.print(again.tree, comments=again.comments(), compact~),
        output,
      )
    }
  }
  assert_true(@frontend.control_corpus(0) is None)
  assert_true(@frontend.control_corpus(1025) is None)
}

///|
test "native observer distinguishes the three nullable for-clause positions" {
  let source = @ts.SourceText(b"x;", file_id=@ts.FileId::from_index(0).unwrap())
  let hashes : Array[UInt64] = []
  for position in 0..<3 {
    let builder = @ts.Builder(source)
    let name = builder.identifier({ start: 0, end: 1, })
    let body = builder.empty_statement({ start: 1, end: 2, })
    let loop_node = builder.for_statement(
      if position == 0 {
        Some(name)
      } else {
        None
      },
      if position == 1 {
        Some(name)
      } else {
        None
      },
      if position == 2 {
        Some(name)
      } else {
        None
      },
      body,
      { start: 0, end: 2, },
    )
    let tree = builder.finish(
      builder.program(builder.statement_list([loop_node]), { start: 0, end: 2, }),
    )
    hashes.push(
      @frontend.checksum(@ts.ParseResult::from_tree(tree, lang=JavaScript)),
    )
  }
  for position in 0..<3 {
    for other in (position + 1)..<3 {
      assert_false(hashes[position] == hashes[other])
    }
  }
}
