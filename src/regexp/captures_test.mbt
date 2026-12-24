///|
test "regexp canonical scalar names and forward named references in every mode" {
  let valid = [
    b"(?<a>x)\\k<a>", b"\\k<a>(?<a>x)", b"(?<\\u0061>x)\\k<a>", b"(?<a>x)\\k<\\u0061>",
    b"(?<\\u{61}>x)\\k<a>", b"(?<\xe4\xb8\xad>x)\\k<\xe4\xb8\xad>", b"(?<\xf0\x90\x90\x80>x)\\k<\\u{10400}>",
    b"(?<\\uD801\\uDC00>x)\\k<\xf0\x90\x90\x80>", b"(?<_$0>x)\\k<_$0>", b"(?<await>x)\\k<await>",
    b"(?<a\\u200C>x)\\k<a\\u200C>", b"(?<e\\u0301>x)(?<\\u00E9>y)", b"(?<x>a)\\1",
    b"\\1(?<x>a)", b"(?<x>(a))(?=(b))\\3\\k<x>", b"\\b(?<word>\\w+)\\k<word>\\B",
  ]
  for flags in [0U, 32U, 64U] {
    for pattern in valid {
      assert_eq(
        check_pattern(pattern, flags).status(),
        @regexp.RegExpStatus::Valid,
        msg=Show::to_string(pattern),
      )
    }
  }
  for flags in [0U, 32U, 64U] {
    let result = check_pattern(b"(?<x>(a))(?=(b))\\3\\k<x>", flags)
    assert_eq(result.captures(), 3)
    assert_eq(result.diagnostics().length(), 0)
  }
  println(
    "regexp-captures canonical-forward-mode-cases=\{valid.length()*3} numeric-capture-count=3",
  )
}

///|
test "regexp duplicate names follow structural disjunction rather than matching" {
  let exclusive = [
    b"(?<x>a)|(?<x>b)", b"(?:(?<x>a)|(?<x>b))", b"(?:(?<x>a)|(?<x>b))+", b"(?:(?<x>a)|(?<x>b)){0}",
    b"(?:(?<x>a)|(?<x>b))|(?<x>c)", b"(?:(?<x>a)|(?:(?<x>b)|(?<x>c)))", b"(?:(?:(?<x>a)|(?<x>b))|(?<x>c))|(?<x>d)",
    b"(?=(?<x>a))|(?!(?<x>b))", b"(?i:(?<x>a))|(?-i:(?<x>b))", b"(?<x>a)|(?<\\u0078>b)",
    b"((?<x>a)|(?<x>b))((?<y>c)|(?<y>d))", b"\\k<x>(?:(?<x>a)|(?<x>b))",
  ]
  let coexist = [
    b"(?<x>a)(?<x>b)", b"(?<x>a(?<x>b))", b"(?:(?<x>a)|b)(?<x>c)", b"(?:(?<x>a)|(?:(?<x>b)|(?<x>c))(?<x>d))",
    b"(?=(?<x>a))(?!(?<x>b))", b"(?<x>a){0}(?<x>b){0}", b"(?<x>a)(?<\\u0078>b)",
    b"(?<x>(?<x>a)|b)",
  ]
  for flags in [0U, 32U, 64U] {
    for pattern in exclusive {
      assert_eq(
        check_pattern(pattern, flags).status(),
        @regexp.RegExpStatus::Valid,
        msg=Show::to_string(pattern),
      )
    }
    for pattern in coexist {
      let result = check_pattern(pattern, flags)
      assert_eq(
        result.status(),
        @regexp.RegExpStatus::Invalid,
        msg=Show::to_string(pattern),
      )
      assert_eq(result.diagnostics()[0].code, @regexp.RegExpCode::DuplicateName)
    }
  }
  println(
    "regexp-captures exclusive=\{exclusive.length()*3} coexist=\{coexist.length()*3}",
  )
}

///|
test "regexp name roles malformed escapes and unbound canonical references" {
  let invalid_names = [
    b"(?<>x)", b"(?<1>x)", b"(?<a-b>x)", b"(?<\\uD800>x)", b"(?<\\u{D800}>x)", b"(?<\xf0\x9f\x98\x80>x)",
    b"(?<a\\x61>x)", b"(?<\\u{}>x)", b"(?<\\u{110000}>x)", b"(?<\\u200C>x)", b"(?<a x)",
    b"(?<a",
  ]
  for flags in [0U, 32U, 64U] {
    for pattern in invalid_names {
      let result = check_pattern(pattern, flags)
      assert_eq(
        result.status(),
        @regexp.RegExpStatus::Invalid,
        msg=Show::to_string(pattern),
      )
      assert_eq(result.diagnostics()[0].code, @regexp.RegExpCode::InvalidName)
    }
    for
      pattern in [
        b"\\k<a>(?<b>x)", b"(?<a>x)\\k<b>", b"(?<e\\u0301>x)\\k<\\u00E9>",
      ] {
      let result = check_pattern(pattern, flags)
      assert_eq(result.status(), @regexp.RegExpStatus::Invalid)
      assert_eq(result.diagnostics()[0].code, @regexp.RegExpCode::UnboundName)
    }
  }
  assert_eq(
    check_pattern(b"\\k<not-a-name>", 0U).status(),
    @regexp.RegExpStatus::Valid,
  )
  assert_eq(check_pattern(b"[\\k]", 0U).status(), @regexp.RegExpStatus::Valid)
  for flags in [0U, 32U] {
    let result = check_pattern(b"[\\k](?<a>x)", flags)
    assert_eq(result.status(), @regexp.RegExpStatus::Invalid)
    assert_eq(result.diagnostics()[0].code, @regexp.RegExpCode::InvalidEscape)
  }
  for flags in [32U, 64U] {
    assert_eq(
      check_pattern(b"\\k<a>", flags).diagnostics()[0].code,
      @regexp.RegExpCode::UnboundName,
    )
    assert_eq(
      check_pattern(b"\\k", flags).diagnostics()[0].code,
      @regexp.RegExpCode::InvalidReference,
    )
  }
}

///|
test "regexp modifier groups validate every enabled disabled subset" {
  let flags_text = [b"", b"i", b"m", b"im", b"s", b"is", b"ms", b"ims"]
  let mut cases = 0
  for enabled in 0..<8 {
    for disabled in 0..<8 {
      let bytes : Array[Byte] = [b'(', b'?']
      for value in flags_text[enabled] {
        bytes.push(value)
      }
      bytes.push(b'-')
      for value in flags_text[disabled] {
        bytes.push(value)
      }
      for value in b":a)" {
        bytes.push(value)
      }
      let expected : @regexp.RegExpStatus = if (enabled | disabled) != 0 &&
        (enabled & disabled) == 0 {
        Valid
      } else {
        Invalid
      }
      for flags in [0U, 32U, 64U] {
        assert_eq(
          check_pattern(Bytes::from_array(bytes), flags).status(),
          expected,
        )
        cases += 1
      }
    }
  }
  for
    pattern in [
      b"(?i:a)", b"(?mi:a)", b"(?sim:a)", b"(?i-:a)", b"(?-ims:a)", b"(?i-m:a)",
      b"(?i:(?-i:a))+",
    ] {
    for flags in [0U, 32U, 64U] {
      assert_eq(
        check_pattern(pattern, flags).status(),
        @regexp.RegExpStatus::Valid,
      )
    }
  }
  for
    pattern in [
      b"(?ii:a)", b"(?i-i:a)", b"(?i-mm:a)", b"(?-:a)", b"(?d:a)", b"(?i--m:a)",
      b"(?\\u0069:a)", b"(?i a)",
    ] {
    for flags in [0U, 32U, 64U] {
      assert_eq(
        check_pattern(pattern, flags).status(),
        @regexp.RegExpStatus::Invalid,
      )
    }
  }
  assert_eq(cases, 192)
  println("regexp-captures modifier-subset-mode-cases=192")
}

///|
test "regexp named diagnostics preserve byte spans owning revisions and finite work" {
  let source = @source.SourceText(
    b"xx/(?<a>x)(?<\\u0061>y)/u",
    file_id=@source.FileId::from_index(0).unwrap(),
    generation=@source.Generation::from_raw(41UL),
  )
  let result = @regexp.validate(
    @regexp.RegExpInput(
      source,
      { start: 3, end: source.length() - 2, },
      flags=32U,
    ),
    max_work=10000,
    max_depth=32,
    max_captures=32,
  )
  assert_eq(result.diagnostics()[0].code, @regexp.RegExpCode::DuplicateName)
  assert_eq(result.diagnostics()[0].span, { start: 13, end: 19, })
  let old = result.input().raw()
  let revision = source.revise(b"(?<different>x)").unwrap()
  assert_eq(revision.generation().raw(), 42UL)
  assert_eq(result.input().source().generation().raw(), 41UL)
  assert_eq(old, b"(?<a>x)(?<\\u0061>y)"[:])
  let source = @source.SourceText(
    b"\\k<x>(?:(?<x>a)|(?<x>b))",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let input = @regexp.RegExpInput(
    source,
    { start: 0, end: source.length(), },
    flags=32U,
  )
  let full = @regexp.validate(
    input,
    max_work=10000,
    max_depth=32,
    max_captures=32,
  )
  assert_eq(full.status(), @regexp.RegExpStatus::Valid)
  for limit in 0..<full.work() {
    let limited = @regexp.validate(
      input,
      max_work=limit,
      max_depth=32,
      max_captures=32,
    )
    assert_eq(limited.status(), @regexp.RegExpStatus::Limited)
    assert_eq(limited.diagnostics()[0].code, @regexp.RegExpCode::WorkLimit)
    assert_true(limited.work() <= limit)
    assert_true(source.slice(limited.diagnostics()[0].span) is Some(_))
  }
  assert_eq(
    @regexp.validate(input, max_work=full.work(), max_depth=32, max_captures=32).status(),
    @regexp.RegExpStatus::Valid,
  )
}
