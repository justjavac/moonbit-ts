///|
test "statement framework corpus produces actual ordered blocks and ASI without empty insertions" {
  for groups in [1, 3, 64] {
    let source = @ts.SourceText(
      @frontend.statement_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    for tokens in [false, true] {
      let result = @ts.parse(source, lang=JavaScript, tokens~)
      let tree = result.tree
      assert_false(result.has_errors())
      assert_eq(tree.node_count(), groups * 24 + 1)
      assert_eq(tree.child_count(tree.root()), groups)
      let block = tree.child_at(tree.root(), 0)
      assert_eq(tree.kind(block), Block)
      assert_eq(tree.child_count(block), 7)
      let expected : Array[@ts.NodeKind] = [
        EmptyStatement,
        Block,
        Block,
        ExpressionStatement,
        ExpressionStatement,
        Block,
        ExpressionStatement,
      ]
      for index, kind in expected {
        assert_eq(tree.kind(tree.child_at(block, index)), kind)
      }
      assert_eq(tree.child_count(tree.child_at(block, 1)), 0)
      assert_eq(tree.child_count(tree.child_at(block, 2)), 2)
      tree.validate()
      for compact in [false, true] {
        let output = @ts.print(tree, comments=result.comments(), compact~)
        let again = @ts.parse(source.revise(output).unwrap(), lang=JavaScript)
        assert_false(again.has_errors())
        assert_eq(again.tree.node_count(), tree.node_count())
        assert_eq(
          @ts.print(again.tree, comments=again.comments(), compact~),
          output,
        )
      }
    }
  }
  assert_true(@frontend.statement_corpus(0) is None)
  assert_true(@frontend.statement_corpus(1025) is None)
}
