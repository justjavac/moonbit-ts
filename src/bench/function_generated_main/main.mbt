///|
fn main raise {
  let records : Array[Json] = []
  let mut sources = 0
  let mut checked = 0
  let mut round_trips = 0
  let mut nodes = 0
  let mut checksum = 0xcbf29ce484222325UL
  for seed in [0UL, 7UL, 63UL] {
    for source_type in [@ts.SourceType::Script, Module, CommonJs] {
      for preserve_parens in [false, true] {
        for resource_management in [@ts.ResourceManagement::Disabled, Tc39V1] {
          let cases = @stmtmodel.generate_functions(
            seed,
            source_type~,
            preserve_parens~,
            resource_management~,
          )
          let mut local_checked = 0
          for case in cases {
            let source = @ts.SourceText(
              case.source,
              file_id=@ts.FileId::from_index(0).unwrap(),
            )
            checksum = (checksum ^ @frontend.bytes_checksum(case.source)) *
              0x100000001b3UL
            for comments in [false, true] {
              for tokens in [false, true] {
                let result = @ts.parse(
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
                    "\{Repr(result.diagnostics())}",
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
                if !tokens {
                  assert_eq(result.tokens().length(), 0)
                }
                checked += 1
                local_checked += 1
                nodes += result.tree.node_count()
              }
            }
            let original = @ts.parse(
              source,
              lang=JavaScript,
              source_type~,
              preserve_parens~,
              resource_management~,
            )
            for compact in [false, true] {
              let output = @ts.print(
                original.tree,
                comments=original.comments(),
                compact~,
              )
              let again = @ts.parse(
                source.revise(output).unwrap(),
                lang=JavaScript,
                source_type~,
                preserve_parens~,
                resource_management~,
              )
              @exprcheck.verify_round_trip(original, again) catch {
                error =>
                  fail(
                    case.name +
                    " compact=\{compact} \{Repr(error)} input=" +
                    @utf8.decode(case.source) +
                    " output=" +
                    @utf8.decode(output),
                  )
              }
              assert_eq(
                @ts.print(again.tree, comments=again.comments(), compact~),
                output,
                msg=case.name,
              )
              round_trips += 1
            }
            sources += 1
          }
          records.push({
            "seed": seed.to_string(),
            "source_type": match source_type {
              Script => "script"
              Module => "module"
              CommonJs => "commonjs"
            },
            "preserve_parens": preserve_parens,
            "resource_management": if resource_management == Tc39V1 {
              "tc39-v1"
            } else {
              "off"
            },
            "sources": cases.length(),
            "checked": local_checked,
          })
        }
      }
    }
  }
  assert_eq(sources, 12024)
  assert_eq(checked, 48096)
  assert_eq(round_trips, 24048)
  println(
    (
      {
        "task": "P2-03.07",
        "backend": "native",
        "sources": sources,
        "checked": checked,
        "round_trips": round_trips,
        "actual_nodes": nodes,
        "source_checksum": checksum.to_string(),
        "records": records,
        "boundary": "Independent grammar/source/byte-span/role expectations; 3 seeds, six trivia variants, three source goals, two parens and two resource options. Every reachable typed payload/flag/raw/role/nullable/list field and ordered edge is compared across pretty/compact round trips, in addition to fixed point. No parser or AST builder creates model expectations.",
      } : Json).stringify(),
  )
}
