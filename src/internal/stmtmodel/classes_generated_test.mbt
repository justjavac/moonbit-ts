///|
test "independent class model checks source byte fields roles and raw comments" {
  let mut checks = 0
  let mut sources = 0
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    for preserve_parens in [false, true] {
      for resource_management in [@parser.ResourceManagement::Disabled, Tc39V1] {
        let cases = @stmtmodel.generate_classes(
          0UL,
          source_type~,
          preserve_parens~,
          resource_management~,
        )
        assert_eq(
          cases.length(),
          if resource_management == Tc39V1 {
            948
          } else {
            942
          },
        )
        for case in cases {
          let source = @source.SourceText(
            case.source,
            file_id=@source.FileId::from_index(0).unwrap(),
          )
          for comments in [false, true] {
            for tokens in [false, true] {
              let result = @parser.parse(
                source,
                lang=JavaScript,
                source_type~,
                preserve_parens~,
                resource_management~,
                comments=if comments { Collect } else { Skip },
                tokens~,
              )
              assert_false(
                result.has_errors(),
                msg=case.name +
                  " " +
                  @utf8.decode(case.source) +
                  " \{Repr(result.diagnostics())}",
              )
              @exprcheck.verify_generated_snapshot(
                result,
                case.snapshot(comments~),
              ) catch {
                error =>
                  fail(
                    case.name +
                    " " +
                    @utf8.decode(case.source) +
                    " \{Repr(error)}",
                  )
              }
              checks += 1
            }
          }
          sources += 1
        }
      }
    }
  }
  assert_eq(sources, 11340)
  assert_eq(checks, 45360)
  println(
    "independent-class-model seed=0 sources=\{sources} policies=\{checks}",
  )
}
