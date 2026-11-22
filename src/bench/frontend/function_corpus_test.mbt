///|
test "function corpus counts strict dense headers native kinds and output policies" {
  for groups in [1, 3, 16, 128] {
    let source = @ts.SourceText(
      @frontend.function_corpus(groups).unwrap(),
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
      assert_eq(result.tree.node_count(), groups * 320 + 1)
      assert_eq(result.comments().length(), groups + 1)
      let kinds : Map[UInt32, Unit] = Map([])
      let mut expressions = 0
      let mut declarations = 0
      for index in 0..<result.tree.node_count() {
        let id = @ts.NodeId::from_index(index).unwrap()
        let kind = result.tree.kind(id)
        kinds[kind.id()] = ()
        if kind == FunctionExpression {
          expressions += 1
        }
        if kind == FunctionDeclaration {
          declarations += 1
        }
      }
      assert_eq(expressions, groups * 8)
      assert_eq(declarations, groups * 2)
      for id in 58U..<=63U {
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
  assert_true(@frontend.function_corpus(0) is None)
  assert_true(@frontend.function_corpus(1025) is None)
}
