///|
test "root regexp parts methods load their public owner and validate raw spelling" {
  let source : @ts.SourceText = @ts.SourceText(
    b"/a\\/b/gi",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let token : @ts.Token = {
    kind: RegExpLiteral,
    flags: 0U,
    span: { start: 0, end: source.length(), },
  }
  let parts : @ts.RegExpParts = token.regexp_parts(source)
  assert_eq(parts.pattern, b"a\\/b"[:])
  assert_eq(parts.flags, b"gi"[:])
  assert_eq(parts.mask, 6U)
  let bad = { ..token, flags: 0x80000000U, }
  try bad.regexp_parts(source) catch {
    @ts.RegExpError::InvalidToken => ()
    _ => fail("unexpected root regexp error")
  } noraise {
    _ => fail("unregistered token flags were accepted")
  }
}
