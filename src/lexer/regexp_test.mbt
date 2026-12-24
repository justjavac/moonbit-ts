///|
test "regexp goals preserve pattern flag views escapes classes and Unicode" {
  let cases : Array[(Bytes, Bytes, Bytes, UInt32, UInt32)] = [
    (b"/a/", b"a", b"", 0U, 0U),
    (b"/=x/g", b"=x", b"g", @lexer.REGEXP_GLOBAL, 0U),
    (b"/a\\/b/i", b"a\\/b", b"i", @lexer.REGEXP_IGNORE_CASE, @lexer.HAS_ESCAPE),
    (b"/[a/b]/m", b"[a/b]", b"m", @lexer.REGEXP_MULTILINE, 0U),
    (b"/[\\]]+/u", b"[\\]]+", b"u", @lexer.REGEXP_UNICODE, @lexer.HAS_ESCAPE),
    (b"/(?:a|b)/dgy", b"(?:a|b)", b"dgy", 131U, 0U),
    (
      b"/\\u{1f600}/v",
      b"\\u{1f600}",
      b"v",
      @lexer.REGEXP_UNICODE_SETS,
      @lexer.HAS_ESCAPE,
    ),
    (b"/\xf0\x9f\x98\x80/sy", b"\xf0\x9f\x98\x80", b"sy", 144U, 0U),
    (b"/(/", b"(", b"", 0U, 0U),
  ]
  for (raw, pattern, flags, mask, token_flags) in cases {
    let scanner = @lexer.Scanner(input(raw), tokens=true)
    let token = scanner.peek(goal=RegExp)
    assert_eq(token.kind, RegExpLiteral)
    assert_eq(token.span.end, raw.length())
    assert_eq(token.flags, token_flags)
    let parts = token.regexp_parts(scanner.source())
    assert_eq(parts.pattern, pattern[:])
    assert_eq(parts.flags, flags[:])
    assert_eq(parts.mask, mask)
    assert_eq(scanner.peek(), token)
    assert_eq(scanner.position(), 0)
    assert_eq(scanner.next(), token)
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.diagnostics().length(), 0)
    assert_eq(scanner.tokens().length(), 2)
  }
  let retained = {
    let scanner = @lexer.Scanner(input(b"/[a/b]/gu"))
    scanner.next(goal=RegExp).regexp_parts(scanner.source())
  }
  assert_eq(retained.pattern, b"[a/b]"[:])
  assert_eq(retained.flags, b"gu"[:])
  assert_eq(retained.mask, @lexer.REGEXP_GLOBAL | @lexer.REGEXP_UNICODE)
}

///|
test "regexp EOF line terminators classes and invalid flag runs fail at raw boundaries" {
  for raw in [b"/", b"/a", b"/[a/", b"/a\\"] {
    let scanner = @lexer.Scanner(input(raw))
    let token = scanner.next(goal=RegExp)
    assert_eq(token.kind, Unknown)
    assert_eq(token.span.end, raw.length())
    assert_eq(scanner.diagnostics().length(), 1)
    assert_eq(scanner.diagnostics()[0].code, UnterminatedRegExp)
    assert_eq(scanner.next().kind, Eof)
  }
  for
    (raw, end) in [
      (b"/a\nname", 2),
      (b"/a\r\nname", 2),
      (b"/a\xe2\x80\xa8name", 2),
      (b"/a\\\xe2\x80\xa9name", 3),
      (b"/a\\\nname", 3),
    ] {
    let scanner = @lexer.Scanner(input(raw))
    let token = scanner.next(goal=RegExp)
    assert_eq(token.kind, Unknown)
    assert_eq(token.span.end, end)
    let next = scanner.next()
    assert_eq(next.kind, Identifier)
    assert_true(next.newline_before())
    assert_eq(scanner.diagnostics().length(), 1)
  }
  for
    raw in [
      b"/x/gg", b"/x/uv", b"/x/vu", b"/x/G", b"/x/g2", b"/x/$_", b"/x/\\u0067", b"/x/\\u{67}",
      b"/x/\xe4\xb8\xad", b"/x/\xcc\x81",
    ] {
    let scanner = @lexer.Scanner(input(raw))
    let token = scanner.peek(goal=RegExp)
    assert_eq(token.kind, Unknown)
    assert_eq(token.span.end, raw.length())
    assert_eq(scanner.diagnostics().length(), 1)
    assert_eq(scanner.diagnostics()[0].code, InvalidRegExpFlags)
    assert_eq(scanner.next(), token)
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.diagnostics().length(), 1)
  }
}

///|
test "all flag subsets and reversed order agree with their stable mask and uv exclusion" {
  let flag_bytes : Bytes = b"dgimsuvy"
  for mask in 0..<256 {
    for reverse in [false, true] {
      let buffer = @buffer.Buffer()
      buffer.write_bytesview(b"/[a\\/b]/")
      for step in 0..<8 {
        let index = if reverse { 7 - step } else { step }
        if (mask & (1 << index)) != 0 {
          buffer.write_byte(flag_bytes[index])
        }
      }
      let scanner = @lexer.Scanner(input(buffer.to_bytes()))
      let token = scanner.next(goal=RegExp)
      if (mask & 96) == 96 {
        assert_eq(token.kind, Unknown)
        assert_eq(scanner.diagnostics().length(), 1)
        assert_eq(scanner.diagnostics()[0].code, InvalidRegExpFlags)
      } else {
        assert_eq(token.kind, RegExpLiteral)
        assert_eq(
          token.regexp_parts(scanner.source()).mask,
          mask.reinterpret_as_uint(),
        )
        assert_eq(scanner.diagnostics().length(), 0)
      }
      assert_eq(scanner.next().kind, Eof)
    }
  }
}

///|
test "slash rescan replaces consumed or peeked tokens and keeps preceding comments once" {
  for policy in [@lexer.CommentPolicy::Collect, Skip] {
    for tokens in [false, true] {
      let scanner = @lexer.Scanner(
        input(b"/*prefix*/\n/=x/g +1"),
        comments=policy,
        tokens~,
      )
      let slash = scanner.peek()
      assert_eq(slash.kind, SlashEquals)
      assert_true(slash.newline_before())
      let regexp = scanner.rescan_regexp(slash).unwrap()
      assert_eq(regexp.kind, RegExpLiteral)
      assert_true(regexp.newline_before())
      assert_eq(scanner.source().slice(regexp.span).unwrap(), b"/=x/g"[:])
      assert_eq(scanner.position(), 0)
      assert_eq(scanner.tokens().length(), if tokens { 1 } else { 0 })
      assert_eq(
        scanner.comments().length(),
        if policy == Collect {
          1
        } else {
          0
        },
      )
      assert_eq(scanner.peek(), regexp)
      assert_eq(scanner.next(), regexp)
      let plus = scanner.next()
      assert_eq(plus.kind, Plus)
      let position = scanner.position()
      assert_true(scanner.rescan_regexp(slash) is None)
      assert_true(scanner.rescan_regexp(plus) is None)
      assert_eq(scanner.position(), position)
      assert_eq(scanner.next().kind, NumericLiteral)
      assert_eq(scanner.next().kind, Eof)
      assert_eq(scanner.diagnostics().length(), 0)
      assert_eq(scanner.tokens().length(), if tokens { 4 } else { 0 })
    }
  }
  let scanner = @lexer.Scanner(input(b" /a/u"), tokens=true)
  let slash = scanner.next()
  let regexp = scanner.rescan_regexp(slash).unwrap()
  assert_eq(regexp.kind, RegExpLiteral)
  assert_eq(scanner.position(), scanner.source().length())
  assert_eq(scanner.tokens().length(), 1)
  assert_eq(scanner.next().kind, Eof)
}

///|
test "explicit peek goal reversal removes token errors while preserving trivia UTF-8 errors" {
  let scanner = @lexer.Scanner(input(b"/*\xff*/\n/a"), tokens=true)
  assert_eq(scanner.peek(goal=RegExp).kind, Unknown)
  assert_eq(scanner.diagnostics().length(), 2)
  let prefix = scanner.diagnostics()[0]
  assert_eq(prefix.code, InvalidUtf8)
  let slash = scanner.peek(goal=Div)
  assert_eq(slash.kind, Slash)
  assert_eq(scanner.diagnostics().length(), 1)
  assert_eq(scanner.diagnostics()[0].span, prefix.span)
  assert_eq(scanner.comments().length(), 1)
  assert_eq(scanner.tokens().length(), 1)
  assert_eq(scanner.position(), 0)
  assert_eq(scanner.next(), slash)
  assert_eq(scanner.next().kind, Identifier)
  assert_eq(scanner.next().kind, Eof)
  assert_eq(scanner.tokens().length(), 3)
  for raw in [b"/a/g", b"/x/gg", b"/"] {
    let scanner = @lexer.Scanner(input(raw), tokens=true)
    ignore(scanner.peek(goal=RegExp))
    let slash = scanner.peek(goal=Div)
    assert_eq(slash.kind, Slash)
    assert_eq(slash.span.end, 1)
    assert_eq(scanner.diagnostics().length(), 0)
    assert_eq(scanner.next(), slash)
    assert_eq(scanner.tokens().length(), 1)
  }
}

///|
test "regexp encoding and forged tokens are checked without concealing suffix bytes" {
  for
    raw in [
      b"/\xff/g", b"/\\\xff/g", b"/[\xed\xa0\x80]/g", b"/x/g\xfftail", b"/x/\\u\xff",
    ] {
    let scanner = @lexer.Scanner(input(raw), comments=Skip)
    ignore(scanner.next(goal=RegExp))
    for ;; {
      if scanner.next().kind == Eof {
        break
      }
    }
    assert_true(scanner.diagnostics().any(d => d.code == InvalidUtf8))
    for diagnostic in scanner.diagnostics() {
      assert_true(scanner.source().slice(diagnostic.span) is Some(_))
    }
  }
  for
    raw in [
      b"/", b"//", b"/*/", b"/a/g;tail", b"/a\n/", b"/[a/", b"/a/gg", b"/a/uv", b"/a/\\u0067",
      b"/a\xff/", b"not",
    ] {
    let source = input(raw)
    let token : @lexer.Token = {
      kind: RegExpLiteral,
      flags: 0U,
      span: { start: 0, end: raw.length(), },
    }
    try token.regexp_parts(source) catch {
      _ => ()
    } noraise {
      _ => fail("invalid forged regexp was accepted")
    }
  }
  let source = input(b"/x/g")
  let bad : @lexer.Token = {
    kind: RegExpLiteral,
    flags: 0x80000000U,
    span: { start: 0, end: 4, },
  }
  try bad.regexp_parts(source) catch {
    @lexer.RegExpError::InvalidToken => ()
    _ => fail("wrong checked regexp error")
  } noraise {
    _ => fail("unregistered flags were accepted")
  }
}

///|
test "comments keep lexical priority in both goals and regexp pattern grammar stays separate" {
  for goal in [@lexer.LexicalGoal::Div, RegExp] {
    let scanner = @lexer.Scanner(input(b"//line\n/*block*/ x"))
    assert_eq(scanner.next(goal~).kind, Identifier)
    assert_eq(scanner.comments().length(), 2)
    assert_eq(scanner.diagnostics().length(), 0)
  }
  let scanner = @lexer.Scanner(input(b"/(/ /+/ /\xc2\x85/"))
  for _ in 0..<3 {
    assert_eq(scanner.next(goal=RegExp).kind, RegExpLiteral)
  }
  assert_eq(scanner.next().kind, Eof)
  assert_eq(scanner.diagnostics().length(), 0)
}
