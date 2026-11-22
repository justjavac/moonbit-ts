///|
/// Verify terminal budgets publish owning bounded results without old-tree writes.
pub fn budgets() -> Int32 raise {
  let goals : Array[@ts.SourceType] = [Script, Module, CommonJs]
  let mut checked = 0
  for goal in goals {
    for
      case in @stmtmodel.generate(7UL, source_type=goal, preserve_parens=false) {
      let source = @ts.SourceText(
        case.source,
        file_id=@ts.FileId::from_index(0).unwrap(),
      )
      let kept = @ts.parse(
        source,
        lang=JavaScript,
        source_type=goal,
        preserve_parens=false,
      )
      assert_false(kept.has_errors())
      let original = @ts.print(
        kept.tree,
        comments=kept.comments(),
        compact=true,
      )
      for tokens in [false, true] {
        let node_stop = @ts.parse(
          source,
          lang=JavaScript,
          source_type=goal,
          max_nodes=1,
          tokens~,
        )
        let work_stop = @ts.parse(
          source,
          lang=JavaScript,
          source_type=goal,
          max_work=source.length(),
          tokens~,
        )
        for
          (result, code) in [
            (node_stop, @ts.Code::NodeBudgetExceeded),
            (work_stop, WorkBudgetExceeded),
          ] {
          assert_true(
            result.diagnostics().any(diagnostic => diagnostic.code == code),
            msg=case.name,
          )
          assert_eq(result.tree.node_count(), 1)
          result.tree.validate()
          assert_eq(result.source().bytes(), source.bytes())
          checked += 1
        }
      }
      assert_eq(
        @ts.print(kept.tree, comments=kept.comments(), compact=true),
        original,
      )
    }
    let deep = @ts.SourceText(
      @utf8.encode("{".repeat(64) + "debugger;" + "}".repeat(64)),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    for tokens in [false, true] {
      let result = @ts.parse(
        deep,
        lang=JavaScript,
        source_type=goal,
        max_depth=8,
        tokens~,
      )
      assert_true(
        result
        .diagnostics()
        .any(diagnostic => diagnostic.code == WorkBudgetExceeded),
      )
      assert_eq(result.tree.node_count(), 1)
      result.tree.validate()
      checked += 1
    }
  }
  checked
}
