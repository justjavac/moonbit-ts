///|
test "module expression native corpus carries all phase syntax metadata and complete consumer fields" {
  for groups in [1, 32, 1024] {
    let bytes = @frontend.module_expression_corpus(groups).unwrap()
    for tokens in [false, true] {
      let source = @ts.SourceText(
        bytes,
        file_id=@ts.FileId::from_index(0).unwrap(),
      )
      let result = @ts.parse(
        source,
        lang=JavaScript,
        source_phase=YukuV1,
        deferred_imports=Tc39V1,
        import_assertions=Legacy2021,
        tokens~,
      )
      assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
      result.tree.validate()
      assert_eq(result.tree.node_count(), groups * 93 + 13)
      let mut source_phases = 0
      let mut defer_phases = 0
      let mut calls = 0
      let mut assertions = 0
      for index in 0..<result.tree.node_count() {
        let id = @ts.NodeId::from_index(index).unwrap()
        if result.tree.kind(id) is (ImportExpression | ImportDeclaration) {
          match result.tree.import_phase(id) {
            Source => source_phases += 1
            Defer => defer_phases += 1
            Evaluate => ()
          }
        }
        match result.tree.data(id) {
          ImportExpression(_, _) => calls += 1
          ImportDeclaration(_, _, LegacyAssert(_)) => assertions += 1
          _ => ()
        }
      }
      assert_eq(source_phases, groups * 6 + 2)
      assert_eq(defer_phases, groups * 4)
      assert_eq(calls, groups * 9)
      assert_eq(assertions, groups)
      assert_true(@frontend.checksum(result) != 0UL)
      assert_true(@ast_v2.fingerprint(result.tree) != 0UL)
      if groups <= 32 {
        for compact in [false, true] {
          let output = @ts.print(
            result.tree,
            compact~,
            comments=result.comments(),
          )
          let again = @ts.parse(
            source.revise(output).unwrap(),
            lang=JavaScript,
            source_phase=YukuV1,
            deferred_imports=Tc39V1,
            import_assertions=Legacy2021,
            tokens~,
          )
          @exprcheck.verify_round_trip(result, again)
          assert_eq(
            @ts.print(again.tree, compact~, comments=again.comments()),
            output,
          )
        }
      }
      println(
        "module-corpus groups=\{groups} tokens=\{tokens} bytes=\{bytes.length()} nodes=\{result.tree.node_count()} phases-source=\{source_phases} phases-defer=\{defer_phases}",
      )
    }
  }
}
