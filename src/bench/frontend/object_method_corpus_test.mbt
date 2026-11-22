///|
test "method corpus consumes actual property function super suspension fields and printer results" {
  for groups in [1, 3, 16, 128] {
    let source = @ts.SourceText(
      @frontend.object_method_corpus(groups).unwrap(),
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
        groups * (if preserve_parens { 574 } else { 572 }) + 1,
      )
      assert_eq(result.comments().length(), groups + 1)
      let mut methods = 0
      let mut getters = 0
      let mut setters = 0
      let mut async_functions = 0
      let mut generators = 0
      let mut supers = 0
      let mut yields = 0
      let mut awaits = 0
      for index in 0..<result.tree.node_count() {
        let id = @ts.NodeId::from_index(index).unwrap()
        let kind = result.tree.kind(id)
        if result.tree.data(id)
          is ObjectProperty(_, value, form, is_method, shorthand, _) {
          if is_method || form != Init {
            assert_false(shorthand)
            assert_eq(result.tree.kind(value), FunctionExpression)
          }
          if is_method {
            methods += 1
          }
          if form == Get {
            getters += 1
          }
          if form == Set {
            setters += 1
          }
        }
        if kind is (FunctionDeclaration | FunctionExpression) {
          let flags = result.tree.flags(id)
          if (flags & @ts.ASYNC) != 0U {
            async_functions += 1
          }
          if (flags & @ts.GENERATOR) != 0U {
            generators += 1
          }
        }
        if kind == SuperExpression {
          supers += 1
        }
        if kind == YieldExpression {
          yields += 1
        }
        if kind == AwaitExpression {
          awaits += 1
        }
      }
      assert_eq(methods, groups * 22)
      assert_eq(getters, groups * 3)
      assert_eq(setters, groups)
      assert_eq(async_functions, groups * 7)
      assert_eq(generators, groups * 6)
      assert_eq(supers, groups * 33)
      assert_eq(yields, groups * 11)
      assert_eq(awaits, groups * 9)
      println(
        "method-corpus groups=\{groups} parens=\{preserve_parens} nodes=\{result.tree.node_count()} methods=\{methods} get=\{getters} set=\{setters} async=\{async_functions} generator=\{generators} super=\{supers} yield=\{yields} await=\{awaits} bytes=\{source.length()}",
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
  assert_true(@frontend.object_method_corpus(0) is None)
  assert_true(@frontend.object_method_corpus(1025) is None)
}
