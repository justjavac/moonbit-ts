///|
test "strings preserve exact raw spelling and JS UTF-16 escape values" {
  let cases : Array[(Bytes, Array[UInt16], UInt32)] = [
    (b"''", [], 0U),
    (b"\"a\"", [97], 0U),
    (b"'\xe4\xb8\xad\xf0\x9f\x98\x80'", [0x4e2d, 0xd83d, 0xde00], 0U),
    (b"'\xe2\x80\xa8\xe2\x80\xa9'", [0x2028, 0x2029], 0U),
    (b"'\\b\\f\\n\\r\\t\\v'", [8, 12, 10, 13, 9, 11], @lexer.HAS_ESCAPE),
    (b"'\\\"\\\'\\\\\\q'", [34, 39, 92, 113], @lexer.HAS_ESCAPE),
    (b"'\\\xe4\xb8\xad'", [0x4e2d], @lexer.HAS_ESCAPE),
    (b"'\\0x'", [0, 120], @lexer.HAS_ESCAPE),
    (b"'\\x00\\x7f\\xFf'", [0, 127, 255], @lexer.HAS_ESCAPE),
    (b"'\\u0041\\uD800\\uDC00'", [65, 0xd800, 0xdc00], @lexer.HAS_ESCAPE),
    (b"'\\uD800x\\uDC00'", [0xd800, 120, 0xdc00], @lexer.HAS_ESCAPE),
    (
      b"'\\u{1F600}\\u{D800}'",
      [0xd83d, 0xde00, 0xd800],
      @lexer.HAS_ESCAPE | @lexer.BRACED_UNICODE_ESCAPE,
    ),
    (
      b"'\\u{00000000000000000000000061}'",
      [97],
      @lexer.HAS_ESCAPE | @lexer.BRACED_UNICODE_ESCAPE,
    ),
    (
      b"'\\00\\07\\377'",
      [0, 7, 255],
      @lexer.HAS_ESCAPE | @lexer.LEGACY_OCTAL_ESCAPE,
    ),
    (b"'\\400'", [32, 48], @lexer.HAS_ESCAPE | @lexer.LEGACY_OCTAL_ESCAPE),
    (b"'\\378'", [31, 56], @lexer.HAS_ESCAPE | @lexer.LEGACY_OCTAL_ESCAPE),
    (
      b"'\\08\\09'",
      [0, 56, 0, 57],
      @lexer.HAS_ESCAPE | @lexer.LEGACY_OCTAL_ESCAPE,
    ),
    (b"'\\8\\9'", [56, 57], @lexer.HAS_ESCAPE | @lexer.LEGACY_NON_OCTAL_ESCAPE),
    (
      b"'a\\\nb\\\r\nc\\\rd'",
      [97, 98, 99, 100],
      @lexer.HAS_ESCAPE | @lexer.LINE_CONTINUATION,
    ),
    (
      b"'a\\\xe2\x80\xa8b\\\xe2\x80\xa9c'",
      [97, 98, 99],
      @lexer.HAS_ESCAPE | @lexer.LINE_CONTINUATION,
    ),
  ]
  for (raw, units, flags) in cases {
    let scanner = @lexer.Scanner(input(raw), tokens=true)
    let token = scanner.peek()
    assert_eq(token.kind, StringLiteral, msg="kind of \{raw}")
    assert_eq(token.flags, flags, msg="flags of \{raw}")
    assert_eq(token.span.end, raw.length())
    assert_eq(scanner.source().slice(token.span).unwrap(), raw[:])
    let cooked = token.string_text(scanner.source())
    assert_eq(cooked.units(), units[:], msg="cooked \{raw}")
    assert_eq(cooked.length(), units.length())
    assert_eq(scanner.peek(), token)
    assert_eq(scanner.next(), token)
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.tokens().length(), 2)
    assert_eq(scanner.diagnostics().length(), 0)
  }
}

///|
test "string EOF newline and invalid escapes preserve recovery and diagnostics" {
  for raw in [b"'", b"'a", b"'\\"] {
    let scanner = @lexer.Scanner(input(raw), tokens=true)
    let token = scanner.peek()
    assert_eq(token.kind, Unknown)
    assert_eq(token.span.end, raw.length())
    assert_eq(scanner.diagnostics().length(), 1)
    assert_eq(scanner.diagnostics()[0].code, UnterminatedString)
    assert_eq(scanner.next(), token)
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.diagnostics().length(), 1)
  }
  for raw in [b"'bad\nname", b"\"bad\r\nname"] {
    let scanner = @lexer.Scanner(input(raw))
    assert_eq(scanner.next().kind, Unknown)
    assert_eq(scanner.position(), 4)
    let name = scanner.next()
    assert_eq(name.kind, Identifier)
    assert_true(name.newline_before())
    assert_eq(scanner.diagnostics().length(), 1)
  }
  for
    raw in [
      b"'\\x'", b"'\\x0'", b"'\\xGG'", b"'\\u'", b"'\\u123'", b"'\\u12GG'", b"'\\u{}'",
      b"'\\u{1F600'", b"'\\u{110000}'", b"'\\u{FFFFFFFFFFFFFFFF}'",
    ] {
    let scanner = @lexer.Scanner(input(raw), tokens=true)
    let token = scanner.peek()
    assert_eq(token.kind, Unknown, msg="invalid \{raw}")
    assert_eq(token.span.end, raw.length())
    assert_eq(scanner.diagnostics().length(), 1)
    assert_eq(scanner.diagnostics()[0].code, InvalidStringEscape)
    assert_eq(scanner.diagnostics()[0].code.id(), 1012U)
    assert_eq(scanner.next(), token)
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.diagnostics().length(), 1)
  }
}

///|
test "all fixed Unicode escapes preserve every UTF-16 unit including surrogates" {
  for code in 0..<65536 {
    let hex = @utf8.encode(code.to_string(radix=16))
    let buffer = @buffer.Buffer()
    buffer.write_bytesview(b"'\\u")
    for _ in hex.length()..<4 {
      buffer.write_byte(b'0')
    }
    buffer.write_bytesview(hex)
    buffer.write_byte(b'\'')
    let scanner = @lexer.Scanner(input(buffer.to_bytes()))
    let token = scanner.next()
    assert_eq(token.kind, StringLiteral)
    let cooked = token.string_text(scanner.source())
    assert_eq(cooked.length(), 1)
    assert_eq(cooked.units()[0], code.reinterpret_as_uint().to_uint16())
    assert_eq(scanner.diagnostics().length(), 0)
  }
}

///|
test "generated astral raw and braced escapes cook to the same surrogate pair" {
  for index in 0..<512 {
    let code = 0x10000 + index * 2047
    let char = code.to_char().unwrap()
    let raw = @utf8.encode(String::from_array(['\'', char, '\'']))
    let escaped = @utf8.encode("'\\u{\{code.to_string(radix=16)}}'")
    let raw_scanner = @lexer.Scanner(input(raw))
    let escape_scanner = @lexer.Scanner(input(escaped))
    let first = raw_scanner.next().string_text(raw_scanner.source())
    let second = escape_scanner.next().string_text(escape_scanner.source())
    assert_eq(first, second)
    assert_eq(first.length(), 2)
    assert_eq(first.units()[0].to_int(), 0xd800 + ((code - 0x10000) >> 10))
    assert_eq(first.units()[1].to_int(), 0xdc00 + ((code - 0x10000) & 1023))
    assert_eq(raw_scanner.diagnostics().length(), 0)
    assert_eq(escape_scanner.diagnostics().length(), 0)
  }
}

///|
test "all three digit octal spellings apply the first digit length restriction" {
  for value in 0..<512 {
    let octal = value.to_string(radix=8)
    let prefix = if octal.length() == 1 {
      "00"
    } else if octal.length() == 2 {
      "0"
    } else {
      ""
    }
    let scanner = @lexer.Scanner(input(@utf8.encode("'\\\{prefix}\{octal}'")))
    let token = scanner.next()
    let units = token.string_text(scanner.source()).units()
    assert_eq(token.flags, @lexer.HAS_ESCAPE | @lexer.LEGACY_OCTAL_ESCAPE)
    if value < 256 {
      assert_eq(units.length(), 1)
      assert_eq(units[0].to_int(), value)
    } else {
      assert_eq(units.length(), 2)
      assert_eq(units[0].to_int(), value >> 3)
      assert_eq(units[1].to_int(), 48 + (value & 7))
    }
  }
}

///|
test "cooked cache is lazy deduplicates code units and retains immutable owning views" {
  let scanner = @lexer.Scanner(
    input(b"'a' '\\x61' '\\u0061' '\\u{61}' '\\uD800' '\\u{D800}'"),
  )
  let store = @lexer.CookedStore(scanner.source())
  assert_eq(store.token_count(), 0)
  assert_eq(store.value_count(), 0)
  for index in 0..<6 {
    let token = scanner.next()
    assert_eq(store.token_count(), index)
    let text = store.string_text(token)
    assert_eq(text.units()[0], if index < 4 { 97 } else { 0xd800 })
    assert_eq(store.string_text(token), text)
    assert_eq(store.token_count(), index + 1)
    assert_eq(store.value_count(), if index < 4 { 1 } else { 2 })
    let copy = text.units().to_owned()
    copy[0] = 0
    assert_eq(text.units()[0], if index < 4 { 97 } else { 0xd800 })
  }
  let retained = {
    let scanner = @lexer.Scanner(input(b"'\\uD800\xf0\x9f\x98\x80'"))
    let store = @lexer.CookedStore(scanner.source())
    store.string_text(scanner.next()).units()
  }
  for _ in 0..<1000 {
    let churn = Array::makei(100, index => index)
    assert_eq(churn[99], 99)
  }
  assert_eq(retained, [0xd800, 0xd83d, 0xde00])
  let original = input(b"'a'")
  let revised = original.revise(b"'b'").unwrap()
  let original_scanner = @lexer.Scanner(original)
  let revised_scanner = @lexer.Scanner(revised)
  let original_store = @lexer.CookedStore(original)
  let revised_store = @lexer.CookedStore(revised)
  let token = original_scanner.next()
  assert_eq(original_store.string_text(token).units(), [97])
  assert_eq(revised_store.string_text(revised_scanner.next()).units(), [98])
  assert_eq(original_store.string_text(token).units(), [97])
  let normalization = @lexer.Scanner(input(b"'\xc3\xa9' 'e\\u0301'"))
  let normalization_store = @lexer.CookedStore(normalization.source())
  ignore(normalization_store.string_text(normalization.next()))
  ignore(normalization_store.string_text(normalization.next()))
  assert_eq(normalization_store.value_count(), 2)
}

///|
test "forged raw string tokens are validated and failed values never enter a cache" {
  for
    bytes in [
      b"'\\xGG'", b"'\\u{110000}'", b"'\\\xff'", b"'\xed\xa0\x80'", b"'a\nb'", b"'a'b'",
      b"'a\\'", b"plain",
    ] {
    let source = input(bytes)
    let token : @lexer.Token = {
      kind: StringLiteral,
      flags: 0U,
      span: { start: 0, end: bytes.length(), },
    }
    let store = @lexer.CookedStore(source)
    try store.string_text(token) catch {
      _ => ()
    } noraise {
      _ => fail("forged invalid spelling was accepted")
    }
    assert_eq(store.token_count(), 0)
    assert_eq(store.value_count(), 0)
  }
  let source = input(b"'\\uD800'")
  let token : @lexer.Token = {
    kind: StringLiteral,
    flags: 0U,
    span: { start: 0, end: source.length(), },
  }
  assert_eq(token.string_text(source).units(), [0xd800])
  let wrong = { ..token, flags: 0x80000000U, }
  try wrong.string_text(source) catch {
    @lexer.LiteralError::InvalidToken => ()
    _ => fail("wrong checked literal error")
  } noraise {
    _ => fail("unknown flags were accepted")
  }
  for
    raw in [
      b"'\\\xff'", b"'\xc0\x80'", b"'\xed\xa0\x80'", b"'\xf4\x90\x80\x80'",
    ] {
    let scanner = @lexer.Scanner(input(raw), comments=Skip)
    assert_eq(scanner.next().kind, Unknown)
    assert_true(scanner.diagnostics().any(d => d.code == InvalidUtf8))
    assert_eq(scanner.next().kind, Eof)
  }
}
