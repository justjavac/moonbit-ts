///|
test "arrow corpus counts body bits dense heads rollback fallbacks and output policies" {
  for groups in [1, 3, 16, 128] {
    let source = @ts.SourceText(
      @frontend.arrow_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    for preserve_parens in [false, true] {
      let result = @ts.parse(
        source,
        lang=JavaScript,
        source_type=Module,
        preserve_parens~,
        tokens=true,
      )
      assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
      result.tree.validate()
      assert_eq(
        result.tree.node_count(),
        groups * (if preserve_parens { 393 } else { 387 }) + 1,
      )
      assert_eq(result.comments().length(), groups + 1)
      let mut arrows = 0
      let mut async_headers = 0
      let mut expression_bodies = 0
      let kinds : Map[UInt32, Unit] = Map([])
      for index in 0..<result.tree.node_count() {
        let id = @ts.NodeId::from_index(index).unwrap()
        let kind = result.tree.kind(id)
        kinds[kind.id()] = ()
        if kind == ArrowFunctionExpression {
          arrows += 1
          if (result.tree.flags(id) & @ts.ASYNC) != 0U {
            async_headers += 1
          }
          guard result.tree.data(id)
            is ArrowFunctionExpression(types, _, return_type, _, expression) else {
            fail("arrow corpus fields")
          }
          assert_eq(types.length(), 0)
          assert_true(return_type is None)
          if expression {
            expression_bodies += 1
          }
        }
      }
      assert_eq(arrows, groups * 18)
      assert_eq(async_headers, groups)
      assert_eq(expression_bodies, groups * 14)
      for kind in 58U..<=64U {
        assert_true(kinds.contains(kind))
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
          preserve_parens~,
        )
        assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
        again.tree.validate()
        assert_eq(again.tree.node_count(), result.tree.node_count())
        assert_eq(again.comments().length(), result.comments().length())
        assert_eq(
          @ts.print(again.tree, comments=again.comments(), compact~),
          output,
        )
      }
    }
  }
  assert_true(@frontend.arrow_corpus(0) is None)
  assert_true(@frontend.arrow_corpus(1025) is None)
}
