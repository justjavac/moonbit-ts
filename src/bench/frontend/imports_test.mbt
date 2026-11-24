///|
test "native import corpus consumes all syntax fields raw values presence and optional tables" {
  let mut checks = 0
  for groups in [1, 32, 1024] {
    for tokens in [false, true] {
      for preserve_parens in [false, true] {
        let bytes = @frontend.import_corpus(groups).unwrap()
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
        let mut imports = 0
        let mut attributes = 0
        let mut specifiers = 0
        let mut empty_attributes = 0
        for index in 0..<result.tree.node_count() {
          let id = @ts.NodeId::from_index(index).unwrap()
          match result.tree.data(id) {
            ImportDeclaration(items, _, presence) => {
              imports += 1
              specifiers += items.length()
              if presence is Present(entries) {
                attributes += entries.length()
                if entries.length() == 0 {
                  empty_attributes += 1
                }
              }
            }
            _ => ()
          }
        }
        assert_eq(imports, groups * 14)
        assert_eq(specifiers, groups * 18)
        assert_eq(attributes, groups * 5)
        assert_eq(empty_attributes, groups)
        assert_true(@frontend.checksum(result) != 0UL)
        let printed = @ts.print(
          result.tree,
          comments=result.comments(),
          compact=true,
        )
        let again = @ts.parse(
          source.revise(printed).unwrap(),
          lang=JavaScript,
          source_type=Module,
          preserve_parens~,
        )
        @exprcheck.verify_round_trip(result, again)
        println(
          "static-import-corpus groups=\{groups} goal=Module tokens=\{tokens} parens=\{preserve_parens} nodes=\{result.tree.node_count()} bytes=\{bytes.length()} imports=\{imports} specifiers=\{specifiers} attributes=\{attributes} empty-attributes=\{empty_attributes}",
        )
        checks += 1
      }
    }
  }
  assert_eq(checks, 12)
}

///|
test "native full consumer observes attributes presence even when semantic child counts are identical" {
  let source = @ts.SourceText(
    b"'m'",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let seen : Map[String, Unit] = Map([])
  for present in [false, true] {
    let builder = @ts.Builder(source)
    let module_source = builder.string_literal({ start: 0, end: 3, })
    let empty = builder.list([])
    let attributes : @ts.ImportAttributes = if present {
      Present(empty)
    } else {
      Absent
    }
    let declared = builder.import_declaration(
      empty,
      module_source,
      { start: 0, end: 3, },
      attributes~,
    )
    let tree = builder.finish(
      builder.program(builder.statement_list([declared]), { start: 0, end: 3, }),
    )
    tree.validate()
    assert_eq(tree.child_count(declared), 1)
    let hash = @frontend.checksum(@ts.ParseResult::from_tree(tree)).to_string()
    assert_false(seen.contains(hash))
    seen[hash] = ()
  }
  assert_eq(seen.length(), 2)
  println("static-import-consumer presence-payloads=2")
}
