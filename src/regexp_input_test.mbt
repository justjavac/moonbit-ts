///|
test "facade exposes native regexp result methods and diagnostic fields" {
  let source = @ts.SourceText(
    b"a**",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let result : @ts.RegExpValidation = @ts.validate_regexp(
    @ts.RegExpInput(source, { start: 0, end: source.length(), }),
    max_work=1000,
    max_depth=10,
    max_captures=10,
  )
  assert_eq(result.status(), @ts.RegExpStatus::Invalid)
  let diagnostic : @ts.RegExpDiagnostic = result.diagnostics()[0]
  assert_eq(diagnostic.code, @ts.RegExpCode::NothingToRepeat)
  assert_eq(diagnostic.span, { start: 2, end: 3, })
  assert_eq(result.input().raw(), b"a**"[:])
  assert_true(result.work() > 0)
}

///|
test "facade regexp inputs load their public owner and retain original source metadata" {
  let source : @ts.SourceText = @ts.SourceText(
    b"/a+/giu",
    file_id=@ts.FileId::from_index(2).unwrap(),
    generation=@ts.Generation::from_raw(7UL),
  )
  let input : @ts.RegExpInput = @ts.RegExpInput(
    source,
    { start: 1, end: 3, },
    flags=38U,
  )
  assert_eq(input.raw(), b"a+"[:])
  assert_eq(input.flags(), 38U)
  assert_eq(input.mode(), @ts.RegExpMode::Unicode)
  assert_eq(input.source().file_id().raw(), 2U)
  assert_eq(input.source().generation().raw(), 7UL)
  assert_eq(@ts.RegExpMode::from_flags(0U), @ts.RegExpMode::Legacy)
  try @ts.RegExpMode::from_flags(96U) catch {
    @ts.RegExpInputError::InvalidFlags(actual) => assert_eq(actual, 96U)
    _ => fail("facade regexp error owner was lost")
  } noraise {
    _ => fail("facade accepted conflicting u/v")
  }
}
