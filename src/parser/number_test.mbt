///|
test "prototype parser accepts radix separator and non-octal float raw spellings" {
  for source_type in [@parser.SourceType::Module, Script, CommonJs] {
    let result = @parser.parse(
      @source.SourceText(
        b"const a=0xF_F;let b=0B10;var c=0o077;a=.1_2e+3_4;",
        file_id=@source.FileId::from_index(0).unwrap(),
      ),
      lang=JavaScript,
      source_type~,
    )
    assert_false(result.has_errors())
    result.tree.validate()
  }
  let script = @parser.parse(
    @source.SourceText(
      b"var a=077;var b=08.5e2;",
      file_id=@source.FileId::from_index(0).unwrap(),
    ),
    lang=JavaScript,
    source_type=Script,
  )
  assert_false(script.has_errors())
}

///|
test "module legacy numeric forms fail and raw BigInt is an ordinary primary" {
  for bytes in [b"var a=00;", b"var a=077;", b"var a=08.5;", b"var a=09e2;"] {
    let result = @parser.parse(
      @source.SourceText(bytes, file_id=@source.FileId::from_index(0).unwrap()),
      lang=JavaScript,
    )
    assert_true(result.has_errors())
    assert_true(result.diagnostics().any(d => d.code.id() == 1011U))
    result.tree.validate()
  }
  let result = @parser.parse(
    @source.SourceText(
      b"const a=0xffn;",
      file_id=@source.FileId::from_index(0).unwrap(),
    ),
    lang=JavaScript,
  )
  assert_false(result.has_errors())
  let declaration = result.tree.child_at(
    result.tree.child_at(result.tree.root(), 0),
    0,
  )
  assert_eq(
    result.tree.kind(result.tree.child_at(declaration, 1)),
    BigIntLiteral,
  )
  result.tree.validate()
}
