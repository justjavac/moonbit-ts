///|
test "native Unicode identifiers print raw spelling and facade owns name errors" {
  let source = @ts.SourceText(
    b"const \xe4\xb8\xad=1;let \\u0061=\xe4\xb8\xad;\\u0061=2;",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let result = @ts.parse(source, lang=JavaScript, tokens=true)
  assert_false(result.has_errors())
  let mut seen = false
  for token in result.tokens() {
    if (token.flags & 2U) != 0U {
      assert_eq(token.identifier_text(source), b"a")
      seen = true
    }
  }
  assert_true(seen)
  let printed = @ts.print(result.tree, comments=result.comments())
  let reparsed = @ts.parse(source.revise(printed).unwrap(), lang=JavaScript)
  assert_false(reparsed.has_errors())
  assert_eq(@ts.print(reparsed.tree, comments=reparsed.comments()), printed)
}
