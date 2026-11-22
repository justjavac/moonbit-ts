///|
test "prototype parser accepts Unicode escaped and contextual binding names" {
  let source = @source.SourceText(
    b"const \xe4\xb8\xad=1;let \\u0061=\xe4\xb8\xad;function constructor(async){return async;}constructor(\\u0061);",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, tokens=true)
  assert_false(result.has_errors())
  result.tree.validate()
  assert_true(
    result.tokens().any(token => (token.flags & @lexer.HAS_ESCAPE) != 0U),
  )
}

///|
test "escaped grammar keywords and reserved bindings do not become valid statements" {
  for
    bytes in [
      b"c\\u006fnst x=1;", b"const \\u0069f=1;", b"const await=1;", b"const private=1;",
      b"#x;",
    ] {
    let source = @source.SourceText(
      bytes,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    let result = @parser.parse(source, lang=JavaScript)
    assert_true(result.has_errors())
    result.tree.validate()
  }
}
