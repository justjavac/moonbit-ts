///|
test "regexp exact General Category Script and binary property aliases" {
  let patterns = [
    b"\\p{L}", b"\\p{Letter}", b"\\P{General_Category=Lu}", b"\\p{gc=Uppercase_Letter}",
    b"\\p{gc=cntrl}", b"\\p{digit}", b"\\p{punct}", b"\\p{Combining_Mark}", b"\\p{LC}",
    b"\\p{Script=Greek}", b"\\P{sc=Grek}", b"\\p{Script_Extensions=Latn}", b"\\P{scx=Latin}",
    b"\\p{sc=Qaai}", b"\\p{scx=Katakana_Or_Hiragana}", b"\\p{sc=Unknown}", b"\\p{ASCII}",
    b"\\P{Any}", b"\\p{Assigned}", b"\\p{AHex}", b"\\p{ASCII_Hex_Digit}", b"\\p{Alpha}",
    b"\\p{Alphabetic}", b"\\p{space}", b"\\p{White_Space}", b"\\p{CWCF}", b"\\p{Emoji_Modifier_Base}",
    b"\\p{EBase}", b"\\p{IDS}", b"\\p{ExtPict}", b"(?<x>\\p{L})\\k<x>\\P{sc=Grek}",
    b"(?i-m:\\p{Lu}|\\P{gc=Ll})+",
  ]
  for pattern in patterns {
    for flags in [32U, 64U] {
      let result = check_pattern(pattern, flags)
      assert_eq(
        result.status(),
        @regexp.RegExpStatus::Valid,
        msg=Show::to_string(pattern),
      )
      assert_eq(result.diagnostics().length(), 0)
    }
  }
  println(
    "regexp-properties exact-fixed-mode-observations=\{patterns.length()*2}",
  )
}

///|
test "regexp property spellings reject loose matching and unlisted aliases" {
  let patterns = [
    b"\\p{l}", b"\\p{letter}", b"\\p{general_category=Lu}", b"\\p{GeneralCategory=Lu}",
    b"\\p{GC=Lu}", b"\\p{gc=uppercase_letter}", b"\\p{gc=UppercaseLetter}", b"\\p{gc=Uppercase-Letter}",
    b"\\p{gc =Lu}", b"\\p{gc= Lu}", b"\\p{gc=Lu }", b"\\p{sc=greek}", b"\\p{Script=GREEK}",
    b"\\p{Script_Extensions=Greek }", b"\\p{Greek}", b"\\p{Grek}", b"\\p{IsGreek}",
    b"\\p{IsAlphabetic}", b"\\p{WSpace}", b"\\p{white_space}", b"\\p{Age=17.0}",
    b"\\p{Block=Basic_Latin}", b"\\p{Line_Break=AL}", b"\\p{Alphabetic=Yes}", b"\\p{ASCII=Yes}",
    b"\\p{Other_ID_Start}", b"\\p{OIDS}", b"\\p{ID_Compat_Math_Start}", b"\\p{Composition_Exclusion}",
    b"\\p{gc=Grek}", b"\\p{sc=Lu}", b"\\p{gc=\\u004C}", b"\\p{\\u0067c=Lu}", b"\\p",
    b"\\pL", b"\\p{", b"\\p{}", b"\\p{=Lu}", b"\\p{gc=}", b"\\p{sc==Latn}", b"\\p{gc=Lu=Ll}",
    b"\\p{gc=Lu", b"\\p{sc=Latin]", b"\\P{}",
  ]
  for pattern in patterns {
    for flags in [32U, 64U] {
      let result = check_pattern(pattern, flags)
      assert_eq(
        result.status(),
        @regexp.RegExpStatus::Invalid,
        msg=Show::to_string(pattern),
      )
      assert_eq(
        result.diagnostics()[0].code,
        @regexp.RegExpCode::InvalidProperty,
      )
    }
  }
  println(
    "regexp-properties exact-rejection-mode-observations=\{patterns.length()*2}",
  )
}

///|
test "regexp property class endpoints legacy identities and string capability" {
  for
    pattern in [
      b"[\\p{L}]", b"[^\\P{ASCII}]", b"[\\p{gc=Lu}-]", b"[-\\p{scx=Latn}]", b"[\\p{L}\\P{L}]",
    ] {
    assert_eq(check_pattern(pattern, 32U).status(), @regexp.RegExpStatus::Valid)
    assert_eq(
      check_pattern(pattern, 64U).status(),
      if pattern == b"[\\p{gc=Lu}-]" || pattern == b"[-\\p{scx=Latn}]" {
        @regexp.RegExpStatus::Invalid
      } else {
        @regexp.RegExpStatus::Valid
      },
    )
  }
  for pattern in [b"[a-\\p{L}]", b"[\\p{L}-z]", b"[\\P{ASCII}-\\p{ASCII}]"] {
    let result = check_pattern(pattern, 32U)
    assert_eq(result.status(), @regexp.RegExpStatus::Invalid)
    assert_eq(result.diagnostics()[0].code, @regexp.RegExpCode::InvalidRange)
  }
  for
    pattern in [
      b"\\p", b"\\P", b"\\p{Greek}", b"\\P{WSpace}", b"\\p{sc=Latin}", b"\\p{gc=Lu}",
      b"\\p{1}", b"[\\p{L}]",
    ] {
    assert_eq(check_pattern(pattern, 0U).status(), @regexp.RegExpStatus::Valid)
  }
  for pattern in [b"\\p{Basic_Emoji}", b"\\p{RGI_Emoji}"] {
    assert_eq(
      check_pattern(pattern, 32U).status(),
      @regexp.RegExpStatus::Invalid,
    )
    assert_eq(check_pattern(pattern, 64U).status(), @regexp.RegExpStatus::Valid)
  }
  for
    pattern in [b"\\P{Basic_Emoji}", b"\\P{RGI_Emoji}", b"\\p{Basic_Emoji=Yes}"] {
    for flags in [32U, 64U] {
      assert_eq(
        check_pattern(pattern, flags).status(),
        @regexp.RegExpStatus::Invalid,
      )
    }
  }
}

///|
test "regexp property work limits remain monotonic through token and lookup" {
  for
    pattern in [
      b"\\p{General_Category=Uppercase_Letter}\\P{Script_Extensions=Latn}", b"\\p{gc=Unknown}",
    ] {
    let source = @source.SourceText(
      pattern,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    let input = @regexp.RegExpInput(
      source,
      { start: 0, end: source.length(), },
      flags=32U,
    )
    let complete = @regexp.validate(
      input,
      max_work=100000,
      max_depth=0,
      max_captures=0,
    )
    assert_true(
      complete.status()
      is (@regexp.RegExpStatus::Valid | @regexp.RegExpStatus::Invalid),
    )
    let used = complete.work()
    assert_true(used > source.length())
    for limit in 0..<used {
      let limited = @regexp.validate(
        input,
        max_work=limit,
        max_depth=0,
        max_captures=0,
      )
      assert_eq(limited.status(), @regexp.RegExpStatus::Limited)
      assert_eq(limited.diagnostics()[0].code, @regexp.RegExpCode::WorkLimit)
      assert_eq(limited.work(), limit)
      ignore(source.slice(limited.diagnostics()[0].span).unwrap())
    }
    let exact = @regexp.validate(
      input,
      max_work=used,
      max_depth=0,
      max_captures=0,
    )
    assert_eq(exact.status(), complete.status())
    assert_eq(exact.work(), used)
  }
}

///|
test "regexp property diagnostics preserve source coordinates and old revision" {
  let source = @source.SourceText(
    b"pre\\p{WSpace}tail",
    file_id=@source.FileId::from_index(12).unwrap(),
    generation=@source.Generation::from_raw(41UL),
  )
  let input = @regexp.RegExpInput(source, { start: 3, end: 13, }, flags=32U)
  let result = @regexp.validate(
    input,
    max_work=10000,
    max_depth=0,
    max_captures=0,
  )
  assert_eq(result.status(), @regexp.RegExpStatus::Invalid)
  assert_eq(result.diagnostics()[0].code, @regexp.RegExpCode::InvalidProperty)
  assert_eq(result.diagnostics()[0].span, { start: 3, end: 13, })
  let next = source.revise(b"\\p{space}").unwrap()
  assert_eq(next.generation().raw(), 42UL)
  assert_eq(result.input().raw(), b"\\p{WSpace}"[:])
  assert_eq(result.input().source().generation().raw(), 41UL)
  let bad_source = @source.SourceText(
    b"\\p{Greek}\xff",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let bad = @regexp.validate(
    @regexp.RegExpInput(
      bad_source,
      { start: 0, end: bad_source.length(), },
      flags=32U,
    ),
    max_work=10000,
    max_depth=0,
    max_captures=0,
  )
  assert_eq(bad.diagnostics()[0].code, @regexp.RegExpCode::InvalidUtf8)
  assert_eq(bad.diagnostics()[0].span, { start: 9, end: 10, })
}

///|
test "regexp Unicode escapes preserve scalar limits and surrogate values with properties" {
  for
    pattern in [
      b"\\u{000000000010FFFF}\\p{Any}", b"[\\u{00000041}-A]\\p{L}", b"[\\u{D800}-\\uD800]\\P{gc=Lu}",
      b"\\uD801\\uDC00\\p{sc=Deseret}",
    ] {
    assert_eq(check_pattern(pattern, 32U).status(), @regexp.RegExpStatus::Valid)
  }
  for
    pattern in [
      b"\\u{110000}\\p{Any}", b"\\u{FFFFFFFFFFFFFFFF}\\p{Any}", b"[A-\\u{40}]\\p{L}",
    ] {
    assert_eq(
      check_pattern(pattern, 32U).status(),
      @regexp.RegExpStatus::Invalid,
    )
  }
}
