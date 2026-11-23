///|
test "method consumer distinguishes all metadata with source spans roles IDs and edges held identical" {
  let source = @ts.SourceText(
    b"constructor",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let span : @ts.Span = { start: 0, end: source.length(), }
  let seen : Map[UInt64, Unit] = Map([])
  for kind in [@ts.MethodKind::Method, Get, Set, Constructor] {
    for computed in [false, true] {
      for is_static in [false, true] {
        if kind == Constructor && (computed || is_static) {
          continue
        }
        let builder = @ts.Builder(source)
        let key = builder.identifier(span, role=Name)
        let block = builder.block(builder.list([]), span)
        let function = builder.function_expression(
          None,
          builder.list([]),
          block,
          span,
        )
        let item = builder.method_definition(
          key,
          function,
          span,
          kind~,
          computed~,
          is_static~,
        )
        let body = builder.class_body(builder.list([item]), span)
        let declared = builder.class_declaration(Some(key), None, body, span)
        let tree = builder.finish(
          builder.program(builder.list([declared]), span),
        )
        tree.validate()
        assert_eq(tree.node_count(), 7)
        assert_eq(tree.extras_count(), 10)
        assert_eq(tree.child_count(item), 2)
        assert_eq(tree.child_at(item, 0), key)
        assert_eq(tree.child_at(item, 1), function)
        let result = @ts.ParseResult::from_tree(tree, lang=JavaScript)
        let hash = @frontend.checksum(result)
        assert_false(
          seen.contains(hash),
          msg="method metadata was not consumed",
        )
        seen[hash] = ()
      }
    }
  }
  assert_eq(seen.length(), 13)
}
