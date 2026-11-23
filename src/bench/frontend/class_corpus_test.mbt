///|
test "combined class corpus retains complete payload consumption source goals and printable native owners" {
  assert_true(@frontend.class_corpus(0) is None)
  assert_true(@frontend.class_corpus(1025) is None)
  for groups in [1, 4, 32] {
    for source_type in [@ts.SourceType::Script, Module, CommonJs] {
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          let bytes = @frontend.class_corpus(groups).unwrap()
          let source = @ts.SourceText(
            bytes,
            file_id=@ts.FileId::from_index(0).unwrap(),
          )
          let parsed = @ts.parse(
            source,
            lang=JavaScript,
            source_type~,
            preserve_parens~,
            tokens~,
          )
          assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
          let tree = parsed.tree
          tree.validate()
          let mut bodies = 0
          let mut statics = 0
          let mut fields = 0
          let mut methods = 0
          let mut private_keys = 0
          for index in 0..<tree.node_count() {
            let id = @ts.NodeId::from_index(index).unwrap()
            match tree.data(id) {
              ClassBody(_) => bodies += 1
              StaticBlock(_) => statics += 1
              PropertyDefinition(key, _, _, _) => {
                fields += 1
                if tree.kind(key) == PrivateIdentifier {
                  private_keys += 1
                }
              }
              MethodDefinition(key, _, _, _, _) => {
                methods += 1
                if tree.kind(key) == PrivateIdentifier {
                  private_keys += 1
                }
              }
              _ => ()
            }
          }
          assert_eq(statics, 16 * groups)
          assert_eq(bodies, 69 * groups)
          assert_eq(methods, 107 * groups)
          assert_eq(fields, 152 * groups)
          assert_eq(private_keys, 88 * groups)
          assert_eq(
            tree.node_count(),
            (if preserve_parens { 2401 } else { 2381 }) * groups + 1,
          )
          assert_true(@frontend.checksum(parsed) != 0UL)
          for compact in [false, true] {
            let printed = @ts.print(tree, comments=parsed.comments(), compact~)
            let again = @ts.parse(
              source.revise(printed).unwrap(),
              lang=JavaScript,
              source_type~,
              preserve_parens~,
              tokens~,
            )
            @exprcheck.verify_round_trip(parsed, again)
            assert_eq(
              @ts.print(again.tree, comments=again.comments(), compact~),
              printed,
            )
            assert_true(@frontend.checksum(again) != 0UL)
          }
          println(
            "class-stage-corpus groups=\{groups} goal=\{Repr(source_type)} parens=\{preserve_parens} tokens=\{tokens} nodes=\{tree.node_count()} bytes=\{bytes.length()} bodies=\{bodies} static-blocks=\{statics} fields=\{fields} methods=\{methods} private-keys=\{private_keys}",
          )
        }
      }
    }
  }
}
