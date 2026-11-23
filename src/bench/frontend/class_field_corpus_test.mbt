///|
test "class field corpus verifies actual member counts roles UTF8 and complete semantic print round trips" {
  assert_true(@frontend.class_field_corpus(0) is None)
  assert_true(@frontend.class_field_corpus(1025) is None)
  for groups in [1, 16, 128] {
    for preserve_parens in [false, true] {
      for tokens in [false, true] {
        let bytes = @frontend.class_field_corpus(groups).unwrap()
        let source = @ts.SourceText(
          bytes,
          file_id=@ts.FileId::from_index(0).unwrap(),
        )
        let result = @ts.parse(
          source,
          lang=JavaScript,
          source_type=Module,
          preserve_parens~,
          tokens~,
        )
        assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
        result.tree.validate()
        let mut fields = 0
        let mut initialized = 0
        let mut computed = 0
        let mut statics = 0
        let mut private = 0
        let mut bodies = 0
        for index in 0..<result.tree.node_count() {
          let id = @ts.NodeId::from_index(index).unwrap()
          match result.tree.data(id) {
            PropertyDefinition(key, value, is_computed, is_static) => {
              fields += 1
              if value is Some(_) {
                initialized += 1
              }
              if is_computed {
                computed += 1
              }
              if is_static {
                statics += 1
              }
              if result.tree.kind(key) == PrivateIdentifier {
                private += 1
              }
              if !is_computed && result.tree.kind(key) == Identifier {
                assert_eq(result.tree.identifier_role(key), Name)
              }
              assert_eq(result.tree.flags(id), 0U)
            }
            ClassBody(members) => {
              bodies += 1
              assert_true(members.length() > 0)
              for index in 0..<members.length() {
                assert_eq(
                  result.tree.kind(result.tree.list_at(members, index)),
                  PropertyDefinition,
                )
              }
            }
            _ => ()
          }
        }
        assert_eq(fields, 107 * groups)
        assert_eq(initialized, 100 * groups)
        assert_eq(computed, 9 * groups)
        assert_eq(statics, 4 * groups)
        assert_eq(private, 4 * groups)
        assert_eq(bodies, 15 * groups)
        assert_eq(
          result.tree.node_count(),
          (if preserve_parens { 587 } else { 584 }) * groups + 1,
        )
        for compact in [false, true] {
          let output = @ts.print(
            result.tree,
            comments=result.comments(),
            compact~,
          )
          let again = @ts.parse(
            source.revise(output).unwrap(),
            lang=JavaScript,
            source_type=Module,
            preserve_parens~,
          )
          assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
          @exprcheck.verify_round_trip(result, again)
          assert_eq(
            @ts.print(again.tree, comments=again.comments(), compact~),
            output,
          )
        }
        println(
          "class-field-corpus groups=\{groups} parens=\{preserve_parens} tokens=\{tokens} nodes=\{result.tree.node_count()} bytes=\{bytes.length()} fields=\{fields} initialized=\{initialized} computed=\{computed} static=\{statics} private=\{private} bodies=\{bodies}",
        )
      }
    }
  }
}
