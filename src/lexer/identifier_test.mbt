///|
fn name_source(bytes : BytesView) -> @source.SourceText {
  @source.SourceText(bytes, file_id=@source.FileId::from_index(0).unwrap())
}

///|
test "Unicode ASCII escaped and private names preserve spelling and canonical bytes" {
  let cases : Array[(Bytes, Bytes, @lexer.TokenKind, Bool)] = [
    (b"alpha", b"alpha", Identifier, false),
    (b"_$0", b"_$0", Identifier, false),
    (b"\xe4\xb8\xad", b"\xe4\xb8\xad", Identifier, false),
    (b"\xf0\x90\x90\x80x", b"\xf0\x90\x90\x80x", Identifier, false),
    (
      b"a\xcc\x81\xe2\x80\x8c\xe2\x80\x8d",
      b"a\xcc\x81\xe2\x80\x8c\xe2\x80\x8d",
      Identifier,
      false,
    ),
    (b"\\u0061", b"a", Identifier, true),
    (b"a\\u0062c\\u0064", b"abcd", Identifier, true),
    (b"\\u{10400}x", b"\xf0\x90\x90\x80x", Identifier, true),
    (b"\\u4e2d", b"\xe4\xb8\xad", Identifier, true),
    (b"\\u{0000000000000061}", b"a", Identifier, true),
    (b"c\\u006fnst", b"const", KwConst, true),
    (b"constructor", b"constructor", KwConstructor, false),
    (b"#class", b"class", PrivateIdentifier, false),
    (b"#ab\\u0063", b"abc", PrivateIdentifier, true),
    (b"#\\u0069f", b"if", PrivateIdentifier, true),
    (b"#\\u{10400}", b"\xf0\x90\x90\x80", PrivateIdentifier, true),
  ]
  for (raw, canonical, kind, escaped) in cases {
    let source = name_source(raw)
    let scanner = @lexer.Scanner(source, tokens=true)
    let token = scanner.peek()
    assert_eq(token.kind, kind)
    assert_eq((token.flags & @lexer.HAS_ESCAPE) != 0U, escaped)
    assert_eq(token.span, { start: 0, end: raw.length(), })
    assert_eq(token.identifier_text(source), canonical)
    assert_eq(scanner.next(), token)
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.diagnostics().length(), 0)
  }
}

///|
test "all keyword spellings and escaped spellings preserve lexical role flags" {
  for id in 0..<@lexer.TOKEN_KIND_COUNT {
    let kind = @lexer.TokenKind::from_id(id.reinterpret_as_uint()).unwrap()
    if !kind.is_keyword() {
      continue
    }
    let raw = kind.spelling().unwrap()
    let scanner = @lexer.Scanner(name_source(raw))
    assert_eq(scanner.next().kind, kind)
    let buffer = @buffer.Buffer()
    buffer.write_bytesview(b"\\u{")
    // Decimal byte spelling is not hex; use the original first ASCII letter's
    // two hexadecimal nibbles through a fixed digit alphabet.
    let digits = b"0123456789abcdef"
    let first = raw[0].to_int()
    buffer.write_byte(digits[first >> 4])
    buffer.write_byte(digits[first & 15])
    buffer.write_bytesview(b"}")
    buffer.write_bytesview(raw[1:])
    let source = name_source(buffer.to_bytes())
    let escaped = @lexer.Scanner(source).next()
    assert_eq(escaped.kind, kind)
    assert_true((escaped.flags & @lexer.HAS_ESCAPE) != 0U)
    assert_true((escaped.flags & @lexer.BRACED_UNICODE_ESCAPE) != 0U)
    assert_eq(escaped.identifier_text(source), raw)
  }
}

///|
test "identifier escape errors reject digits punctuation surrogates and overflow" {
  let invalid : Array[Bytes] = [
    b"\\u", b"\\u0", b"\\u00G", b"\\u{}", b"\\u{110000}", b"\\u{D800}", b"\\uDFFF",
    b"\\u{61", b"\\x61", b"\\u0030abc", b"a\\u002d", b"#", b"#1",
  ]
  for raw in invalid {
    let scanner = @lexer.Scanner(name_source(raw))
    let first = scanner.peek()
    assert_eq(first.kind, Unknown)
    assert_true(scanner.diagnostics().length() > 0)
    let count = scanner.diagnostics().length()
    assert_eq(scanner.peek(), first)
    assert_eq(scanner.diagnostics().length(), count)
    for ;; {
      if scanner.next().kind == Eof {
        break
      }
    }
  }
  for raw in [b"x\xff", b"\\u{\xff}", b"#\xed\xa0\x80"] {
    let scanner = @lexer.Scanner(name_source(raw))
    for ;; {
      if scanner.next().kind == Eof {
        break
      }
    }
    assert_true(scanner.diagnostics().any(item => item.code == InvalidUtf8))
  }
}

///|
test "canonical views retain bytes and validate externally constructed token spelling" {
  let text = {
    let source = name_source(b"\xffplain\xff"[1:6])
    let token = @lexer.Scanner(source).next()
    token.identifier_text(source)
  }
  assert_eq(text, b"plain")
  let escaped = {
    let source = name_source(b"\\u0061b")
    @lexer.Scanner(source).next().identifier_text(source)
  }
  assert_eq(escaped, b"ab")
  let wrong = name_source(b"1x")
  let token : @lexer.Token = {
    kind: Identifier,
    flags: 0U,
    span: { start: 0, end: 2, },
  }
  try token.identifier_text(wrong) catch {
    @lexer.IdentifierError::InvalidIdentifier(0) => ()
    _ => fail("wrong forged-name failure")
  } noraise {
    _ => fail("expected spelling validation")
  }
  let source = name_source(b"\\u0061")
  let forged : @lexer.Token = {
    kind: Identifier,
    flags: 0U,
    span: { start: 0, end: 6, },
  }
  assert_eq(forged.identifier_text(source), b"a")
}
