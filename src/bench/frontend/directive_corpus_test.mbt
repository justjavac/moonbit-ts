///|
test "Script directive corpus constructs exact strict flags and sloppy contexts" {
  for groups in [1, 3, 64] {
    let source = @ts.SourceText(
      @frontend.directive_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    for preserve_parens in [false, true] {
      let result = @ts.parse(
        source,
        lang=JavaScript,
        source_type=Script,
        preserve_parens~,
        tokens=true,
      )
      assert_false(result.has_errors())
      result.tree.validate()
      assert_eq(
        result.tree.node_count(),
        groups * (if preserve_parens { 71 } else { 70 }) + 1,
      )
      let mut directives = 0
      let mut strict_directives = 0
      for index in 0..<result.tree.node_count() {
        let flags = result.tree.flags(@ts.NodeId::from_index(index).unwrap())
        if (flags & @ts.DIRECTIVE) != 0U {
          directives += 1
        }
        if (flags & @ts.USE_STRICT_DIRECTIVE) != 0U {
          strict_directives += 1
        }
      }
      assert_eq(directives, groups * 4)
      assert_eq(strict_directives, groups)
      assert_eq(result.comments().length(), groups + 1)
      for compact in [false, true] {
        let output = @ts.print(
          result.tree,
          comments=result.comments(),
          compact~,
        )
        let again = @ts.parse(
          source.revise(output).unwrap(),
          lang=JavaScript,
          source_type=Script,
          preserve_parens~,
        )
        assert_false(
          again.has_errors(),
          msg="grouped literal must remain sloppy",
        )
        assert_eq(again.tree.node_count(), result.tree.node_count())
        assert_eq(
          @ts.print(again.tree, comments=again.comments(), compact~),
          output,
        )
      }
    }
    let owner = @frontend.Retained(source, source_type=Script)
    owner.load()
    let checksum = owner.checksum()
    owner.release()
    assert_true(owner.checksum() is None)
    owner.load()
    assert_eq(owner.checksum(), checksum)
  }
  assert_true(@frontend.directive_corpus(0) is None)
  assert_true(@frontend.directive_corpus(1025) is None)
}
