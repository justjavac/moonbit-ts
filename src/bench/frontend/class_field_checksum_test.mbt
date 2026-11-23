///|
test "field consumer distinguishes metadata when source spans roles IDs and edges are identical" {
  let source = @ts.SourceText(b"x", file_id=@ts.FileId::from_index(0).unwrap())
  let span : @ts.Span = { start: 0, end: 1, }
  let seen : Map[UInt64, Unit] = Map([])
  for computed in [false, true] {
    for is_static in [false, true] {
      let builder = @ts.Builder(source)
      let key = builder.identifier(span, role=Name)
      let field = builder.property_definition(
        key,
        Some(key),
        span,
        computed~,
        is_static~,
      )
      let body = builder.class_body(builder.list([field]), span)
      let declared = builder.class_declaration(Some(key), None, body, span)
      let tree = builder.finish(builder.program(builder.list([declared]), span))
      tree.validate()
      assert_eq(tree.node_count(), 5)
      assert_eq(tree.child_count(field), 2)
      assert_eq(tree.child_at(field, 0), key)
      assert_eq(tree.child_at(field, 1), key)
      let result = @ts.ParseResult::from_tree(tree, lang=JavaScript)
      let hash = @frontend.checksum(result)
      assert_false(seen.contains(hash), msg="field metadata was not consumed")
      seen[hash] = ()
    }
  }
  assert_eq(seen.length(), 4)
}
