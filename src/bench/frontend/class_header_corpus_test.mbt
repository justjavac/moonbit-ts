///|
test "class header corpus preserves complete semantic fields roles raw bytes and comments after printing" {
  assert_true(@frontend.class_header_corpus(0) is None)
  assert_true(@frontend.class_header_corpus(1025) is None)
  for groups in [1, 16, 128] {
    for preserve_parens in [false, true] {
      for tokens in [false, true] {
        let bytes = @frontend.class_header_corpus(groups).unwrap()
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
        let mut declarations = 0
        let mut expressions = 0
        let mut bodies = 0
        for index in 0..<parsed.tree.node_count() {
          let id = @ts.NodeId::from_index(index).unwrap()
          match parsed.tree.data(id) {
            ClassDeclaration(name, _, body) => {
              assert_true(name is Some(_))
              assert_eq(parsed.tree.kind(body), ClassBody)
              declarations += 1
            }
            ClassExpression(_, _, body) => {
              assert_eq(parsed.tree.kind(body), ClassBody)
              expressions += 1
            }
            ClassBody(items) => {
              assert_eq(items.length(), 0)
              bodies += 1
            }
            _ => ()
          }
        }
        assert_eq(bodies, declarations + expressions)
        assert_eq(declarations, 12 * groups)
        assert_eq(expressions, 18 * groups)
        assert_eq(
          parsed.tree.node_count(),
          (if preserve_parens { 291 } else { 278 }) * groups + 1,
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
            source_type=Module,
            preserve_parens~,
          )
          assert_false(
            again.has_errors(),
            msg="parens=\{preserve_parens} compact=\{compact} output=\{Repr(output)} diagnostics=\{Repr(again.diagnostics())}",
          )
          @exprcheck.verify_round_trip(parsed, again)
          assert_eq(
            @ts.print(again.tree, comments=again.comments(), compact~),
            output,
          )
        }
        println(
          "class-header-corpus groups=\{groups} parens=\{preserve_parens} tokens=\{tokens} nodes=\{parsed.tree.node_count()} bytes=\{bytes.length()} declarations=\{declarations} expressions=\{expressions} bodies=\{bodies}",
        )
      }
    }
  }
}
