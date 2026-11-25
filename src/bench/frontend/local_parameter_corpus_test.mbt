///|
test "local parameter corpus preserves all flavors canonical raw fields and printer fixed points" {
  for groups in [1, 8, 128] {
    let source = @ts.SourceText(
      @frontend.local_parameter_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    for source_type in [@ts.SourceType::Script, CommonJs] {
      for preserve_parens in [false, true] {
        let result = @ts.parse(
          source,
          lang=JavaScript,
          source_type~,
          preserve_parens~,
          tokens=true,
        )
        assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
        result.tree.validate()
        assert_eq(result.tree.node_count(), groups * 239 + 1)
        assert_eq(result.comments().length(), groups + 1)
        let mut declarations = 0
        let mut expressions = 0
        for index in 0..<result.tree.node_count() {
          let id = @ts.NodeId::from_index(index).unwrap()
          match result.tree.kind(id) {
            FunctionDeclaration => declarations += 1
            FunctionExpression => expressions += 1
            _ => ()
          }
        }
        assert_eq(declarations, groups * 7)
        assert_eq(expressions, groups * 8)
        for compact in [false, true] {
          let output = @ts.print(
            result.tree,
            comments=result.comments(),
            compact~,
          )
          let again = @ts.parse(
            source.revise(output).unwrap(),
            lang=JavaScript,
            source_type~,
            preserve_parens~,
          )
          assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
          again.tree.validate()
          assert_eq(again.tree.node_count(), result.tree.node_count())
          assert_eq(
            @ts.print(again.tree, comments=again.comments(), compact~),
            output,
          )
        }
      }
    }
  }
  assert_true(@frontend.local_parameter_corpus(0) is None)
  assert_true(@frontend.local_parameter_corpus(1025) is None)
  println(
    "local-parameter-corpus groups=1,8,128 nodes-per-group=239 function-declarations=7 function-expressions=8 round-trips=24",
  )
}
