///|
test "complete native mixed module corpus verifies node formula unique exports phases and printer" {
  for proposals in [false, true] {
    for groups in [1, 32, 1024] {
      let bytes = @frontend.module_mixed_corpus(groups, proposals~).unwrap()
      for tokens in [false, true] {
        let source = @ts.SourceText(
          bytes,
          file_id=@ts.FileId::from_index(0).unwrap(),
        )
        let source_phase : @ts.SourcePhaseImports = if proposals {
          Tc39V1
        } else {
          Disabled
        }
        let deferred_imports : @ts.DeferredImports = if proposals {
          Tc39V1
        } else {
          Disabled
        }
        let import_assertions : @ts.ImportAssertions = if proposals {
          Legacy2021
        } else {
          Disabled
        }
        let result = @ts.parse(
          source,
          lang=JavaScript,
          source_type=Module,
          source_phase~,
          deferred_imports~,
          import_assertions~,
          tokens~,
        )
        assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
        result.tree.validate()
        assert_eq(
          result.tree.node_count(),
          groups * (if proposals { 154 } else { 119 }) + 7,
        )
        let mut defaults = 0
        let mut source_phases = 0
        let mut defer_phases = 0
        let mut assertions = 0
        let exports : Map[String, Unit] = Map([])
        let bindings : Map[String, Unit] = Map([])
        fn exported_name(id : @ts.NodeId) -> Unit raise {
          let name = @utf8.decode(result.tree.raw_text(id))
          assert_false(
            exports.contains(name),
            msg="duplicate corpus export: " + name,
          )
          exports[name] = ()
        }
        for index in 0..<result.tree.node_count() {
          let id = @ts.NodeId::from_index(index).unwrap()
          match result.tree.data(id) {
            ExportDefaultDeclaration(_) => defaults += 1
            ImportDeclaration(specifiers, _, attributes) => {
              if attributes is LegacyAssert(_) {
                assertions += 1
              }
              for offset in 0..<specifiers.length() {
                let binding = match
                  result.tree.data(result.tree.list_at(specifiers, offset)) {
                  ImportDefaultSpecifier(value)
                  | ImportNamespaceSpecifier(value)
                  | ImportSpecifier(_, value) => value
                  _ => fail("corpus import specifier absent")
                }
                let name = @utf8.decode(result.tree.raw_text(binding))
                assert_false(
                  bindings.contains(name),
                  msg="duplicate corpus import binding: " + name,
                )
                bindings[name] = ()
              }
            }
            ExportSpecifier(_, exported)
            | ExportAllDeclaration(Present(exported), _, _) =>
              exported_name(exported)
            ExportNamedDeclaration(Present(declaration), _, _, _) =>
              match result.tree.data(declaration) {
                FunctionDeclaration(Some(name), _, _, _, _)
                | ClassDeclaration(Some(name), _, _) => exported_name(name)
                VariableStatement(_, declarators) =>
                  for offset in 0..<declarators.length() {
                    guard result.tree.data(
                        result.tree.list_at(declarators, offset),
                      )
                      is VariableDeclarator(binding, _) else {
                      fail("exported corpus declarator absent")
                    }
                    exported_name(binding)
                  }
                _ => fail("corpus exported declaration has no name")
              }
            _ => ()
          }
          if result.tree.kind(id) is (ImportDeclaration | ImportExpression) {
            match result.tree.import_phase(id) {
              Source => source_phases += 1
              Defer => defer_phases += 1
              Evaluate => ()
            }
          }
        }
        assert_eq(defaults, 1)
        assert_eq(source_phases, if proposals { groups * 2 } else { 0 })
        assert_eq(defer_phases, if proposals { groups * 2 } else { 0 })
        assert_eq(assertions, if proposals { groups } else { 0 })
        assert_eq(bindings.length(), groups * (if proposals { 6 } else { 3 }))
        assert_eq(exports.length(), groups * (if proposals { 9 } else { 7 }))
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
              source_type=Module,
              source_phase~,
              deferred_imports~,
              import_assertions~,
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
          "mixed-module-corpus proposals=\{proposals} groups=\{groups} tokens=\{tokens} bytes=\{bytes.length()} nodes=\{result.tree.node_count()} source-phases=\{source_phases} defer-phases=\{defer_phases}",
        )
      }
    }
  }
}
