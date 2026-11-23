///|
test "independent function patterns methods and resource combinations verify all fields and roles" {
  let mut sources = 0
  let mut checked = 0
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    for preserve_parens in [false, true] {
      for resource_management in [@parser.ResourceManagement::Disabled, Tc39V1] {
        let cases = @stmtmodel.generate_functions(
          0UL,
          source_type~,
          preserve_parens~,
          resource_management~,
        )
        for case in cases {
          let source = @source.SourceText(
            case.source,
            file_id=@source.FileId::from_index(0).unwrap(),
          )
          for collect in [false, true] {
            for tokens in [false, true] {
              let result = @parser.parse(
                source,
                lang=JavaScript,
                source_type~,
                preserve_parens~,
                resource_management~,
                tokens~,
                comments=if collect { Collect } else { Skip },
              )
              assert_false(
                result.has_errors(),
                msg=case.name +
                  " " +
                  @utf8.decode(case.source) +
                  " " +
                  "\{Repr(result.diagnostics())}",
              )
              @exprcheck.verify_generated_snapshot(
                result,
                case.snapshot(comments=collect),
              ) catch {
                error =>
                  fail(
                    case.name +
                    " " +
                    @utf8.decode(case.source) +
                    " " +
                    "\{Repr(error)}",
                  )
              }
              if !tokens {
                assert_eq(result.tokens().length(), 0)
              }
              checked += 1
            }
          }
          sources += 1
        }
      }
    }
  }
  assert_true(sources > 3000)
  assert_eq(checked, sources * 4)
  println(
    "independent-function-model seed=0 sources=\{sources} policies=\{checked}",
  )
}
