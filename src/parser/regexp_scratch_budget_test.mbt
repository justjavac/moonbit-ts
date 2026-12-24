///|
test "regexp validation inherits the parser scratch remainder including outer argument records" {
  let source = input(@utf8.encode("/*π😀*/f(a,/(?<π>x)\\k<π>/u);"))
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    for preserve_parens in [false, true] {
      for collect in [false, true] {
        let result = @parser.parse(
          source,
          lang=JavaScript,
          source_type~,
          preserve_parens~,
          comments=if collect { @lexer.CommentPolicy::Collect } else { Skip },
          tokens=collect,
          max_scratch=8,
        )
        checked_storage_stop(result, ScratchBudgetExceeded)
        let issue = result
          .diagnostics()
          .filter(issue => issue.code == ScratchBudgetExceeded)[0]
        assert_eq(
          issue.parameters(),
          [@diagnostics.Parameter::Number(8), Number(24)][:],
        )
        assert_true(source.slice(issue.span) is Some(_))
        let exact = @parser.parse(
          source,
          lang=JavaScript,
          source_type~,
          preserve_parens~,
          comments=if collect { @lexer.CommentPolicy::Collect } else { Skip },
          tokens=collect,
          max_scratch=9,
        )
        assert_false(exact.has_errors(), msg="\{Repr(exact.diagnostics())}")
        exact.tree.validate()
      }
    }
  }
  println(
    "budget-regexp shared-remainder-goal-policies=12 exact-nine-and-below-eight=12",
  )
}
