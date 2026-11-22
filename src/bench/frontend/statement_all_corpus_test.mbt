///|
test "combined Script statements retain family counts contexts and output" {
  for groups in [1, 3, 64] {
    let source = @ts.SourceText(
      @frontend.statement_all_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let result = @ts.parse(
      source,
      lang=JavaScript,
      source_type=Script,
      tokens=true,
    )
    assert_false(result.has_errors())
    result.tree.validate()
    assert_eq(result.tree.node_count(), groups * 258 + 1)
    assert_eq(result.comments().length(), groups * 10 + 1)
    let kinds : Map[UInt32, Unit] = Map([])
    let mut directives = 0
    let mut strict_directives = 0
    for index in 0..<result.tree.node_count() {
      let id = @ts.NodeId::from_index(index).unwrap()
      kinds[result.tree.kind(id).id()] = ()
      let flags = result.tree.flags(id)
      if (flags & @ts.DIRECTIVE) != 0U {
        directives += 1
      }
      if (flags & @ts.USE_STRICT_DIRECTIVE) != 0U {
        strict_directives += 1
      }
    }
    assert_eq(directives, groups * 4)
    assert_eq(strict_directives, groups)
    let required : Array[@ts.NodeKind] = [
      Program,
      VariableStatement,
      VariableDeclarator,
      ExpressionStatement,
      Block,
      FunctionDeclaration,
      ReturnStatement,
      EmptyStatement,
      IfStatement,
      WhileStatement,
      DoWhileStatement,
      ForStatement,
      ForInStatement,
      ForOfStatement,
      SwitchStatement,
      SwitchCase,
      TryStatement,
      CatchClause,
      WithStatement,
      ThrowStatement,
      BreakStatement,
      ContinueStatement,
      LabeledStatement,
      DebuggerStatement,
    ]
    for kind in required {
      assert_true(
        kinds.contains(kind.id()),
        msg="missing statement family kind \{Repr(kind)}",
      )
    }
    for compact in [false, true] {
      let output = @ts.print(result.tree, comments=result.comments(), compact~)
      let again = @ts.parse(
        source.revise(output).unwrap(),
        lang=JavaScript,
        source_type=Script,
      )
      assert_false(again.has_errors())
      assert_eq(again.tree.node_count(), result.tree.node_count())
      assert_eq(again.comments().length(), result.comments().length())
      assert_eq(
        @ts.print(again.tree, comments=again.comments(), compact~),
        output,
      )
    }
  }
  assert_true(@frontend.statement_all_corpus(0) is None)
  assert_true(@frontend.statement_all_corpus(1025) is None)
}
