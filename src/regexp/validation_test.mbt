///|
test "complete regexp validates only the selected byte view and keeps owning values" {
  for flags in [0U, 32U, 64U] {
    let source = @source.SourceText(
      b"\xff\xfe(?<name>a)\\k<name>\xff",
      file_id=@source.FileId::from_index(17).unwrap(),
      generation=@source.Generation::from_raw(81UL),
    )
    let input = @regexp.RegExpInput(
      source,
      { start: 2, end: source.length() - 1, },
      flags~,
    )
    let result = @regexp.validate(
      input,
      max_work=10000,
      max_depth=8,
      max_captures=4,
    )
    assert_eq(result.status(), @regexp.RegExpStatus::Valid)
    assert_eq(result.captures(), 1)
    let newer = source.revise(b"broken[").unwrap()
    let failed = @regexp.validate(
      @regexp.RegExpInput(newer, { start: 0, end: newer.length(), }, flags~),
      max_work=10000,
      max_depth=8,
      max_captures=4,
    )
    assert_eq(failed.status(), @regexp.RegExpStatus::Invalid)
    assert_eq(result.input().source().generation().raw(), 81UL)
    assert_eq(result.input().raw(), b"(?<name>a)\\k<name>"[:])
    assert_eq(result.diagnostics().length(), 0)
  }
}

///|
test "complete regexp resource limits preserve every charged prefix and source span" {
  for
    (pattern, flags) in [
      (b"(?<name>(?:a|b)+)\\k<name>", 0U),
      (b"(?i-m:(?<name>\\p{L}+))\\k<name>", 32U),
      (b"(?<name>[[\\q{a|b}]--\\p{RGI_Emoji}])\\k<name>", 64U),
    ] {
    let input = @regexp.RegExpInput(
      @source.SourceText(
        pattern,
        file_id=@source.FileId::from_index(19).unwrap(),
      ),
      { start: 0, end: pattern.length(), },
      flags~,
    )
    let full = @regexp.validate(
      input,
      max_work=100000,
      max_depth=16,
      max_captures=4,
    )
    assert_eq(full.status(), @regexp.RegExpStatus::Valid)
    let mut previous_work = 0
    for work in 0..<full.work() {
      let stopped = @regexp.validate(
        input,
        max_work=work,
        max_depth=16,
        max_captures=4,
      )
      assert_eq(stopped.status(), @regexp.RegExpStatus::Limited)
      assert_true(stopped.work() >= previous_work && stopped.work() <= work)
      previous_work = stopped.work()
      assert_eq(stopped.diagnostics()[0].code, @regexp.RegExpCode::WorkLimit)
      ignore(input.source().slice(stopped.diagnostics()[0].span).unwrap())
    }
    let exact = @regexp.validate(
      input,
      max_work=full.work(),
      max_depth=16,
      max_captures=4,
    )
    assert_eq(exact.status(), @regexp.RegExpStatus::Valid)
    for depth in 0..<full.peak_depth() {
      let stopped = @regexp.validate(
        input,
        max_work=100000,
        max_depth=depth,
        max_captures=4,
      )
      assert_eq(stopped.status(), @regexp.RegExpStatus::Limited)
      assert_eq(stopped.diagnostics()[0].code, @regexp.RegExpCode::DepthLimit)
      assert_eq(stopped.peak_depth(), depth)
    }
    let captures = @regexp.validate(
      input,
      max_work=100000,
      max_depth=16,
      max_captures=0,
    )
    assert_eq(captures.status(), @regexp.RegExpStatus::Limited)
    assert_eq(captures.diagnostics()[0].code, @regexp.RegExpCode::CaptureLimit)
    assert_eq(captures.captures(), 0)
  }
}

///|
test "complete regexp raw mutations terminate with bounded counters and owning diagnostics" {
  let seeds : Array[Bytes] = [
    b"(?<n>a|[b-d])\\k<n>", b"(?i-m:(a)+)", b"[[\\q{ab|c}]&&\\p{ASCII}]", b"[^\\p{RGI_Emoji}]",
    b"\\uD800\\uDC00", b"a{999999999999999999999,1}",
  ]
  let mut checked = 0
  for seed in seeds {
    for offset in 0..<=seed.length() {
      for
        byte in [
          0, 38, 40, 41, 45, 91, 92, 93, 123, 124, 125, 128, 192, 237, 255,
        ] {
        let changed = seed.iter().to_array()
        if offset == changed.length() {
          changed.push(byte.to_byte())
        } else {
          changed[offset] = byte.to_byte()
        }
        let raw = Bytes::from_array(changed)
        let source = @source.SourceText(
          raw,
          file_id=@source.FileId::from_index(23).unwrap(),
        )
        for flags in [0U, 32U, 64U] {
          let input = @regexp.RegExpInput(
            source,
            { start: 0, end: raw.length(), },
            flags~,
          )
          for work in [0, 1, 32, 512] {
            let result = @regexp.validate(
              input,
              max_work=work,
              max_depth=8,
              max_captures=8,
            )
            assert_true(result.work() >= 0 && result.work() <= work)
            assert_true(result.peak_depth() <= 8 && result.captures() <= 8)
            let issues = result.diagnostics()
            assert_eq(
              issues.length(),
              if result.status() == @regexp.RegExpStatus::Valid {
                0
              } else {
                1
              },
            )
            for issue in issues {
              ignore(source.slice(issue.span).unwrap())
            }
            assert_eq(result.input().raw(), raw[:])
            checked += 1
          }
        }
      }
    }
  }
  println("regexp-full raw-mode-budget mutations=\{checked}")
}
