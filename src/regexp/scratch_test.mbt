///|
fn scratch_pattern(bytes : Bytes, flags : UInt32) -> @regexp.RegExpInput raise {
  let source = @source.SourceText(
    bytes,
    file_id=@source.FileId::from_index(93).unwrap(),
  )
  @regexp.RegExpInput(source, { start: 0, end: source.length(), }, flags~)
}

///|
test "regexp frames Unicode sets canonical names and references obey exact scratch quotas" {
  let cases : Array[(Bytes, UInt32, Int32)] = [
    (b"(a)", 0U, 1),
    (b"[a]", 0U, 1),
    (b"[a]", 64U, 1),
    (b"[[a]--[b]]", 64U, 2),
    (b"(?<a>x)\\k<a>", 32U, 8),
  ]
  for (bytes, flags, minimum) in cases {
    let input = scratch_pattern(bytes, flags)
    let low = @regexp.validate(
      input,
      max_work=10000,
      max_depth=64,
      max_captures=64,
      max_scratch=minimum - 1,
    )
    assert_eq(
      low.status(),
      Limited,
      msg="\{Repr(bytes)} \{Repr(low.diagnostics())}",
    )
    assert_eq(low.diagnostics().length(), 1)
    assert_eq(low.diagnostics()[0].code, ScratchLimit)
    assert_eq(low.diagnostics()[0].code.id(), 24U)
    assert_true(
      low.input().source().slice(low.diagnostics()[0].span) is Some(_),
    )
    let exact = @regexp.validate(
      input,
      max_work=10000,
      max_depth=64,
      max_captures=64,
      max_scratch=minimum,
    )
    assert_eq(
      exact.status(),
      Valid,
      msg="\{Repr(bytes)} \{Repr(exact.diagnostics())}",
    )
    let complete = @regexp.validate(
      input,
      max_work=10000,
      max_depth=64,
      max_captures=64,
    )
    assert_eq(exact.work(), complete.work())
    assert_eq(exact.captures(), complete.captures())
    assert_eq(exact.peak_depth(), complete.peak_depth())
    assert_eq(low.input().raw(), bytes[:])
  }
  for bytes in [b"", b"a|b+"] {
    assert_eq(
      @regexp.validate(
        scratch_pattern(bytes, 0U),
        max_work=10000,
        max_depth=64,
        max_captures=64,
        max_scratch=0,
      ).status(),
      Valid,
    )
  }
  println(
    "budget-regexp exact-frame-name-and-set-cases=5 zero-temporary-patterns=2 work-and-capture-invariance=5",
  )
}

///|
test "alternative storage is limited even with one named capture and shallow depth" {
  let input = scratch_pattern(
    b"(?<n>a)(?:b)(?:b)(?:b)(?:b)(?:b)(?:b)(?:b)(?:b)(?:b)(?:b)(?:b)(?:b)", 32U,
  )
  let limited = @regexp.validate(
    input,
    max_work=10000,
    max_depth=64,
    max_captures=64,
    max_scratch=16,
  )
  assert_eq(limited.status(), Limited)
  assert_eq(limited.diagnostics()[0].code, ScratchLimit)
  assert_eq(limited.captures(), 1)
  assert_eq(limited.peak_depth(), 1)
  let complete = @regexp.validate(
    input,
    max_work=10000,
    max_depth=64,
    max_captures=64,
    max_scratch=32,
  )
  assert_eq(complete.status(), Valid)
  assert_eq(complete.captures(), 1)
  assert_eq(complete.peak_depth(), 1)
  println("budget-regexp alternatives-beyond-captures=1 shallow-frame-depth=1")
}

///|
test "regexp scratch argument rejection is distinct from grammar and source errors" {
  let input = scratch_pattern(b"(", 0U)
  for value in [-1, 0x10000000, 0x7fffffff] {
    try
      @regexp.validate(
        input,
        max_work=10000,
        max_depth=64,
        max_captures=64,
        max_scratch=value,
      )
    catch {
      @regexp.RegExpInputError::InvalidLimits => ()
      error => fail("unexpected scratch argument error \{Repr(error)}")
    } noraise {
      _ => fail("invalid native scratch limit accepted")
    }
  }
}
