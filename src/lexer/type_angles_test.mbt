///|
test "type closers reread the suffix and restore the original retained token" {
  let cases : Array[(Bytes, @lexer.TokenKind, @lexer.TokenKind)] = [
    (b">=", GreaterThanEquals, Equals),
    (b">>", ShiftRight, GreaterThan),
    (b">>>", ShiftUnsigned, ShiftRight),
    (b">>=", ShiftRightEquals, GreaterThanEquals),
    (b">>>=", ShiftUnsignedEquals, ShiftRightEquals),
  ]
  for (spelling, compound, suffix_kind) in cases {
    for tokens in [false, true] {
      let bytes = b"/* before */\n" + spelling
      let scanner = @lexer.Scanner(input(bytes), tokens~)
      let current = scanner.next()
      assert_eq(current.kind, compound)
      let checkpoint = scanner.checkpoint_current(current)
      let close = scanner.rescan_type_close(current).unwrap()
      assert_eq(close.kind, GreaterThan)
      assert_eq(close.span, {
        start: current.span.start,
        end: current.span.start + 1,
      })
      assert_true(close.newline_before())
      let suffix = scanner.next()
      assert_eq(suffix.kind, suffix_kind)
      assert_eq(suffix.span.start, close.span.end)
      assert_false(suffix.newline_before())
      if tokens {
        assert_eq(scanner.tokens(), [close, suffix][:])
      }
      scanner.rewind(checkpoint)
      assert_eq(scanner.position(), bytes.length())
      assert_eq(scanner.comments().length(), 1)
      if tokens {
        assert_eq(scanner.tokens(), [current][:])
      }
      assert_eq(scanner.rescan_type_close(current), Some(close))
    }
  }
}
