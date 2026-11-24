///|
fn check_pattern(
  pattern : Bytes,
  flags : UInt32,
) -> @regexp.RegExpValidation raise {
  let source = @source.SourceText(
    pattern,
    file_id=@source.FileId::from_index(7).unwrap(),
  )
  @regexp.validate(
    @regexp.RegExpInput(source, { start: 0, end: source.length(), }, flags~),
    max_work=100000,
    max_depth=128,
    max_captures=128,
  )
}

///|
test "regexp ordinary atoms assertions alternatives and arbitrary precision quantifiers" {
  let valid = [
    b"", b"a", b"a|b", b"|a|", b".", b"a*?", b"a+?", b"a??", b"(?:)", b"(a)", b"(?:a|b){2,4}?",
    b"(?=a)a", b"(?!b)a", b"(?<=a)b", b"(?<!a)b", b"\\bword\\B", b"\\d{1,}", b"\\w\\S",
    b"\\0", b"\\x41", b"\\u0041", b"\\uD800", b"\\uD800\\uDC00", b"\\1(a)", b"a{000000000000001}",
    b"a{0,999999999999999999999999999999}", b"a{18446744073709551616,18446744073709551617}",
    b"a{00018446744073709551617,18446744073709551617}", b"\\/", b"\\^\\$\\*\\+\\?\\(\\)\\[\\]\\{\\}\\|\\\\",
  ]
  let invalid = [
    b")", b"(", b"(?:", b"*", b"a**", b"^*", b"\\b+", b"(?<=a)*", b"(?<!a)?", b"a{2,1}",
    b"{1}", b"a{1,2}??", b"\\", b"(?z:a)", b"a{18446744073709551617,18446744073709551616}",
  ]
  for flags in [0U, 32U, 64U] {
    for pattern in valid {
      assert_eq(
        check_pattern(pattern, flags).status(),
        @regexp.RegExpStatus::Valid,
        msg=pattern.to_string(),
      )
    }
    for pattern in invalid {
      assert_eq(
        check_pattern(pattern, flags).status(),
        @regexp.RegExpStatus::Invalid,
        msg=pattern.to_string(),
      )
    }
  }
  println(
    "regexp-basic ordinary-valid=\{valid.length()*3} ordinary-invalid=\{invalid.length()*3}",
  )
}

///|
test "regexp Annex B braces escapes assertion quantifiers and class endpoints" {
  let legacy_only = [
    b"a{", b"a{,1}", b"a{1, 2}", b"a{1a}", b"}", b"]", b"\\x", b"\\u", b"\\u{}",
    b"\\a", b"\\8", b"\\9", b"\\123", b"\\118", b"\\c", b"\\c_", b"\\c8", b"[\\c8]",
    b"[\\c_]", b"[\\d-a]", b"[a-\\d]", b"[\\d-\\w]", b"(?=a)+", b"(?!a)?",
  ]
  for pattern in legacy_only {
    assert_eq(
      check_pattern(pattern, 0U).status(),
      @regexp.RegExpStatus::Valid,
      msg=pattern.to_string(),
    )
    assert_eq(
      check_pattern(pattern, 32U).status(),
      @regexp.RegExpStatus::Invalid,
      msg=pattern.to_string(),
    )
  }
  let classes = [
    b"[]", b"[^]", b"[a-z]", b"[a-]", b"[-a]", b"[--a]", b"[a-b-c]", b"[\\b-\\t]",
    b"[\\d]", b"[\\uD800-\\uDFFF]", b"[\\x00-\\x7F]", b"[[\\]]",
  ]
  for pattern in classes {
    for flags in [0U, 32U] {
      assert_eq(
        check_pattern(pattern, flags).status(),
        @regexp.RegExpStatus::Valid,
        msg=pattern.to_string(),
      )
    }
    assert_eq(
      check_pattern(pattern, 64U).status(),
      @regexp.RegExpStatus::Unsupported,
    )
  }
  for pattern in [b"[", b"[^", b"[a", b"[z-a]", b"[a--]", b"[\\"] {
    for flags in [0U, 32U] {
      assert_eq(
        check_pattern(pattern, flags).status(),
        @regexp.RegExpStatus::Invalid,
        msg=pattern.to_string(),
      )
    }
  }
  println(
    "regexp-basic Annex-B-pairs=\{legacy_only.length()} classes=\{classes.length()*2} v-pending=\{classes.length()}",
  )
}

///|
test "regexp code points surrogate pairs and code unit class range semantics" {
  for
    pattern in [
      b"\\u{0}", b"\\u{10FFFF}", b"\\u{D800}", b"\\u{000000000010ffff}",
    ] {
    for flags in [32U, 64U] {
      assert_eq(
        check_pattern(pattern, flags).status(),
        @regexp.RegExpStatus::Valid,
      )
    }
  }
  for
    pattern in [
      b"\\u{110000}", b"\\u{}", b"\\u{0x1}", b"\\u{1_0}", b"\\u{FFFFFFFFFF}", b"\\u{000110000}",
      b"\\u{10ffff",
    ] {
    for flags in [32U, 64U] {
      assert_eq(
        check_pattern(pattern, flags).status(),
        @regexp.RegExpStatus::Invalid,
      )
    }
  }
  let paired = b"[\\uD800\\uDC00-\\uE000]"
  assert_eq(check_pattern(paired, 0U).status(), @regexp.RegExpStatus::Valid)
  assert_eq(check_pattern(paired, 32U).status(), @regexp.RegExpStatus::Invalid)
  let raw = b"[\xf0\x9f\x98\x80-\xf0\x9f\x98\x81]"
  assert_eq(check_pattern(raw, 0U).status(), @regexp.RegExpStatus::Invalid)
  assert_eq(check_pattern(raw, 32U).status(), @regexp.RegExpStatus::Valid)
  for pattern in [b"\\u{61}", b"\\u{110000}"] {
    assert_eq(check_pattern(pattern, 0U).status(), @regexp.RegExpStatus::Valid)
  }
}

///|
test "regexp decisions preserve source coordinates ownership and unsupported rules" {
  let source = @source.SourceText(
    b"xx/[z-a]/u",
    file_id=@source.FileId::from_index(19).unwrap(),
    generation=@source.Generation::from_raw(42UL),
  )
  let result = @regexp.validate(
    @regexp.RegExpInput(source, { start: 3, end: 8, }, flags=32U),
    max_work=1000,
    max_depth=10,
    max_captures=10,
  )
  assert_eq(result.status(), @regexp.RegExpStatus::Invalid)
  assert_eq(result.diagnostics().length(), 1)
  assert_eq(result.diagnostics()[0].code, @regexp.RegExpCode::InvalidRange)
  assert_eq(result.diagnostics()[0].span, { start: 4, end: 7, })
  let revision = source.revise(b"a").unwrap()
  assert_eq(revision.generation().raw(), 43UL)
  assert_eq(result.input().source().generation().raw(), 42UL)
  assert_eq(result.input().raw(), b"[z-a]"[:])
  let source = @source.SourceText(
    b"xx\xf0\x80\x80\x80",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let bad = @regexp.validate(
    @regexp.RegExpInput(source, { start: 2, end: 6, }),
    max_work=1000,
    max_depth=10,
    max_captures=10,
  )
  assert_eq(bad.status(), @regexp.RegExpStatus::Invalid)
  assert_eq(bad.diagnostics()[0].code, @regexp.RegExpCode::InvalidUtf8)
  assert_eq(bad.diagnostics()[0].span, { start: 2, end: 3, })
  for
    (pattern, code) in [
      (b"(?<name>a)", @regexp.RegExpCode::UnsupportedGroup),
      (b"(?i:a)", @regexp.RegExpCode::UnsupportedGroup),
      (b"\\k<name>", @regexp.RegExpCode::UnsupportedReference),
      (b"\\p{ASCII}", @regexp.RegExpCode::UnsupportedProperty),
    ] {
    let pending = check_pattern(pattern, 32U)
    assert_eq(pending.status(), @regexp.RegExpStatus::Unsupported)
    assert_eq(pending.diagnostics()[0].code, code)
  }
}

///|
test "regexp resource limits stay bounded and retain unsuccessful lookahead work" {
  let source = @source.SourceText(
    b"(?:ab|cd){00002,00004}?",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let input = @regexp.RegExpInput(
    source,
    { start: 0, end: source.length(), },
    flags=32U,
  )
  let result = @regexp.validate(
    input,
    max_work=10000,
    max_depth=2,
    max_captures=2,
  )
  assert_eq(result.status(), @regexp.RegExpStatus::Valid)
  assert_true(result.work() > source.length())
  assert_eq(
    @regexp.validate(input, max_work=result.work(), max_depth=2, max_captures=2).status(),
    @regexp.RegExpStatus::Valid,
  )
  let stopped = @regexp.validate(
    input,
    max_work=result.work() - 1,
    max_depth=2,
    max_captures=2,
  )
  assert_eq(stopped.status(), @regexp.RegExpStatus::Limited)
  assert_eq(stopped.diagnostics()[0].code, @regexp.RegExpCode::WorkLimit)
  assert_eq(stopped.work(), result.work() - 1)
  let bytes : Array[Byte] = []
  for _ in 0..<5000 {
    bytes.push(b'(')
    bytes.push(b'?')
    bytes.push(b':')
  }
  bytes.push(b'a')
  for _ in 0..<5000 {
    bytes.push(b')')
  }
  let deep = @source.SourceText(
    Bytes::from_array(bytes),
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let depth = @regexp.validate(
    @regexp.RegExpInput(deep, { start: 0, end: deep.length(), }),
    max_work=100000,
    max_depth=8,
    max_captures=2,
  )
  assert_eq(depth.status(), @regexp.RegExpStatus::Limited)
  assert_eq(depth.diagnostics()[0].code, @regexp.RegExpCode::DepthLimit)
  assert_eq(depth.peak_depth(), 8)
  let source = @source.SourceText(
    b"(a)(b)",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let captures = @regexp.validate(
    @regexp.RegExpInput(source, { start: 0, end: source.length(), }),
    max_work=1000,
    max_depth=2,
    max_captures=1,
  )
  assert_eq(captures.status(), @regexp.RegExpStatus::Limited)
  assert_eq(captures.diagnostics()[0].code, @regexp.RegExpCode::CaptureLimit)
  assert_eq(captures.captures(), 1)
  for (work, depth, captures) in [(-1, 2, 2), (2, -1, 2), (2, 2, -1)] {
    try
      @regexp.validate(
        input,
        max_work=work,
        max_depth=depth,
        max_captures=captures,
      )
    catch {
      @regexp.RegExpInputError::InvalidLimits => ()
      _ => fail("wrong negative-limit error")
    } noraise {
      _ => fail("negative limit accepted")
    }
  }
  println(
    "regexp-basic limits=work/depth/capture negative-configs=3 nonrecursive-depth-input=5000",
  )
}
