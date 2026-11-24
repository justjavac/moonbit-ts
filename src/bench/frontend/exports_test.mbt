///|
test "native export corpus observes every export family presence and optional tables" {
  let mut checks = 0
  for groups in [1, 32, 1024] {
    for tokens in [false, true] {
      for preserve_parens in [false, true] {
        let bytes = @frontend.export_corpus(groups).unwrap()
        let source = @ts.SourceText(
          bytes,
          file_id=@ts.FileId::from_index(0).unwrap(),
        )
        let result = @ts.parse(
          source,
          lang=JavaScript,
          source_type=Module,
          tokens~,
          preserve_parens~,
        )
        assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
        result.tree.validate()
        let mut named = 0
        let mut defaults = 0
        let mut stars = 0
        let mut specs = 0
        let mut attrs = 0
        let mut empty = 0
        for index in 0..<result.tree.node_count() {
          let id = @ts.NodeId::from_index(index).unwrap()
          let attributes : @ts.ImportAttributes = match result.tree.data(id) {
            ExportNamedDeclaration(_, items, _, attributes) => {
              named += 1
              specs += items.length()
              attributes
            }
            ExportAllDeclaration(_, _, attributes) => {
              stars += 1
              attributes
            }
            ExportDefaultDeclaration(_) => {
              defaults += 1
              Absent
            }
            _ => Absent
          }
          if attributes is Present(entries) {
            attrs += entries.length()
            if entries.length() == 0 {
              empty += 1
            }
          }
        }
        assert_eq(named, groups * 15)
        assert_eq(stars, groups * 4)
        assert_eq(defaults, 1)
        assert_eq(specs, groups * 8)
        assert_eq(attrs, groups * 6)
        assert_eq(empty, groups * 2)
        assert_true(@frontend.checksum(result) != 0UL)
        let output = @ts.print(
          result.tree,
          comments=result.comments(),
          compact=true,
        )
        let again = @ts.parse(
          source.revise(output).unwrap(),
          lang=JavaScript,
          source_type=Module,
          preserve_parens~,
        )
        @exprcheck.verify_round_trip(result, again)
        assert_eq(
          @ts.print(again.tree, comments=again.comments(), compact=true),
          output,
        )
        println(
          "static-export-corpus groups=\{groups} nodes=\{result.tree.node_count()} bytes=\{bytes.length()} named=\{named} stars=\{stars} defaults=\{defaults} specifiers=\{specs} attributes=\{attrs} empty-attributes=\{empty}",
        )
        checks += 1
      }
    }
  }
  assert_eq(checks, 12)
}

///|
test "full export consumers distinguish empty attribute presence and child zero" {
  let source = @ts.SourceText(
    b"'m'",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let span : @ts.Span = { start: 0, end: 3, }
  let seen : Map[String, Unit] = Map([])
  let structural : Map[String, Unit] = Map([])
  for all in [false, true] {
    for present in [false, true] {
      let builder = @ts.Builder(source)
      let module_source = builder.string_literal(span)
      assert_eq(module_source.raw(), 0U)
      let empty = builder.list([])
      let attributes : @ts.ImportAttributes = if present {
        Present(empty)
      } else {
        Absent
      }
      let declared = if all {
        builder.export_all_declaration(module_source, span, attributes~)
      } else {
        builder.export_named_declaration(
          empty,
          span,
          source=Present(module_source),
          attributes~,
        )
      }
      let tree = builder.finish(
        builder.program(builder.statement_list([declared]), span),
      )
      tree.validate()
      assert_eq(tree.child_count(declared), 1)
      assert_eq(tree.child_at(declared, 0), module_source)
      let hash = @frontend.checksum(@ts.ParseResult::from_tree(tree)).to_string()
      let fingerprint = @ast_v2.fingerprint(tree).to_string()
      assert_false(seen.contains(hash))
      assert_false(structural.contains(fingerprint))
      seen[hash] = ()
      structural[fingerprint] = ()
    }
  }
  assert_eq(seen.length(), 4)
  assert_eq(structural.length(), 4)
  println(
    "static-export-consumer empty-presence-payloads=4 structural-payloads=4 child-zero=4",
  )
}
