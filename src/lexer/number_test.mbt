///|
test "numeric spellings preserve raw bytes and classify separators and BigInt" {
  let cases : Array[(Bytes, @lexer.TokenKind, UInt32)] = [
    (b"0", NumericLiteral, 0U),
    (b"12", NumericLiteral, 0U),
    (b".5", NumericLiteral, 0U),
    (b"1.", NumericLiteral, 0U),
    (b"0.125E+3", NumericLiteral, 0U),
    (b"1e-99", NumericLiteral, 0U),
    (b"1e999999999999999999999", NumericLiteral, 0U),
    (b"0xDeAd", NumericLiteral, 0U),
    (b"0XfF", NumericLiteral, 0U),
    (b"0o01234567", NumericLiteral, 0U),
    (b"0O7", NumericLiteral, 0U),
    (b"0b101001", NumericLiteral, 0U),
    (b"0B0", NumericLiteral, 0U),
    (b"1_000", NumericLiteral, @lexer.NUMERIC_SEPARATOR),
    (b"1_2.3_4e+5_6", NumericLiteral, @lexer.NUMERIC_SEPARATOR),
    (b"0.0_1", NumericLiteral, @lexer.NUMERIC_SEPARATOR),
    (b".1_2e3_4", NumericLiteral, @lexer.NUMERIC_SEPARATOR),
    (b"0xF_f", NumericLiteral, @lexer.NUMERIC_SEPARATOR),
    (b"0o0_7", NumericLiteral, @lexer.NUMERIC_SEPARATOR),
    (b"0b1_0_1", NumericLiteral, @lexer.NUMERIC_SEPARATOR),
    (b"0n", BigIntLiteral, 0U),
    (b"123456789012345678901234567890n", BigIntLiteral, 0U),
    (b"0xFFn", BigIntLiteral, 0U),
    (b"0o0123n", BigIntLiteral, 0U),
    (b"0B101n", BigIntLiteral, 0U),
    (b"1_000n", BigIntLiteral, @lexer.NUMERIC_SEPARATOR),
    (b"0xF_Fn", BigIntLiteral, @lexer.NUMERIC_SEPARATOR),
    (b"00", NumericLiteral, @lexer.LEGACY_OCTAL),
    (b"0777", NumericLiteral, @lexer.LEGACY_OCTAL),
    (b"0008", NumericLiteral, @lexer.LEGACY_NON_OCTAL_DECIMAL),
    (b"089", NumericLiteral, @lexer.LEGACY_NON_OCTAL_DECIMAL),
    (b"08.1e2", NumericLiteral, @lexer.LEGACY_NON_OCTAL_DECIMAL),
    (b"009e-2", NumericLiteral, @lexer.LEGACY_NON_OCTAL_DECIMAL),
    (
      b"08.1_2e3_4",
      NumericLiteral,
      @lexer.LEGACY_NON_OCTAL_DECIMAL | @lexer.NUMERIC_SEPARATOR,
    ),
  ]
  for (raw, kind, flags) in cases {
    let scanner = @lexer.Scanner(input(raw), tokens=true)
    let token = scanner.peek()
    assert_eq(scanner.position(), 0)
    assert_eq(token.kind, kind, msg="kind of \{raw}")
    assert_eq(token.flags, flags, msg="flags of \{raw}")
    assert_eq(token.span.start, 0)
    assert_eq(token.span.end, raw.length())
    assert_eq(scanner.source().slice(token.span).unwrap(), raw[:])
    assert_eq(scanner.peek(), token)
    assert_eq(scanner.next(), token)
    assert_eq(scanner.diagnostics().length(), 0)
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.tokens().length(), 2)
    assert_true(token.is_valid(scanner.source()))
  }
}

///|
test "invalid numeric separators radices exponent and BigInt recover once" {
  let cases : Array[Bytes] = [
    b"0x", b"0o", b"0b", b"0x_1", b"0b_0", b"0o_7", b"0xn", b"0b2", b"0b102", b"0o8",
    b"0o78", b"0xfg", b"1_", b"1__0", b"1___0", b"0_1", b"00_1", b"08_1", b"1._0",
    b"1_.0", b"1.0_", b"1e", b"1e+", b"1e-", b"1e_2", b"1e+_2", b"1_e2", b"1e2_",
    b"0x1_", b"0o7__0", b"0b1_2", b"1.n", b".5n", b"1.0n", b"1e2n", b"1e-2n", b"00n",
    b"077n", b"08n", b"0_0n", b"1N", b"1na", b"1n0", b"0b10n2", b"0x1nn", b"1abc",
    b"0foo", b"1$", b"1\\u0061", b"1\\u{61}", b"1\\u{110000}", b"1\\x", b"077e2",
    b"1\xe4\xb8\xad", b"1\xf0\x90\x90\x80", b"1a\xcc\x81", b"1\xe4\xb8\xad\xe2\x80\x8c",
  ]
  for raw in cases {
    let buffer = @buffer.Buffer()
    buffer.write_bytesview(raw)
    buffer.write_bytesview(b";tail")
    let scanner = @lexer.Scanner(input(buffer.to_bytes()), tokens=true)
    let bad = scanner.peek()
    assert_eq(bad.kind, Unknown, msg="rejection of \{raw}")
    assert_eq(bad.span.end, raw.length(), msg="recovery of \{raw}")
    assert_eq(scanner.diagnostics().length(), 1)
    let diagnostic = scanner.diagnostics()[0]
    assert_eq(diagnostic.code, InvalidNumber)
    assert_eq(diagnostic.code.id(), 1011U)
    assert_eq(diagnostic.span, bad.span)
    assert_eq(scanner.peek(), bad)
    assert_eq(scanner.next(), bad)
    assert_eq(scanner.next().kind, Semicolon)
    assert_eq(scanner.next().kind, Identifier)
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.diagnostics().length(), 1)
    assert_eq(scanner.tokens().length(), 4)
  }
}

///|
test "numeric boundaries retain following trivia operators and legacy octal fractions" {
  let scanner = @lexer.Scanner(input(b"077.5 08.5 1+2 1e+2/*x*/3\n4n"))
  assert_eq(scanner.next().flags, @lexer.LEGACY_OCTAL)
  let fraction = scanner.next()
  assert_eq(scanner.source().slice(fraction.span).unwrap(), b".5"[:])
  assert_eq(scanner.next().flags, @lexer.LEGACY_NON_OCTAL_DECIMAL)
  assert_eq(scanner.next().kind, NumericLiteral)
  assert_eq(scanner.next().kind, Plus)
  assert_eq(scanner.next().kind, NumericLiteral)
  assert_eq(scanner.next().kind, NumericLiteral)
  assert_eq(scanner.next().kind, NumericLiteral)
  let bigint = scanner.next()
  assert_eq(bigint.kind, BigIntLiteral)
  assert_true(bigint.newline_before())
  assert_eq(scanner.next().kind, Eof)
  assert_eq(scanner.diagnostics().length(), 0)
  assert_eq(scanner.comments().length(), 1)
}

///|
test "numeric recovery never skips malformed UTF-8 or consumes a non-identifier scalar" {
  for bytes in [b"1\xfftail", b"1a\xfftail", b"0b2\xed\xa0\x80tail"] {
    let scanner = @lexer.Scanner(input(bytes), comments=Skip)
    for ;; {
      if scanner.next().kind == Eof {
        break
      }
    }
    assert_true(scanner.diagnostics().any(d => d.code == InvalidUtf8))
  }
  let scanner = @lexer.Scanner(input(b"1\xc2\xa0name 2\xcc\x81x"))
  assert_eq(scanner.next().kind, NumericLiteral)
  assert_eq(scanner.next().kind, Identifier)
  assert_eq(scanner.next().kind, NumericLiteral)
  assert_eq(scanner.next().kind, Unknown)
  assert_eq(scanner.next().kind, Identifier)
  assert_eq(scanner.diagnostics().length(), 1)
  assert_eq(scanner.diagnostics()[0].code, InvalidIdentifier)
}

///|
test "generated radix spellings and every separator gap follow the lexical grammar" {
  for (prefix, radix) in [("0b", 2), ("0o", 8), ("0x", 16)] {
    for value in 0..<1024 {
      let digits = @utf8.encode(value.to_string(radix~))
      for bigint in [false, true] {
        for gap in 0..<digits.length() {
          let buffer = @buffer.Buffer()
          buffer.write_bytesview(@utf8.encode(prefix))
          buffer.write_bytesview(digits[:gap])
          if gap > 0 {
            buffer.write_byte(b'_')
          }
          buffer.write_bytesview(digits[gap:])
          if bigint {
            buffer.write_byte(b'n')
          }
          let scanner = @lexer.Scanner(input(buffer.to_bytes()))
          assert_eq(
            scanner.next().kind,
            if bigint {
              BigIntLiteral
            } else {
              NumericLiteral
            },
          )
          assert_eq(scanner.next().kind, Eof)
          assert_eq(scanner.diagnostics().length(), 0)
        }
      }
    }
  }
}

///|
test "long BigInt and separator runs remain raw bounded token scans" {
  for separator in [false, true] {
    let buffer = @buffer.Buffer()
    for index in 0..<65536 {
      if separator && index > 0 {
        buffer.write_byte(b'_')
      }
      buffer.write_byte(b'9')
    }
    buffer.write_byte(b'n')
    let raw = buffer.to_bytes()
    let scanner = @lexer.Scanner(input(raw))
    let token = scanner.next()
    assert_eq(token.kind, BigIntLiteral)
    assert_eq(token.span.end, raw.length())
    assert_eq(scanner.source().slice(token.span).unwrap(), raw[:])
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.diagnostics().length(), 0)
  }
}
