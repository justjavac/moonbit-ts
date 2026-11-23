///|
test "static private corpus validates every direct block and dense owning declaration table at all scales" {
  assert_true(@frontend.class_static_corpus(0) is None)
  assert_true(@frontend.class_static_corpus(1025) is None)
  for groups in [1, 16, 128] {
    for preserve_parens in [false, true] {
      for tokens in [false, true] {
        let bytes = @frontend.class_static_corpus(groups).unwrap()
        let source = @ts.SourceText(
          bytes,
          file_id=@ts.FileId::from_index(0).unwrap(),
        )
        let parsed = @ts.parse(
          source,
          lang=JavaScript,
          source_type=Module,
          preserve_parens~,
          tokens~,
        )
        assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
        let tree = parsed.tree
        tree.validate()
        let mut blocks = 0
        let mut statements = 0
        let mut private_fields = 0
        let mut private_methods = 0
        let mut bodies = 0
        for index in 0..<tree.node_count() {
          let id = @ts.NodeId::from_index(index).unwrap()
          match tree.data(id) {
            StaticBlock(body) => {
              blocks += 1
              statements += body.length()
              assert_eq(tree.child_count(id), body.length())
              assert_true(
                tree
                .source()
                .slice(tree.span(id))
                .unwrap()
                .has_prefix(b"static"),
              )
              assert_eq(tree.flags(id), 0U)
              for offset in 0..<body.length() {
                let child = tree.list_at(body, offset)
                assert_eq(tree.child_at(id, offset), child)
                assert_true(tree.kind(child).is_statement_list_item())
              }
            }
            PropertyDefinition(key, _, _, _) =>
              if tree.kind(key) == PrivateIdentifier {
                private_fields += 1
              }
            MethodDefinition(key, _, _, _, _) =>
              if tree.kind(key) == PrivateIdentifier {
                private_methods += 1
              }
            ClassBody(items) => {
              bodies += 1
              for offset in 0..<items.length() {
                assert_true(
                  tree.kind(tree.list_at(items, offset))
                  is (StaticBlock | PropertyDefinition | MethodDefinition),
                )
              }
            }
            _ => ()
          }
        }
        assert_eq(
          tree.node_count(),
          (if preserve_parens { 735 } else { 734 }) * groups + 1,
        )
        assert_eq(blocks, 16 * groups)
        assert_eq(statements, 24 * groups)
        assert_eq(private_fields, 39 * groups)
        assert_eq(private_methods, 38 * groups)
        assert_eq(bodies, 8 * groups)
        assert_true(@frontend.checksum(parsed) != 0UL)
        for compact in [false, true] {
          let output = @ts.print(tree, comments=parsed.comments(), compact~)
          let again = @ts.parse(
            source.revise(output).unwrap(),
            lang=JavaScript,
            source_type=Module,
            preserve_parens~,
          )
          assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
          @exprcheck.verify_round_trip(parsed, again)
          assert_eq(
            @ts.print(again.tree, comments=again.comments(), compact~),
            output,
          )
          assert_true(@frontend.checksum(again) != 0UL)
        }
        println(
          "class-static-corpus groups=\{groups} parens=\{preserve_parens} tokens=\{tokens} nodes=\{tree.node_count()} bytes=\{bytes.length()} blocks=\{blocks} statements=\{statements} private-fields=\{private_fields} private-methods=\{private_methods} class-bodies=\{bodies}",
        )
      }
    }
  }
}
