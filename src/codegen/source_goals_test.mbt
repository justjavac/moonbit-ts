///|
test "printer reads checked root language and preserves every JavaScript source goal" {
  let bytes = b"class C{static{this.value=1;}async m(){return await value;}}"
  let mut checked = 0
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    let parsed = @parser.parse(source(bytes), lang=JavaScript, source_type~)
    assert_false(parsed.has_errors())
    for compact in [false, true] {
      let printed = @codegen.print(parsed.tree, compact~)
      let again = @parser.parse(
        parsed.source().revise(printed).unwrap(),
        lang=JavaScript,
        source_type~,
      )
      @exprcheck.verify_round_trip(parsed, again)
      assert_eq(again.tree.source_type(), source_type)
      assert_eq(@codegen.print(again.tree, compact~), printed)
      checked += 1
    }
  }
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    let jsx = @parser.parse(source(b"value;"), lang=Jsx, source_type~)
    assert_eq(@codegen.print(jsx.tree, compact=true), b"value;")
    let tsx = @parser.parse(source(b"value;"), lang=Tsx, source_type~)
    assert_eq(tsx.tree.lang(), @parser.Lang::Tsx)
    assert_eq(@codegen.print(tsx.tree, compact=true), b"value;")
  }
  assert_eq(checked, 6)
  println(
    "program-root-printer source-goals=3 semantic-fixed-points=6 jsx-goals=3 tsx-goals=3",
  )
}
