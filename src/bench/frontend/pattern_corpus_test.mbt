///|
test "pattern corpus counts typed shapes raw Unicode and both output policies" {
  for groups in [1, 3, 64] {
    let source = @ts.SourceText(
      @frontend.pattern_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    for preserve in [false, true] {
      let result = @ts.parse(
        source,
        lang=JavaScript,
        source_type=Module,
        preserve_parens=preserve,
        tokens=true,
      )
      assert_false(result.has_errors())
      result.tree.validate()
      assert_eq(
        result.tree.node_count(),
        groups * (if preserve { 87 } else { 86 }) + 1,
      )
      assert_eq(result.comments().length(), groups + 1)
      let kinds : Map[UInt32, Unit] = Map([])
      for index in 0..<result.tree.node_count() {
        kinds[result.tree.kind(@ts.NodeId::from_index(index).unwrap()).id()] = ()
      }
      for id in 58U..<=62U {
        assert_true(kinds.contains(id))
      }
      for compact in [false, true] {
        let output = @ts.print(
          result.tree,
          comments=result.comments(),
          compact~,
        )
        let again = @ts.parse(
          source.revise(output).unwrap(),
          lang=JavaScript,
          source_type=Module,
          preserve_parens=preserve,
        )
        assert_false(again.has_errors())
        assert_eq(again.tree.node_count(), result.tree.node_count())
        assert_eq(
          @ts.print(again.tree, comments=again.comments(), compact~),
          output,
        )
      }
    }
  }
  assert_true(@frontend.pattern_corpus(0) is None)
  assert_true(@frontend.pattern_corpus(1025) is None)
}
