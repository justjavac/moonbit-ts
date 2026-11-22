///|
test "resource name and duplicate spans retain UTF8 bytes and exact UTF16 coordinates" {
  let source = input(
    b"/*\xf0\x9f\x98\x80*/\r\n{using \xe5\x87\xbd=src,\xf0\x90\x90\x80=value;}",
  )
  let result = @parser.parse(
    source,
    lang=JavaScript,
    resource_management=Tc39V1,
    tokens=true,
  )
  assert_false(result.has_errors())
  let block = result.tree.child_at(result.tree.root(), 0)
  let statement = result.tree.child_at(block, 0)
  guard result.tree.data(statement) is VariableStatement(Using, declarations) else {
    fail("expected resource fields")
  }
  let first = result.tree.child_at(result.tree.list_at(declarations, 0), 0)
  let second = result.tree.child_at(result.tree.list_at(declarations, 1), 0)
  assert_eq(result.tree.span(first), { start: 17, end: 20, })
  assert_eq(result.tree.span(second), { start: 25, end: 29, })
  assert_eq(result.tree.raw_text(first), b"\xe5\x87\xbd")
  assert_eq(result.tree.raw_text(second), b"\xf0\x90\x90\x80")
  let map = @source.LineMap(source)
  assert_eq(map.position(17), {
    byte_offset: 17,
    utf16_offset: 15,
    line: 1,
    column: 7,
  })
  assert_eq(map.position(25), {
    byte_offset: 25,
    utf16_offset: 21,
    line: 1,
    column: 13,
  })
  assert_eq(map.position(29).column, 15)
  assert_eq(map.byte_offset(1, 13), 25)
  try map.position(26) catch {
    @source.LineMapError::ByteOffsetInsideScalar(26) => ()
    _ => fail("wrong UTF8 interior position failure")
  } noraise {
    _ => fail("split resource identifier scalar")
  }
  let duplicate = source
    .revise(b"/*\xf0\x9f\x98\x80*/\r\n{using \xe5\x87\xbd=src,\\u{51fd}=src;}")
    .unwrap()
  for preserve_parens in [false, true] {
    let failed = @parser.parse(
      duplicate,
      lang=JavaScript,
      resource_management=Tc39V1,
      preserve_parens~,
    )
    assert_eq(failed.diagnostics().length(), 1)
    assert_eq(failed.diagnostics()[0].code, DuplicateBinding)
    assert_eq(failed.diagnostics()[0].span, { start: 25, end: 33, })
    assert_eq(
      duplicate.slice(failed.diagnostics()[0].span),
      Some(b"\\u{51fd}"[:]),
    )
    assert_eq(@source.LineMap(duplicate).position(25).utf16_offset, 21)
    failed.tree.validate()
  }
}
