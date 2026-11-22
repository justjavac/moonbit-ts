///|
fn template_units(bytes : BytesView) -> Array[UInt16] raise {
  let text = @utf8.decode(bytes, ignore_bom=false)
  Array::makei(text.length(), index => text[index])
}

///|
test "template TV TRV and source content preserve their distinct newline and escape rules" {
  let cases : Array[(Bytes, Array[UInt16], Bytes, UInt32)] = [
    (b"``", [], b"", 0U),
    (b"`a\r\nb\rc\n`", [97, 10, 98, 10, 99, 10], b"a\nb\nc\n", 0U),
    (b"`\\r\\u000D\\n`", [13, 13, 10], b"\\r\\u000D\\n", @lexer.HAS_ESCAPE),
    (
      b"`a\\\r\nb`",
      [97, 98],
      b"a\\\nb",
      @lexer.HAS_ESCAPE | @lexer.LINE_CONTINUATION,
    ),
    (b"`\\`\\${x}`", [96, 36, 123, 120, 125], b"\\`\\${x}", @lexer.HAS_ESCAPE),
    (
      b"`\\uD800\\u{1F600}`",
      [0xd800, 0xd83d, 0xde00],
      b"\\uD800\\u{1F600}",
      @lexer.HAS_ESCAPE | @lexer.BRACED_UNICODE_ESCAPE,
    ),
    (b"`\\0x`", [0, 120], b"\\0x", @lexer.HAS_ESCAPE),
    (
      b"`\xe4\xb8\xad\xf0\x9f\x98\x80\xe2\x80\xa8\xe2\x80\xa9`",
      [0x4e2d, 0xd83d, 0xde00, 0x2028, 0x2029],
      b"\xe4\xb8\xad\xf0\x9f\x98\x80\xe2\x80\xa8\xe2\x80\xa9",
      0U,
    ),
    (b"`\xef\xbb\xbf`", [0xfeff], b"\xef\xbb\xbf", 0U),
  ]
  for (raw, tv, trv, flags) in cases {
    let scanner = @lexer.Scanner(input(raw), tokens=true)
    let token = scanner.peek()
    assert_eq(token.kind, NoSubstitutionTemplate)
    assert_eq(token.flags, flags)
    assert_eq(token.template_source(scanner.source()), raw[1:raw.length() - 1])
    assert_eq(token.template_text(scanner.source()).unwrap().units(), tv[:])
    assert_eq(
      token.template_raw_text(scanner.source()).units(),
      template_units(trv)[:],
    )
    assert_eq(scanner.next(), token)
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.diagnostics().length(), 0)
    assert_eq(scanner.tokens().length(), 2)
  }
}

///|
test "explicit template targets handle nested templates object braces and regexp expressions" {
  let scanner = @lexer.Scanner(
    input(b"`a${{x:`b${y}c`}.x}d${z}e`"),
    tokens=true,
  )
  let sequence : Array[(@lexer.LexicalGoal, @lexer.TokenKind, Bytes)] = [
    (Div, TemplateHead, b"`a${"),
    (Div, LeftBrace, b"{"),
    (Div, Identifier, b"x"),
    (Div, Colon, b":"),
    (Div, TemplateHead, b"`b${"),
    (Div, Identifier, b"y"),
    (TemplateTail, TemplateTail, b"}c`"),
    (Div, RightBrace, b"}"),
    (Div, Dot, b"."),
    (Div, Identifier, b"x"),
    (RegExpOrTemplateTail, TemplateMiddle, b"}d${"),
    (Div, Identifier, b"z"),
    (TemplateTail, TemplateTail, b"}e`"),
  ]
  for (goal, kind, raw) in sequence {
    let token = scanner.next(goal~)
    assert_eq(token.kind, kind)
    assert_eq(scanner.source().slice(token.span).unwrap(), raw[:])
  }
  assert_eq(scanner.next().kind, Eof)
  assert_eq(scanner.diagnostics().length(), 0)
  assert_eq(scanner.tokens().length(), sequence.length() + 1)
  let regexp = @lexer.Scanner(input(b"`h${/[}]/g}t`"))
  assert_eq(regexp.next().kind, TemplateHead)
  assert_eq(regexp.next(goal=RegExpOrTemplateTail).kind, RegExpLiteral)
  assert_eq(regexp.next(goal=RegExpOrTemplateTail).kind, TemplateTail)
  assert_eq(regexp.next().kind, Eof)
  assert_eq(regexp.diagnostics().length(), 0)
}

///|
test "template rescan replaces consumed and pending braces without duplicate tables" {
  let scanner = @lexer.Scanner(input(b" `a${x}b${y}c` "), tokens=true)
  let head = scanner.next()
  assert_eq(head.kind, TemplateHead)
  assert_eq(head.template_text(scanner.source()).unwrap().units(), [97])
  assert_eq(scanner.next().kind, Identifier)
  let brace = scanner.peek()
  assert_eq(brace.kind, RightBrace)
  let position = scanner.position()
  let middle = scanner.rescan_template(brace).unwrap()
  assert_eq(middle.kind, TemplateMiddle)
  assert_eq(scanner.position(), position)
  assert_eq(scanner.next(), middle)
  assert_eq(middle.template_text(scanner.source()).unwrap().units(), [98])
  assert_eq(scanner.next().kind, Identifier)
  let brace = scanner.next()
  let tail = scanner.rescan_template(brace).unwrap()
  assert_eq(tail.kind, TemplateTail)
  assert_eq(tail.template_text(scanner.source()).unwrap().units(), [99])
  let position = scanner.position()
  assert_true(scanner.rescan_template(brace) is None)
  assert_true(scanner.rescan_template(head) is None)
  assert_eq(scanner.position(), position)
  assert_eq(scanner.next().kind, Eof)
  assert_eq(scanner.tokens().length(), 6)
  assert_eq(scanner.diagnostics().length(), 0)
}

///|
test "tagged invalid escapes retain undefined TV and valid raw values without source errors" {
  for
    raw in [
      b"`\\x`", b"`\\x0g`", b"`\\u`", b"`\\u0GG0`", b"`\\u{}`", b"`\\u{110000}`",
      b"`\\01`", b"`\\08`", b"`\\8`", b"`\\9`", b"`\\1`",
    ] {
    let scanner = @lexer.Scanner(input(raw))
    let token = scanner.next()
    assert_eq(token.kind, NoSubstitutionTemplate)
    assert_true((token.flags & @lexer.INVALID_ESCAPE) != 0U)
    assert_eq(scanner.diagnostics().length(), 0)
    assert_true(token.template_text(scanner.source()) is None)
    assert_eq(
      token.template_raw_text(scanner.source()).units(),
      template_units(raw[1:raw.length() - 1])[:],
    )
    let forged = { ..token, flags: 0U, }
    assert_true(forged.template_text(scanner.source()) is None)
  }
  let scanner = @lexer.Scanner(input(b"`\\x` '\\\\x'"))
  let store = @lexer.CookedStore(scanner.source())
  let template = scanner.next()
  assert_true(store.template_text(template) is None)
  assert_true(store.template_text(template) is None)
  assert_eq(store.token_count(), 1)
  assert_eq(store.value_count(), 0)
  assert_eq(store.template_raw_text(template).units(), [92, 120])
  assert_eq(store.token_count(), 2)
  assert_eq(store.value_count(), 1)
  assert_eq(store.string_text(scanner.next()).units(), [92, 120])
  assert_eq(store.value_count(), 1)
  assert_eq(store.token_count(), 3)
}

///|
test "template EOF malformed UTF-8 and forged roles remain checked failures" {
  for
    (raw, goal) in [
      (b"`", @lexer.LexicalGoal::Div),
      (b"`a", Div),
      (b"`a\\", Div),
      (b"}a", TemplateTail),
    ] {
    let scanner = @lexer.Scanner(input(raw))
    let token = scanner.peek(goal~)
    assert_eq(token.kind, Unknown)
    assert_eq(token.span.end, raw.length())
    assert_eq(scanner.diagnostics().length(), 1)
    assert_eq(scanner.diagnostics()[0].code, UnterminatedTemplate)
    assert_eq(scanner.next(), token)
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.diagnostics().length(), 1)
  }
  for raw in [b"`\xff`", b"`\\\xff`", b"`\\x\xff`", b"`\xed\xa0\x80`"] {
    let scanner = @lexer.Scanner(input(raw))
    assert_eq(scanner.next().kind, Unknown)
    assert_true(scanner.diagnostics().any(d => d.code == InvalidUtf8))
    let forged : @lexer.Token = {
      kind: NoSubstitutionTemplate,
      flags: 0U,
      span: { start: 0, end: raw.length(), },
    }
    let store = @lexer.CookedStore(scanner.source())
    try store.template_text(forged) catch {
      @lexer.LiteralError::InvalidUtf8(_) => ()
      _ => fail("source UTF-8 error was hidden by undefined TV")
    } noraise {
      _ => fail("malformed source was accepted")
    }
    try store.template_raw_text(forged) catch {
      @lexer.LiteralError::InvalidUtf8(_) => ()
      _ => fail("wrong raw template source error")
    } noraise {
      _ => fail("raw template accepted malformed source")
    }
    assert_eq(store.token_count(), 0)
    assert_eq(store.value_count(), 0)
  }
  for
    (raw, kind) in [
      (b"`a", @lexer.TokenKind::NoSubstitutionTemplate),
      (b"`a`tail`", NoSubstitutionTemplate),
      (b"`a${b`", TemplateHead),
      (b"}a`", TemplateMiddle),
      (b"`a`", TemplateTail),
    ] {
    let source = input(raw)
    let token : @lexer.Token = {
      kind,
      flags: 0U,
      span: { start: 0, end: raw.length(), },
    }
    try token.template_text(source) catch {
      _ => ()
    } noraise {
      _ => fail("forged delimiter/role was accepted")
    }
  }
  let scanner = @lexer.Scanner(input(b"`a${\xff}`"))
  assert_eq(scanner.next().kind, TemplateHead)
  assert_eq(scanner.next().kind, Unknown)
  assert_eq(scanner.next(goal=TemplateTail).kind, TemplateTail)
  assert_true(scanner.diagnostics().any(d => d.code == InvalidUtf8))
}

///|
test "template value-flavor cache keeps TV TRV roles and retained normalized units apart" {
  let scanner = @lexer.Scanner(input(b"`\\n` `a\r\nb` `a\nb`"))
  let store = @lexer.CookedStore(scanner.source())
  let first = scanner.next()
  let tv = store.template_text(first).unwrap()
  let trv = store.template_raw_text(first)
  assert_eq(tv.units(), [10])
  assert_eq(trv.units(), [92, 110])
  assert_eq(store.template_text(first).unwrap(), tv)
  assert_eq(store.template_raw_text(first), trv)
  assert_eq(store.token_count(), 2)
  assert_eq(store.value_count(), 2)
  for _ in 0..<2 {
    let token = scanner.next()
    assert_eq(store.template_text(token).unwrap().units(), [97, 10, 98])
    assert_eq(store.template_raw_text(token).units(), [97, 10, 98])
  }
  assert_eq(store.token_count(), 6)
  assert_eq(store.value_count(), 3)
  let wrong = { ..first, kind: @lexer.TokenKind::TemplateHead, }
  try store.template_text(wrong) catch {
    _ => ()
  } noraise {
    _ => fail("cache ignored a forged template role")
  }
  assert_eq(store.token_count(), 6)
  let retained = {
    let scanner = @lexer.Scanner(input(b"`\\uD800\r\n`"))
    let store = @lexer.CookedStore(scanner.source())
    store.template_text(scanner.next()).unwrap().units()
  }
  assert_eq(retained, [0xd800, 10])
}
