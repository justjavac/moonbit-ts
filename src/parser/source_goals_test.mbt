///|
test "native success and unsupported language roots preserve requested metadata under every table policy" {
  let source = input(b"/*root*/let value=1;")
  let mut checked = 0
  for lang in [@parser.Lang::JavaScript, Jsx, TypeScript, Tsx] {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          for comments in [false, true] {
            let result = @parser.parse(
              source,
              lang~,
              source_type~,
              preserve_parens~,
              tokens~,
              comments=if comments { Collect } else { Skip },
            )
            result.tree.validate()
            assert_eq(result.lang, lang)
            assert_eq(result.source_type, source_type)
            assert_eq(result.tree.lang(), lang)
            assert_eq(result.tree.source_type(), source_type)
            assert_eq(result.source().generation(), source.generation())
            assert_eq(result.tree.span(result.tree.root()), {
              start: 0,
              end: source.length(),
            })
            if lang == JavaScript {
              assert_false(result.has_errors())
              assert_eq(result.tree.node_count(), 5)
            } else {
              assert_eq(result.diagnostics().length(), 1)
              assert_eq(result.diagnostics()[0].code, UnsupportedLanguage)
              assert_eq(result.tree.node_count(), 1)
              assert_eq(result.tokens().length(), 0)
              assert_eq(result.comments().length(), 0)
            }
            checked += 1
          }
        }
      }
    }
  }
  assert_eq(checked, 96)
  println("program-parse-metadata languages=4 source-goals=3 policies=96")
}

///|
test "budget empty roots and syntax failures retain goal and older owning snapshots" {
  let original = input(b"class Old{static{this.value=1;}#x;#y;}")
  let old = @parser.parse(
    original,
    lang=JavaScript,
    source_type=CommonJs,
    tokens=true,
  )
  let old_root = old.tree.data(old.tree.root())
  let old_tokens = old.tokens().to_owned()
  let mut checked = 0
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    for preserve_parens in [false, true] {
      for tokens in [false, true] {
        for
          (max_nodes, max_work, max_depth, code) in [
            (0, 100000, 128, @diagnostics.Code::NodeBudgetExceeded),
            (10000, 0, 128, WorkBudgetExceeded),
            (1, 100000, 128, NodeBudgetExceeded),
            (10000, 100000, 0, WorkBudgetExceeded),
          ] {
          let revised = original
            .revise(b"class C{m(){return new.target;}}")
            .unwrap()
          let result = @parser.parse(
            revised,
            lang=JavaScript,
            source_type~,
            preserve_parens~,
            tokens~,
            max_nodes~,
            max_work~,
            max_depth~,
          )
          result.tree.validate()
          assert_true(result.diagnostics().any(d => d.code == code))
          assert_eq(result.tree.lang(), JavaScript)
          assert_eq(result.tree.source_type(), source_type)
          assert_eq(result.tree.node_count(), 1)
          assert_eq(result.source().generation(), revised.generation())
          assert_eq(old.tree.data(old.tree.root()), old_root)
          assert_eq(old.tokens(), old_tokens[:])
          checked += 1
        }
        let failed = @parser.parse(
          original.revise(b"class C{static{return;}}debugger;").unwrap(),
          lang=JavaScript,
          source_type~,
          preserve_parens~,
          tokens~,
        )
        assert_true(failed.has_errors())
        failed.tree.validate()
        assert_eq(failed.tree.source_type(), source_type)
        assert_eq(failed.tree.lang(), JavaScript)
        assert_eq(
          failed.tree.kind(failed.tree.child_at(failed.tree.root(), 1)),
          DebuggerStatement,
        )
        old.tree.validate()
      }
    }
  }
  assert_eq(checked, 48)
  println("program-error-metadata budget-policies=48 syntax-goal-checks=12")
}

///|
test "external Tree adoption infers metadata and rejects each inconsistent explicit request" {
  let source = input(b"value;")
  let mut matches = 0
  let mut rejected = 0
  for lang in [@parser.Lang::JavaScript, Jsx, TypeScript, Tsx] {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      let builder = @ast.Builder(source)
      let value = builder.identifier({ start: 0, end: 5, })
      let statement = builder.expression_statement(value, { start: 0, end: 6, })
      let root = builder.program(
        builder.statement_list([statement]),
        { start: 0, end: 6, },
        lang~,
        source_type~,
      )
      let tree = builder.finish(root)
      let inferred = @parser.ParseResult::from_tree(tree)
      assert_eq(inferred.lang, lang)
      assert_eq(inferred.source_type, source_type)
      for requested_lang in [@parser.Lang::JavaScript, Jsx, TypeScript, Tsx] {
        for requested_goal in [@parser.SourceType::Script, Module, CommonJs] {
          try
            @parser.ParseResult::from_tree(
              tree,
              lang=requested_lang,
              source_type=requested_goal,
            )
          catch {
            @ast.AstError::InvalidPayload => {
              assert_true(
                requested_lang != lang || requested_goal != source_type,
              )
              rejected += 1
            }
            error => fail("unexpected external Program error \{Repr(error)}")
          } noraise {
            result => {
              assert_eq(requested_lang, lang)
              assert_eq(requested_goal, source_type)
              assert_eq(result.tree.data(result.tree.root()), tree.data(root))
              assert_eq(result.lang, lang)
              assert_eq(result.source_type, source_type)
              matches += 1
            }
          }
          tree.validate()
        }
      }
    }
  }
  assert_eq(matches, 12)
  assert_eq(rejected, 132)
  println(
    "program-external-adoption roots=12 explicit-checks=144 rejected=132 inferred=12",
  )
}
