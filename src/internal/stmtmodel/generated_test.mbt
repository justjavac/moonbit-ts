///|
test "independent generated statements match every field span and optional policy" {
  let goals : Array[@parser.SourceType] = [Script, Module, CommonJs]
  for goal in goals {
    for preserve in [false, true] {
      for
        case in @stmtmodel.generate(
          0UL,
          source_type=goal,
          preserve_parens=preserve,
        ) {
        let source = @source.SourceText(
          case.source,
          file_id=@source.FileId::from_index(0).unwrap(),
        )
        for collect in [false, true] {
          for tokens in [false, true] {
            let result = @parser.parse(
              source,
              lang=JavaScript,
              source_type=goal,
              preserve_parens=preserve,
              comments=if collect { Collect } else { Skip },
              tokens~,
            )
            assert_false(
              result.has_errors(),
              msg=case.name + " " + @utf8.decode(case.source),
            )
            @exprcheck.verify_generated_snapshot(
              result,
              case.snapshot(comments=collect),
            )
            if tokens {
              let scanner = @lexer.Scanner(
                source,
                comments=if collect { Collect } else { Skip },
                tokens=true,
              )
              for ;; {
                if scanner.next().kind == Eof {
                  break
                }
              }
              assert_eq(result.tokens(), scanner.tokens(), msg=case.name)
            } else {
              assert_eq(result.tokens().length(), 0)
            }
          }
        }
      }
    }
  }
}
