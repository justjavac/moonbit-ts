///|
test "prototype strings accept Unicode escapes and strict-safe line continuations" {
  let source = @source.SourceText(
    b"const x='\\uD800';let y='\\x61\\u{1f600}';var z='a\\\r\nb';",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  result.tree.validate()
}

///|
test "Module rejects legacy string escapes while Script retains their raw spelling" {
  for bytes in [b"var x='\\01';", b"var x='\\8';", b"var x='\\09';"] {
    let source = @source.SourceText(
      bytes,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    let module_result = @parser.parse(source, lang=JavaScript)
    assert_true(module_result.has_errors())
    assert_true(module_result.diagnostics().any(d => d.code.id() == 1012U))
    let script_result = @parser.parse(
      source,
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(script_result.has_errors())
    script_result.tree.validate()
  }
  let invalid = @parser.parse(
    @source.SourceText(
      b"const x='\\u{110000}';let y=1;",
      file_id=@source.FileId::from_index(0).unwrap(),
    ),
    lang=JavaScript,
  )
  assert_true(invalid.has_errors())
  invalid.tree.validate()
}
