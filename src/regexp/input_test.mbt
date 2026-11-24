///|
test "regexp mode validates every stable flag mask and rejects unknown bits" {
  let mut valid = 0
  let mut conflicts = 0
  for raw in 0..<256 {
    let mask = raw.reinterpret_as_uint()
    if (raw & 96) == 96 {
      try @regexp.RegExpMode::from_flags(mask) catch {
        @regexp.RegExpInputError::InvalidFlags(actual) =>
          assert_eq(actual, mask)
        _ => fail("wrong flag-contract failure")
      } noraise {
        _ => fail("u/v conflict accepted")
      }
      conflicts += 1
    } else {
      let expected : @regexp.RegExpMode = if (raw & 64) != 0 {
        UnicodeSets
      } else if (raw & 32) != 0 {
        Unicode
      } else {
        Legacy
      }
      assert_eq(@regexp.RegExpMode::from_flags(mask), expected)
      valid += 1
    }
  }
  for mask in [256U, 511U, 0x1000000U, 0x80000000U, 0xffffffffU] {
    try @regexp.RegExpMode::from_flags(mask) catch {
      @regexp.RegExpInputError::InvalidFlags(actual) => assert_eq(actual, mask)
      _ => fail("wrong unknown-bit failure")
    } noraise {
      _ => fail("unknown mask bit accepted")
    }
  }
  assert_eq(valid, 192)
  assert_eq(conflicts, 64)
  println(
    "regexp-input flag-masks=256 valid=192 uv-conflicts=64 unknown-masks=5",
  )
}

///|
test "regexp input owns exact UTF8 view coordinates and survives source revision" {
  let original = @source.SourceText(
    b"xx/a\xe4\xb8\xad\xf0\x9f\x98\x80+/vyy"[2:14],
    file_id=@source.FileId::from_index(19).unwrap(),
    generation=@source.Generation::from_raw(42UL),
  )
  let input = @regexp.RegExpInput(original, { start: 1, end: 10, }, flags=194U)
  assert_eq(input.raw(), b"a\xe4\xb8\xad\xf0\x9f\x98\x80+")
  assert_eq(input.span(), { start: 1, end: 10, })
  assert_eq(input.flags(), 194U)
  assert_eq(input.mode(), UnicodeSets)
  assert_eq(input.source().file_id().raw(), 19U)
  assert_eq(input.source().generation().raw(), 42UL)
  let revision = original.revise(b"different").unwrap()
  assert_eq(revision.generation().raw(), 43UL)
  assert_eq(input.raw(), b"a\xe4\xb8\xad\xf0\x9f\x98\x80+")
  assert_eq(input.source().generation().raw(), 42UL)
  let empty = @regexp.RegExpInput(original, { start: 12, end: 12, })
  assert_eq(empty.raw(), b""[:])
  assert_eq(empty.mode(), Legacy)
  println(
    "regexp-input subview-byte-coordinates=1 old-owning-revision=1 empty-pattern=1",
  )
}

///|
test "regexp input distinguishes range and flag failures without certifying grammar" {
  let source = @source.SourceText(
    b"[(",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let input = @regexp.RegExpInput(source, { start: 0, end: 2, })
  assert_eq(input.raw(), b"[("[:])
  let invalid_ranges : Array[@source.Span] = [
    { start: -1, end: 1, },
    { start: 2, end: 1, },
    { start: 0, end: 3, },
    { start: 2147483647, end: 2147483647, },
  ]
  for span in invalid_ranges {
    try @regexp.RegExpInput(source, span, flags=96U) catch {
      @regexp.RegExpInputError::InvalidSpan(actual) => assert_eq(actual, span)
      _ => fail("range failure must precede conflicting flags")
    } noraise {
      _ => fail("invalid source range accepted")
    }
  }
  let malformed = @source.SourceText(
    b"\xff",
    file_id=@source.FileId::from_index(1).unwrap(),
  )
  let raw = @regexp.RegExpInput(malformed, { start: 0, end: 1, }, flags=32U)
  assert_eq(raw.raw(), b"\xff"[:])
  println(
    "regexp-input invalid-ranges=4 explicit-no-grammar-certification=1 raw-invalid-UTF8=1",
  )
}
