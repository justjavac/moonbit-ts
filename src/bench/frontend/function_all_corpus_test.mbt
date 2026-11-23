///|
test "combined function stage corpus keeps all families fields and complete print semantics" {
  assert_true(@frontend.function_all_corpus(0) is None)
  assert_true(@frontend.function_all_corpus(1025) is None)
  for groups in [1, 4, 32] {
    for preserve_parens in [false, true] {
      for tokens in [false, true] {
        let bytes = @frontend.function_all_corpus(groups).unwrap()
        let source = @ts.SourceText(
          bytes,
          file_id=@ts.FileId::from_index(0).unwrap(),
        )
        let result = @ts.parse(
          source,
          lang=JavaScript,
          source_type=Module,
          resource_management=Tc39V1,
          preserve_parens~,
          tokens~,
        )
        assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
        result.tree.validate()
        if preserve_parens {
          assert_eq(result.tree.node_count(), 2347 * groups + 1)
        }
        let kinds : Array[@ts.NodeKind] = [
          ArrayPattern,
          ObjectPattern,
          AssignmentPattern,
          RestElement,
          PatternProperty,
          FunctionDeclaration,
          FunctionExpression,
          ArrowFunctionExpression,
          AwaitExpression,
          YieldExpression,
          ObjectProperty,
          ForOfStatement,
          ForInStatement,
          CatchClause,
          SuperExpression,
          MetaProperty,
        ]
        for kind in kinds {
          let mut found = false
          for index in 0..<result.tree.node_count() {
            if result.tree.kind(@ts.NodeId::from_index(index).unwrap()) == kind {
              found = true
              break
            }
          }
          assert_true(found, msg="\{Repr(kind)}")
        }
        let mut using_count = 0
        let mut await_using_count = 0
        for index in 0..<result.tree.node_count() {
          match result.tree.data(@ts.NodeId::from_index(index).unwrap()) {
            VariableStatement(Using, _) => using_count += 1
            VariableStatement(AwaitUsing, _) => await_using_count += 1
            _ => ()
          }
        }
        assert_eq(using_count, 12 * groups)
        assert_eq(await_using_count, 4 * groups)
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
            resource_management=Tc39V1,
            preserve_parens~,
          )
          @exprcheck.verify_round_trip(result, again)
          assert_eq(
            @ts.print(again.tree, comments=again.comments(), compact~),
            output,
          )
        }
        println(
          "function-all-corpus groups=\{groups} parens=\{preserve_parens} tokens=\{tokens} nodes=\{result.tree.node_count()} bytes=\{bytes.length()} using=\{using_count} await-using=\{await_using_count}",
        )
      }
    }
  }
}
