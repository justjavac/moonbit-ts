///|
fn main raise {
  let goals : Array[@ts.SourceType] = [Script, Module, CommonJs]
  let seeds : Array[UInt64] = [0UL, 7UL, 63UL]
  let records : Array[Json] = []
  let mut checked = 0
  let mut round_trips = 0
  let mut actual_nodes = 0
  let mut source_checksum = 0xcbf29ce484222325UL
  for seed in seeds {
    for goal in goals {
      for preserve in [false, true] {
        let cases = @stmtmodel.generate(
          seed,
          source_type=goal,
          preserve_parens=preserve,
        )
        let mut local_checked = 0
        for case in cases {
          let source = @ts.SourceText(
            case.source,
            file_id=@ts.FileId::from_index(0).unwrap(),
          )
          source_checksum = (
              source_checksum ^ @frontend.bytes_checksum(case.source)
            ) *
            0x100000001b3UL
          for collect in [false, true] {
            for tokens in [false, true] {
              let result = @ts.parse(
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
              actual_nodes += result.tree.node_count()
              checked += 1
              local_checked += 1
            }
          }
          let parsed = @ts.parse(
            source,
            lang=JavaScript,
            source_type=goal,
            preserve_parens=preserve,
          )
          for compact in [false, true] {
            let output = @ts.print(
              parsed.tree,
              comments=parsed.comments(),
              compact~,
            )
            let again = @ts.parse(
              source.revise(output).unwrap(),
              lang=JavaScript,
              source_type=goal,
              preserve_parens=preserve,
            )
            assert_false(again.has_errors(), msg=case.name)
            again.tree.validate()
            assert_eq(
              again.tree.node_count(),
              parsed.tree.node_count(),
              msg=case.name,
            )
            assert_eq(
              again.comments().length(),
              parsed.comments().length(),
              msg=case.name,
            )
            assert_eq(
              @ts.print(again.tree, comments=again.comments(), compact~),
              output,
              msg=case.name,
            )
            round_trips += 1
          }
        }
        records.push({
          "seed": seed.to_string(),
          "source_type": match goal {
            Script => "script"
            Module => "module"
            CommonJs => "commonjs"
          },
          "preserve_parens": preserve,
          "sources": cases.length(),
          "checked": local_checked,
        })
      }
    }
  }
  assert_eq(checked, 19008)
  assert_eq(round_trips, 9504)
  let report : Json = {
    "task": "P2-02.06",
    "backend": "native",
    "checked": checked,
    "round_trips": round_trips,
    "actual_nodes": actual_nodes,
    "source_checksum": source_checksum.to_string(),
    "records": records,
    "boundary": "Grammar-owned source fragments and independent ESTree byte offsets, nullable fields, order and identifier roles; 3 seeds, six trivia styles, three goals, two parens and four table policies. No current parser/AST builder creates expectations; all original fixed references are verified separately.",
  }
  println(report.stringify())
}
