///|
fn input(bytes : BytesView) -> @source.SourceText {
  @source.SourceText(bytes, file_id=@source.FileId::from_index(0).unwrap())
}

///|
test "scanner validates all regions and preserves token/trivia snapshots" {
  let scanner = @lexer.Scanner(
    input(
      b"\xef\xbb\xbf#!/bin/mbts\n// \xe4\xb8\xad\nconst x='hi'; /* end */\n",
    ),
    tokens=true,
  )
  let first = scanner.next()
  assert_eq(first.kind, KwConst)
  assert_true(first.newline_before())
  for ;; {
    if scanner.next().kind == Eof {
      break
    }
  }
  assert_eq(scanner.diagnostics().length(), 0)
  assert_eq(scanner.comments().length(), 3)
  assert_eq(scanner.comments()[0].kind, Hashbang)
  assert_eq(scanner.comments()[0].span.start, 3)
  assert_eq(scanner.tokens().length(), 6)
  let eof = scanner.tokens()[scanner.tokens().length() - 1]
  assert_eq(scanner.next(), eof)
  assert_eq(scanner.tokens().length(), 6)
  for token in scanner.tokens() {
    assert_true(token.is_valid(scanner.source()))
  }
}

///|
test "invalid UTF-8 cannot hide in skipped comments or strings" {
  let cases : Array[Bytes] = [
    b"\xc0\x80", b"\xed\xa0\x80", b"\xf4\x90\x80\x80", b"\xe2\x82", b"// \xff\nx",
    b"/* \xed\xa0\x80 */x", b"'\xc0\xaf'",
  ]
  for bytes in cases {
    let scanner = @lexer.Scanner(input(bytes), comments=Skip)
    for ;; {
      if scanner.next().kind == Eof {
        break
      }
    }
    assert_true(
      scanner.diagnostics().any(diagnostic => diagnostic.code == InvalidUtf8),
    )
    assert_eq(scanner.comments().length(), 0)
  }
}

///|
test "decimal and radix boundaries compose with registered words" {
  let scanner = @lexer.Scanner(
    input(b".5 1. 1.25e-2 if true class 0xff 1_000"),
    tokens=true,
  )
  assert_eq(scanner.next().kind, NumericLiteral)
  assert_eq(scanner.next().kind, NumericLiteral)
  assert_eq(scanner.next().kind, NumericLiteral)
  assert_eq(scanner.diagnostics().length(), 0)
  assert_eq(scanner.next().kind, KwIf)
  assert_eq(scanner.next().kind, KwTrue)
  assert_eq(scanner.next().kind, KwClass)
  assert_eq(scanner.next().kind, NumericLiteral)
  assert_eq(scanner.next().kind, NumericLiteral)
  assert_eq(scanner.next().kind, Eof)
  assert_eq(scanner.diagnostics().length(), 0)
}

///|
test "block comment line terminators survive a collect switch" {
  for policy in [@lexer.CommentPolicy::Collect, Skip] {
    let scanner = @lexer.Scanner(input(b"x/*\xe2\x80\xa8*/y"), comments=policy)
    assert_eq(scanner.next().kind, Identifier)
    let second = scanner.next()
    assert_eq(second.kind, Identifier)
    assert_true(second.newline_before())
    assert_eq(second.span.start, 8)
    assert_eq(scanner.diagnostics().length(), 0)
  }
}
