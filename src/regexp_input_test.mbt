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
