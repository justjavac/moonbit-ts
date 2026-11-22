///|
test "suspension corpus counts async generator flags operands fallback contexts and output" {
  for groups in [1, 3, 16, 128] {
    let source = @ts.SourceText(
      @frontend.suspension_corpus(groups).unwrap(),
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
        groups * (if preserve_parens { 483 } else { 470 }) + 1,
      )
      assert_eq(result.comments().length(), groups + 1)
      let mut async_functions = 0
      let mut generator_functions = 0
      let mut async_arrows = 0
      let mut yields = 0
      let mut bare = 0
      let mut delegates = 0
      let mut awaits = 0
      for index in 0..<result.tree.node_count() {
        let id = @ts.NodeId::from_index(index).unwrap()
        let kind = result.tree.kind(id)
        let flags = result.tree.flags(id)
        if kind is (FunctionDeclaration | FunctionExpression) {
          if (flags & @ts.ASYNC) != 0U {
            async_functions += 1
          }
          if (flags & @ts.GENERATOR) != 0U {
            generator_functions += 1
          }
        }
        if kind == ArrowFunctionExpression && (flags & @ts.ASYNC) != 0U {
          async_arrows += 1
        }
        if kind == AwaitExpression {
          awaits += 1
        }
        if result.tree.data(id) is YieldExpression(argument, delegate) {
          yields += 1
          if argument is None {
            bare += 1
          }
          if delegate {
            delegates += 1
          }
        }
      }
      assert_eq(async_functions, groups * 7)
      assert_eq(generator_functions, groups * 8)
      assert_eq(async_arrows, groups * 3)
      assert_eq(bare, groups)
      assert_eq(yields, groups * 21)
      assert_eq(delegates, groups * 5)
      assert_eq(awaits, groups * 19)
      println(
        "suspension-corpus groups=\{groups} parens=\{preserve_parens} nodes=\{result.tree.node_count()} yields=\{yields} delegates=\{delegates} awaits=\{awaits} bytes=\{source.length()}",
      )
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
  assert_true(@frontend.suspension_corpus(0) is None)
  assert_true(@frontend.suspension_corpus(1025) is None)
}
