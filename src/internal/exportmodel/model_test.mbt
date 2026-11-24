///|
test "independent export model checks complete fields source roles byte spans and semantic fixed points" {
  let mut sources = 0
  let mut exact = 0
  let mut trips = 0
  let mut nodes = 0
  let mut checksum = 0xcbf29ce484222325UL
  let distinct : Map[Bytes, Unit] = Map([])
  let families : Map[Int32, Unit] = Map([])
  for seed in [0UL, 7UL] {
    for index, case in @exportmodel.generate(seed) {
      let source = @source.SourceText(
        case.source,
        file_id=@source.FileId::from_index(index).unwrap(),
      )
      distinct[case.source] = ()
      families[case.family] = ()
      for byte in case.source {
        checksum = (checksum ^ byte.to_uint64()) * 0x100000001b3UL
      }
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          for comments in [false, true] {
            let result = @parser.parse(
              source,
              lang=JavaScript,
              source_type=Module,
              preserve_parens~,
              tokens~,
              comments=if comments { Collect } else { Skip },
            )
            errdefer println(
              "independent export seed=\{seed} case=\{index} source=\{Repr(case.source)}",
            )
            @exprcheck.verify_generated_snapshot(result, case.expected)
            let tree = result.tree
            let declared = tree.child_at(
              tree.root(),
              tree.child_count(tree.root()) - 1,
            )
            let attributes : @ast.ImportAttributes = match tree.data(declared) {
              ExportNamedDeclaration(_, _, _, attributes)
              | ExportAllDeclaration(_, _, attributes) => attributes
              ExportDefaultDeclaration(_) => Absent
              _ => fail("independent export wrapper missing")
            }
            assert_eq(attributes is Present(_), case.attributes_present)
            exact += 1
            if !tokens && !comments {
              nodes += tree.node_count()
              for compact in [false, true] {
                let output = @codegen.print(tree, compact~)
                let again = @parser.parse(
                  source.revise(output).unwrap(),
                  lang=JavaScript,
                  source_type=Module,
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
  assert_eq(sources, 3848)
  assert_eq(exact, 30784)
  assert_eq(trips, 15392)
  assert_eq(families.length(), 14)
  println(
    "independent-export-model cases=\{sources} distinct-sources=\{distinct.length()} families=14 exact-checks=\{exact} semantic-round-trips=\{trips} nodes=\{nodes} checksum=\{checksum}",
  )
}
