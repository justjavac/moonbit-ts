///|
test "clause corpus covers nine new Module kinds escaped labels and real function frames" {
  for groups in [1, 3, 64] {
    let source = @ts.SourceText(
      @frontend.clause_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let result = @ts.parse(source, lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    assert_eq(result.tree.node_count(), groups * 60 + 1)
    let kinds : Map[UInt32, Unit] = Map([])
    for index in 0..<result.tree.node_count() {
      kinds[result.tree.kind(@ts.NodeId::from_index(index).unwrap()).id()] = ()
    }
    for id in 48..<=57 {
      if id != 52 {
        assert_true(kinds.contains(id.reinterpret_as_uint()))
      }
    }
    assert_true(kinds.contains(12U))
    assert_true(kinds.contains(13U))
    assert_true(
      result.tokens().any(token => (token.flags & @lexer.HAS_ESCAPE) != 0U),
    )
    result.tree.validate()
    for compact in [false, true] {
      let output = @ts.print(result.tree, comments=result.comments(), compact~)
      let again = @ts.parse(source.revise(output).unwrap(), lang=JavaScript)
      assert_false(again.has_errors())
      assert_eq(again.tree.node_count(), result.tree.node_count())
      assert_eq(
        @ts.print(again.tree, comments=again.comments(), compact~),
        output,
      )
    }
  }
  assert_true(@frontend.clause_corpus(0) is None)
  assert_true(@frontend.clause_corpus(1025) is None)
}

///|
test "observer distinguishes a case test from the same child in a default consequent" {
  let source = @ts.SourceText(b"x;", file_id=@ts.FileId::from_index(0).unwrap())
  let hashes : Array[UInt64] = []
  for has_condition in [false, true] {
    let builder = @ts.Builder(source)
    let missing = builder.error_node({ start: 0, end: 0, })
    let name = builder.identifier({ start: 0, end: 1, })
    let clause = builder.switch_case(
      if has_condition {
        Some(missing)
      } else {
        None
      },
      builder.statement_list(if has_condition { [] } else { [missing] }),
      { start: 0, end: 2, },
    )
    let selection = builder.switch_statement(name, builder.list([clause]), {
      start: 0,
      end: 2,
    })
    let tree = builder.finish(
      builder.program(builder.statement_list([selection]), { start: 0, end: 2, }),
    )
    tree.validate()
    hashes.push(
      @frontend.checksum(@ts.ParseResult::from_tree(tree, lang=JavaScript)),
    )
  }
  assert_false(hashes[0] == hashes[1])
}
