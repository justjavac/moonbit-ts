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
  for lang in [@parser.Lang::Jsx, TypeScript, Tsx] {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      let parsed = @parser.parse(source(b"value;"), lang~, source_type~)
      assert_eq(parsed.tree.lang(), lang)
      try @codegen.print(parsed.tree) catch {
        @ast.AstError::InvalidPayload => ()
        error => fail("unexpected unsupported root output \{Repr(error)}")
      } noraise {
        _ => fail("non JavaScript root was printed")
      }
    }
  }
  assert_eq(checked, 6)
  println(
    "program-root-printer source-goals=3 semantic-fixed-points=6 unsupported-roots=9",
  )
}
