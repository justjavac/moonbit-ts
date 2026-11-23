///|
test "full native consumer observes all twelve Program language and goal values" {
  let source = @ts.SourceText(
    b"value;",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let seen : Map[String, Unit] = Map([])
  for lang in [@ts.Lang::JavaScript, Jsx, TypeScript, Tsx] {
    for source_type in [@ts.SourceType::Script, Module, CommonJs] {
      let builder = @ts.Builder(source)
      let identifier = builder.identifier({ start: 0, end: 5, })
      let statement = builder.expression_statement(identifier, {
        start: 0,
        end: 6,
      })
      let body = builder.statement_list([statement])
      let tree = builder.finish(
        builder.program(body, { start: 0, end: 6, }, lang~, source_type~),
      )
      tree.validate()
      let result = @ts.ParseResult::from_tree(tree)
      assert_eq(result.lang, lang)
      assert_eq(result.source_type, source_type)
      let checksum = @frontend.checksum(result).to_string()
      assert_false(
        seen.contains(checksum),
        msg="Program metadata did not participate in consumption",
      )
      seen[checksum] = ()
    }
  }
  assert_eq(seen.length(), 12)
  println("program-full-consumer languages=4 source-goals=3 unique-payloads=12")
}
