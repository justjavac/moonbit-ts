///|
test "Program stores every language and root goal without extra child or payload records" {
  let source = @source.SourceText(
    b"value;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let mut checked = 0
  for lang in [@ast.Lang::JavaScript, Jsx, TypeScript, Tsx] {
    for source_type in [@ast.SourceType::Script, Module, CommonJs] {
      let builder = @ast.Builder(source)
      let name = builder.identifier({ start: 0, end: 5, })
      let statement = builder.expression_statement(name, { start: 0, end: 6, })
      let body = builder.statement_list([statement])
      let root = builder.program(
        body,
        { start: 0, end: 6, },
        lang~,
        source_type~,
      )
      let tree = builder.finish(root)
      tree.validate()
      assert_eq(
        tree.data(root),
        @ast.NodeData::Program(body, lang, source_type),
      )
      assert_eq(tree.lang(), lang)
      assert_eq(tree.source_type(), source_type)
      assert_eq(tree.node_count(), 3)
      assert_eq(tree.extras_count(), 1)
      assert_eq(tree.child_count(root), 1)
      assert_eq(tree.child_at(root, 0), statement)
      assert_eq(tree.span(root), { start: 0, end: 6, })
      checked += 1
    }
  }
  assert_eq(checked, 12)
  println("program-root-metadata languages=4 source-goals=3 layouts=12")
}
