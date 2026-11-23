///|
test "class method corpus checks real member census and complete semantic print consumption at all scales" {
  assert_true(@frontend.class_method_corpus(0) is None)
  assert_true(@frontend.class_method_corpus(1025) is None)
  for groups in [1, 16, 128] {
    for preserve_parens in [false, true] {
      for tokens in [false, true] {
        let bytes = @frontend.class_method_corpus(groups).unwrap()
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
        parsed.tree.validate()
        let tree = parsed.tree
        let mut methods = 0
        let mut constructors = 0
        let mut getters = 0
        let mut setters = 0
        let mut computed = 0
        let mut statics = 0
        let mut private = 0
        let mut asynchronous = 0
        let mut generators = 0
        let mut fields = 0
        let mut bodies = 0
        for index in 0..<tree.node_count() {
          let id = @ts.NodeId::from_index(index).unwrap()
          match tree.data(id) {
            MethodDefinition(key, value, kind, is_computed, is_static) => {
              methods += 1
              if kind == Constructor {
                constructors += 1
              }
              if kind == Get {
                getters += 1
              }
              if kind == Set {
                setters += 1
              }
              if is_computed {
                computed += 1
              }
              if is_static {
                statics += 1
              }
              if tree.kind(key) == PrivateIdentifier {
                private += 1
              }
              let flags = tree.flags(value)
              if (flags & @ts.ASYNC) != 0U {
                asynchronous += 1
              }
              if (flags & @ts.GENERATOR) != 0U {
                generators += 1
              }
              assert_eq(tree.flags(id), 0U)
              if !is_computed && tree.kind(key) == Identifier {
                assert_eq(tree.identifier_role(key), Name)
              }
            }
            PropertyDefinition(_, _, _, _) => fields += 1
            ClassBody(members) => {
              bodies += 1
              assert_true(members.length() > 0)
              for offset in 0..<members.length() {
                assert_true(
                  tree.kind(tree.list_at(members, offset))
                  is (PropertyDefinition | MethodDefinition),
                )
              }
            }
            _ => ()
          }
        }
        assert_eq(methods, 66 * groups)
        assert_eq(constructors, 2 * groups)
        assert_eq(getters, 2 * groups)
        assert_eq(setters, 2 * groups)
        assert_eq(computed, 8 * groups)
        assert_eq(statics, 4 * groups)
        assert_eq(private, 5 * groups)
        assert_eq(asynchronous, 4 * groups)
        assert_eq(generators, 3 * groups)
        assert_eq(fields, 6 * groups)
        assert_eq(bodies, 15 * groups)
        let checksum = @frontend.checksum(parsed)
        assert_true(checksum != 0UL)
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
          "class-method-corpus groups=\{groups} parens=\{preserve_parens} tokens=\{tokens} nodes=\{tree.node_count()} bytes=\{bytes.length()} methods=\{methods} constructors=\{constructors} getters=\{getters} setters=\{setters} computed=\{computed} static=\{statics} private=\{private} async=\{asynchronous} generators=\{generators} fields=\{fields} bodies=\{bodies}",
        )
      }
    }
  }
}
