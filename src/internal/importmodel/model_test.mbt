///|
test "independent import model verifies all fields spans roles presence and semantic round trips" {
  let mut sources = 0
  let mut exact = 0
  let mut trips = 0
  let mut nodes = 0
  let mut checksum = 0xcbf29ce484222325UL
  for seed in [0UL, 7UL] {
    for index, case in @importmodel.generate(seed) {
      let source = @source.SourceText(
        case.source,
        file_id=@source.FileId::from_index(index).unwrap(),
      )
      for byte in case.source {
        checksum = (checksum ^ byte.to_uint64()) * 0x100000001b3UL
      }
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          for comments in [false, true] {
            let result = @parser.parse(
              source,
              lang=JavaScript,
              preserve_parens~,
              tokens~,
              comments=if comments { Collect } else { Skip },
            )
            errdefer println(
              "independent import seed=\{seed} case=\{index} source=\{Repr(case.source)}",
            )
            @exprcheck.verify_generated_snapshot(result, case.expected)
            let declaration = result.tree.child_at(result.tree.root(), 0)
            guard result.tree.data(declaration)
              is ImportDeclaration(_, _, attributes) else {
              fail("missing generated import")
            }
            assert_eq(attributes is Present(_), case.attributes_present)
            exact += 1
            if !tokens && !comments {
              nodes += result.tree.node_count()
              for compact in [false, true] {
                let output = @codegen.print(result.tree, compact~)
                let again = @parser.parse(
                  result.source().revise(output).unwrap(),
                  lang=JavaScript,
                  preserve_parens~,
                )
                @exprcheck.verify_round_trip(result, again)
                assert_eq(@codegen.print(again.tree, compact~), output)
                trips += 1
              }
            }
          }
        }
      }
      sources += 1
    }
  }
  assert_eq(sources, 12960)
  assert_eq(exact, 103680)
  assert_eq(trips, 51840)
  println(
    "independent-import-model sources=12960 exact-checks=103680 semantic-round-trips=51840 nodes=\{nodes} checksum=\{checksum}",
  )
}
