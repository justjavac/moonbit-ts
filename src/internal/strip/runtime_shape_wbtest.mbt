///|
test "runtime comparison checks raw-text leaves after type erasure" {
  let original = @parser.parse(
    @source.SourceText(
      b"const name: number = 1; const view = <p id='a'>text</p>;",
      file_id=@source.FileId::from_index(0).unwrap(),
    ),
    lang=Tsx,
  )
  assert_false(original.has_errors())
  for
    (bytes, equal) in [
      (b"const name = 1; const view = <p id='a'>text</p>;", true),
      (b"const other = 1; const view = <p id='a'>text</p>;", false),
      (b"const name = 2; const view = <p id='a'>text</p>;", false),
      (b"const name = 1; const view = <p id='b'>text</p>;", false),
      (b"const name = 1; const view = <p id='a'>changed</p>;", false),
    ] {
    let candidate = @parser.parse(
      @source.SourceText(bytes, file_id=@source.FileId::from_index(0).unwrap()),
      lang=Jsx,
    )
    assert_false(candidate.has_errors())
    assert_eq(runtime_difference(original.tree, candidate.tree) is None, equal)
  }
}

///|
test "runtime child lists preserve the first mismatch after filtering types" {
  let file_id = @source.FileId::from_index(0).unwrap()
  let source = b"{ type T = number; let a: T = 1; let b: T = 2; }"
  let original = @parser.parse(
    @source.SourceText(source, file_id~),
    lang=TypeScript,
  )
  assert_false(original.has_errors())
  let cases : Array[(Bytes, @source.Span?)] = [
    (b"{ let a = 1; let b = 2; }", None),
    (b"{ let a = 4; let b = 5; }", Some({ start: 44, end: 45, })),
    (b"{ let a = 1; }", Some({ start: 0, end: source.length(), })),
  ]
  for (bytes, span) in cases {
    let candidate = @parser.parse(
      @source.SourceText(bytes, file_id~),
      lang=JavaScript,
    )
    assert_false(candidate.has_errors())
    assert_eq(runtime_difference(original.tree, candidate.tree), span)
  }
}
