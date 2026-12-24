///|
test "regexp v nested unions intersections subtractions and range restrictions" {
  let valid = [
    b"[]", b"[^]", b"[a]", b"[a-z]", b"[[a-z][0-9]]", b"[[a-z]&&\\p{L}]", b"[\\p{L}--[A-Z]]",
    b"[a&&b&&c]", b"[a--b--c]", b"[[a-b]&&[b-c]]", b"[[a]--[b]--[c]]", b"[[^a]&&[^b]]",
    b"[\\b-\\t]", b"[\\x00-\\x7F]", b"[\\uD800-\\uDFFF]", b"[😀-😁]", b"[\\-]",
    b"[a\\-z]", b"[&]", b"[a&&\\&]", b"[a--&]", b"[\\p{L}\\P{ASCII}]", b"[\\P{sc=Grek}&&[a]]",
  ]
  let invalid = [
    b"[", b"[[a]", b"[a-b&&c]", b"[a&&b-c]", b"[a\\p{L}&&b]", b"[a&&b--c]", b"[a--b&&c]",
    b"[a&&]", b"[&&a]", b"[a--]", b"[--a]", b"[a---b]", b"[a&&&b]", b"[a&&&]", b"[a-]",
    b"[-a]", b"[a-b-c]", b"[a--b-c]", b"[z-a]", b"[\\p{L}-z]", b"[a-\\d]", b"[a-\\q{b}]",
    b"[\\q{a}-z]", b"[/]", b"[(]", b"[)]", b"[{]", b"[}]", b"[|]",
  ]
  for pattern in valid {
    let result = check_pattern(pattern, 64U)
    assert_eq(
      result.status(),
      @regexp.RegExpStatus::Valid,
      msg=Show::to_string(pattern),
    )
    assert_eq(result.diagnostics().length(), 0)
    assert_eq(result.captures(), 0)
  }
  for pattern in invalid {
    let result = check_pattern(pattern, 64U)
    assert_eq(
      result.status(),
      @regexp.RegExpStatus::Invalid,
      msg=Show::to_string(pattern),
    )
    assert_eq(result.diagnostics().length(), 1)
    ignore(result.input().source().slice(result.diagnostics()[0].span).unwrap())
  }
  println(
    "regexp-v fixed-valid=\{valid.length()} fixed-invalid=\{invalid.length()}",
  )
}

///|
test "regexp v reserved double punctuators and exact escaped characters" {
  let doubles = [
    b'&', b'!', b'#', b'$', b'%', b'*', b'+', b',', b'.', b':', b';', b'<', b'=',
    b'>', b'?', b'@', b'^', b'`', b'~',
  ]
  for value in doubles {
    let single = Bytes::from_array([b'[', b'a', value, b']'])
    let doubled = Bytes::from_array([b'[', b'a', value, value, b']'])
    let escaped = Bytes::from_array([b'[', b'\\', value, b'\\', value, b']'])
    let q_doubled = Bytes::from_array([
      b'[', b'\\', b'q', b'{', value, value, b'}', b']',
    ])
    let q_escaped = Bytes::from_array([
      b'[', b'\\', b'q', b'{', b'\\', value, b'\\', value, b'}', b']',
    ])
    assert_eq(
      check_pattern(single, 64U).status(),
      @regexp.RegExpStatus::Valid,
      msg=Show::to_string(single),
    )
    assert_eq(
      check_pattern(doubled, 64U).status(),
      @regexp.RegExpStatus::Invalid,
      msg=Show::to_string(doubled),
    )
    assert_eq(
      check_pattern(escaped, 64U).status(),
      @regexp.RegExpStatus::Valid,
      msg=Show::to_string(escaped),
    )
    assert_eq(
      check_pattern(q_doubled, 64U).status(),
      @regexp.RegExpStatus::Invalid,
      msg=Show::to_string(q_doubled),
    )
    assert_eq(
      check_pattern(q_escaped, 64U).status(),
      @regexp.RegExpStatus::Valid,
      msg=Show::to_string(q_escaped),
    )
  }
  for value in [b'(', b')', b'[', b']', b'{', b'}', b'/', b'-', b'\\', b'|'] {
    let escaped = Bytes::from_array([b'[', b'\\', value, b']'])
    assert_eq(
      check_pattern(escaped, 64U).status(),
      @regexp.RegExpStatus::Valid,
      msg=Show::to_string(escaped),
    )
  }
  for
    pattern in [
      b"[\\_]", b"[\\a]", b"[\\B]", b"[\\c0]", b"[\\01]", b"\\&", b"\\q{a}",
    ] {
    assert_eq(
      check_pattern(pattern, 64U).status(),
      @regexp.RegExpStatus::Invalid,
    )
  }
  assert_eq(
    check_pattern(b"[\\&]", 32U).status(),
    @regexp.RegExpStatus::Invalid,
  )
  assert_eq(
    check_pattern(b"[a&&b-c]", 32U).status(),
    @regexp.RegExpStatus::Valid,
  )
  assert_eq(
    check_pattern(b"[a--b]", 32U).status(),
    @regexp.RegExpStatus::Invalid,
  )
  assert_eq(check_pattern(b"[^^]", 64U).status(), @regexp.RegExpStatus::Valid)
  assert_eq(check_pattern(b"\\q{a}", 0U).status(), @regexp.RegExpStatus::Valid)
  println(
    "regexp-v reserved-double-checks=\{doubles.length()*5} syntax-escaped=10",
  )
}

///|
test "regexp v q alternatives empty strings and code point cardinality" {
  let valid = [
    b"[\\q{}]", b"[\\q{a}]", b"[\\q{a|b}]", b"[\\q{ab|c}]", b"[\\q{a|}]", b"[\\q{a||b}]",
    b"[\\q{||}]", b"[\\q{\n}]", b"[\\q{\\(\\)\\[\\]}]", b"[^\\q{a|b}]", b"[^\\q{😀}]",
    b"[^\\q{\\uD800\\uDC00|a}]", b"[\\q{ab}&&a]", b"[^\\q{ab}&&a]", b"[^\\q{}&&a]",
    b"[^a&&\\q{ab}]", b"[^a--\\q{ab}]", b"[^\\q{a}--\\q{ab}]", b"[[^\\q{a}]&&\\q{ab}]",
  ]
  let invalid = [
    b"[\\q]", b"[\\q{]", b"[\\q{a]", b"[\\q{\\p{L}}]", b"[\\q{\\d}]", b"[\\q{[a]}]",
    b"[\\q{a-b}]", b"[\\q{a/b}]", b"[\\q{a(b)}]", b"[^\\q{}]", b"[^\\q{ab}]", b"[^\\q{a|}]",
    b"[^\\q{a||b}]", b"[^\\q{||}]", b"[^\\q{\\u{D800}\\uDC00}]", b"[^\\q{\\uD800😀}]",
    b"[^\\q{ab}--a]", b"[^a\\q{ab}]", b"[^[\\q{ab}]]",
  ]
  for pattern in valid {
    assert_eq(
      check_pattern(pattern, 64U).status(),
      @regexp.RegExpStatus::Valid,
      msg=Show::to_string(pattern),
    )
  }
  for pattern in invalid {
    assert_eq(
      check_pattern(pattern, 64U).status(),
      @regexp.RegExpStatus::Invalid,
      msg=Show::to_string(pattern),
    )
  }
  for pattern in [b"[^\\q{}]", b"[^\\q{ab}]", b"[^\\q{ab}--a]"] {
    let result = check_pattern(pattern, 64U)
    assert_eq(
      result.diagnostics()[0].code,
      @regexp.RegExpCode::InvalidStringNegation,
    )
  }
  assert_eq(
    check_pattern(b"[\\q{a}]", 32U).status(),
    @regexp.RegExpStatus::Invalid,
  )
  println(
    "regexp-v string-fixed-valid=\{valid.length()} invalid=\{invalid.length()}",
  )
}

///|
test "regexp v all normative properties of strings and complement propagation" {
  for
    (positive, negative) in [
      (b"\\p{Basic_Emoji}", b"\\P{Basic_Emoji}"),
      (b"\\p{Emoji_Keycap_Sequence}", b"\\P{Emoji_Keycap_Sequence}"),
      (b"\\p{RGI_Emoji_Modifier_Sequence}", b"\\P{RGI_Emoji_Modifier_Sequence}"),
      (b"\\p{RGI_Emoji_Flag_Sequence}", b"\\P{RGI_Emoji_Flag_Sequence}"),
      (b"\\p{RGI_Emoji_Tag_Sequence}", b"\\P{RGI_Emoji_Tag_Sequence}"),
      (b"\\p{RGI_Emoji_ZWJ_Sequence}", b"\\P{RGI_Emoji_ZWJ_Sequence}"),
      (b"\\p{RGI_Emoji}", b"\\P{RGI_Emoji}"),
    ] {
    assert_eq(
      check_pattern(positive, 64U).status(),
      @regexp.RegExpStatus::Valid,
    )
    assert_eq(
      check_pattern(positive, 32U).status(),
      @regexp.RegExpStatus::Invalid,
    )
    let result = check_pattern(negative, 64U)
    assert_eq(result.status(), @regexp.RegExpStatus::Invalid)
    assert_eq(result.diagnostics()[0].code, @regexp.RegExpCode::InvalidProperty)
  }
  for
    pattern in [
      b"[\\p{Basic_Emoji}]", b"\\p{RGI_Emoji}+", b"[^\\p{RGI_Emoji}&&\\p{ASCII}]",
      b"[^\\p{ASCII}--\\p{RGI_Emoji}]", b"[^\\q{a}--\\p{Basic_Emoji}]", b"[^\\p{RGI_Emoji}&&[a]]",
    ] {
    assert_eq(
      check_pattern(pattern, 64U).status(),
      @regexp.RegExpStatus::Valid,
      msg=Show::to_string(pattern),
    )
  }
  for
    pattern in [
      b"[^\\p{Basic_Emoji}]", b"[^\\p{RGI_Emoji}--a]", b"[^a\\p{RGI_Emoji}]", b"\\p{Basic_Emoji=Yes}",
      b"\\p{RGI_Emoji_Sequence}",
    ] {
    assert_eq(
      check_pattern(pattern, 64U).status(),
      @regexp.RegExpStatus::Invalid,
      msg=Show::to_string(pattern),
    )
  }
}

///|
test "regexp v nested classes remain nonrecursive and share group depth budget" {
  let values : Array[Byte] = []
  for _ in 0..<4096 {
    values.push(b'[')
  }
  values.push(b'a')
  for _ in 0..<4096 {
    values.push(b']')
  }
  let source = @source.SourceText(
    Bytes::from_array(values),
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let input = @regexp.RegExpInput(
    source,
    { start: 0, end: source.length(), },
    flags=64U,
  )
  let complete = @regexp.validate(
    input,
    max_work=1000000,
    max_depth=4096,
    max_captures=0,
  )
  assert_eq(complete.status(), @regexp.RegExpStatus::Valid)
  assert_eq(complete.peak_depth(), 4096)
  for limit in [0, 1, 32, 4095] {
    let result = @regexp.validate(
      input,
      max_work=1000000,
      max_depth=limit,
      max_captures=0,
    )
    assert_eq(result.status(), @regexp.RegExpStatus::Limited)
    assert_eq(result.diagnostics()[0].code, @regexp.RegExpCode::DepthLimit)
    assert_eq(result.peak_depth(), limit)
  }
  let mixed = check_pattern(b"(([[\\q{a}]]))", 64U)
  assert_eq(mixed.status(), @regexp.RegExpStatus::Valid)
  assert_eq(mixed.peak_depth(), 4)
  assert_eq(mixed.captures(), 2)
  let escaped = check_pattern(b"[\\q{\\(\\)\\[\\]}](a)", 64U)
  assert_eq(escaped.status(), @regexp.RegExpStatus::Valid)
  assert_eq(escaped.captures(), 1)
  for
    pattern in [
      b"(?<x>[\\q{a|b}]|[\\p{ASCII}])\\k<x>", b"(?<n>[\\q{a}])|(?<n>[a])",
    ] {
    assert_eq(check_pattern(pattern, 64U).status(), @regexp.RegExpStatus::Valid)
  }
}

///|
test "regexp v every charged budget value stops with original source coordinates" {
  for pattern in [b"[[\\q{ab|c}]&&\\p{ASCII}]", b"[^\\q{}--a]"] {
    let source = @source.SourceText(
      pattern,
      file_id=@source.FileId::from_index(13).unwrap(),
      generation=@source.Generation::from_raw(51UL),
    )
    let input = @regexp.RegExpInput(
      source,
      { start: 0, end: source.length(), },
      flags=64U,
    )
    let complete = @regexp.validate(
      input,
      max_work=100000,
      max_depth=4,
      max_captures=0,
    )
    let used = complete.work()
    assert_true(
      complete.status()
      is (@regexp.RegExpStatus::Valid | @regexp.RegExpStatus::Invalid),
    )
    for limit in 0..<used {
      let result = @regexp.validate(
        input,
        max_work=limit,
        max_depth=4,
        max_captures=0,
      )
      assert_eq(result.status(), @regexp.RegExpStatus::Limited)
      assert_eq(result.work(), limit)
      assert_eq(result.diagnostics()[0].code, @regexp.RegExpCode::WorkLimit)
      ignore(source.slice(result.diagnostics()[0].span).unwrap())
    }
    let exact = @regexp.validate(
      input,
      max_work=used,
      max_depth=4,
      max_captures=0,
    )
    assert_eq(exact.status(), complete.status())
    assert_eq(exact.input().source().generation().raw(), 51UL)
  }
  let source = @source.SourceText(
    b"pre[^\\q{ab}]tail",
    file_id=@source.FileId::from_index(11).unwrap(),
    generation=@source.Generation::from_raw(71UL),
  )
  let result = @regexp.validate(
    @regexp.RegExpInput(source, { start: 3, end: 12, }, flags=64U),
    max_work=1000,
    max_depth=1,
    max_captures=0,
  )
  assert_eq(
    result.diagnostics()[0].code,
    @regexp.RegExpCode::InvalidStringNegation,
  )
  assert_eq(result.diagnostics()[0].span, { start: 3, end: 12, })
  let revision = source.revise(b"[a]").unwrap()
  assert_eq(revision.generation().raw(), 72UL)
  assert_eq(result.input().raw(), b"[^\\q{ab}]"[:])
  let bad_source = @source.SourceText(
    b"[^\\q{ab}]\xff",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let bad = @regexp.validate(
    @regexp.RegExpInput(
      bad_source,
      { start: 0, end: bad_source.length(), },
      flags=64U,
    ),
    max_work=1000,
    max_depth=4,
    max_captures=0,
  )
  assert_eq(bad.diagnostics()[0].code, @regexp.RegExpCode::InvalidUtf8)
}
