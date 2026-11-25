///|
test "same-position expected delimiters have a complete deterministic parameter order" {
  let bytes = @utf8.encode("/*π😀*/f({x:[(a?")
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    for preserve_parens in [false, true] {
      for collect in [false, true] {
        let result = @parser.parse(
          input(bytes),
          lang=JavaScript,
          source_type~,
          preserve_parens~,
          comments=if collect { @lexer.CommentPolicy::Collect } else { Skip },
          tokens=collect,
        )
        assert_true(result.has_errors())
        result.tree.validate()
        let missing = result
          .diagnostics()
          .filter(issue => {
            issue.code == ExpectedToken && issue.span.start == bytes.length()
          })
        let parameters = missing.map(issue => {
          assert_eq(issue.span.end, bytes.length())
          assert_eq(issue.parameters().length(), 1)
          guard issue.parameters()[0] is Text(spelling) else {
            fail("expected delimiter text")
          }
          spelling
        })
        assert_eq(parameters, ["')'", "')'", "':'", "']'", "'}'"])
      }
    }
  }
}
