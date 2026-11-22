///|
test "ordinary literals retain byte spellings and regexp slash boundaries in both print modes" {
  for
    bytes in [
      b"true;false;null;this;0xffn;123_456n;", b"f(/a/,/=/g);/a/ / 2;6 / /b/;(/[/]/u) / /c/y;",
      b"/*before*/ /a\\/b/g; //after\ntrue;", b"var a=077;var b=08.5;var c='\\1';var d='\\8';",
    ] {
    for compact in [false, true] {
      for preserve_parens in [false, true] {
        let result = @parser.parse(
          source(bytes),
          lang=JavaScript,
          source_type=Script,
          preserve_parens~,
        )
        assert_false(result.has_errors())
        let printed = @codegen.print(
          result.tree,
          comments=result.comments(),
          compact~,
        )
        let again = @parser.parse(
          source(printed),
          lang=JavaScript,
          source_type=Script,
          preserve_parens~,
        )
        assert_false(again.has_errors())
        again.tree.validate()
        assert_eq(
          @codegen.print(again.tree, comments=again.comments(), compact~),
          printed,
        )
      }
    }
  }
}

///|
test "synthetic Boolean null and this values print without raw literal source" {
  let builder = @ast.Builder(source(b""))
  let empty : @source.Span = { start: 0, end: 0, }
  let yes = builder.boolean_literal(true, empty, flags=@ast.SYNTHETIC)
  let no = builder.boolean_literal(false, empty, flags=@ast.SYNTHETIC)
  let null = builder.null_literal(empty, flags=@ast.SYNTHETIC)
  let this_value = builder.this_expression(empty, flags=@ast.SYNTHETIC)
  let statements : Array[@ast.NodeId] = []
  for node in [yes, no, null, this_value] {
    statements.push(builder.expression_statement(node, empty))
  }
  let root = builder.program(builder.list(statements), empty)
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(@codegen.print(tree, compact=true), b"true;false;null;this;")
}
