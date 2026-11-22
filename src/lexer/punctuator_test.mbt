///|
test "scanner uses longest punctuation and optional chaining digit boundaries" {
  let scanner = @lexer.Scanner(
    input(
      b">>>= >>> >>= >> >= > <<= << <= < === == = => !== != ! **= ** *= * &&= && &= & ||= || |= | ??= ?? ?.x ?.5 ? += ++ + -= -- - /= / %= % ^= ^ ~ @ [...]:;,(){}",
    ),
  )
  let expected : Array[@lexer.TokenKind] = [
    ShiftUnsignedEquals,
    ShiftUnsigned,
    ShiftRightEquals,
    ShiftRight,
    GreaterThanEquals,
    GreaterThan,
    ShiftLeftEquals,
    ShiftLeft,
    LessThanEquals,
    LessThan,
    StrictEquals,
    EqualsEquals,
    Equals,
    Arrow,
    StrictNotEquals,
    NotEquals,
    LogicalNot,
    PowerEquals,
    Power,
    StarEquals,
    Star,
    LogicalAndEquals,
    LogicalAnd,
    BitAndEquals,
    BitAnd,
    LogicalOrEquals,
    LogicalOr,
    BitOrEquals,
    BitOr,
    NullishEquals,
    Nullish,
    QuestionDot,
    Identifier,
    QuestionMark,
    NumericLiteral,
    QuestionMark,
    PlusEquals,
    PlusPlus,
    Plus,
    MinusEquals,
    MinusMinus,
    Minus,
    SlashEquals,
    Slash,
    PercentEquals,
    Percent,
    BitXorEquals,
    BitXor,
    BitNot,
    At,
    LeftBracket,
    Ellipsis,
    RightBracket,
    Colon,
    Semicolon,
    Comma,
    LeftParen,
    RightParen,
    LeftBrace,
    RightBrace,
  ]
  for kind in expected {
    assert_eq(scanner.next().kind, kind)
  }
  assert_eq(scanner.next().kind, Eof)
  assert_eq(scanner.diagnostics().length(), 0)
}

///|
test "punctuator EOF prefixes and adjacent maximum spellings keep precise spans" {
  for
    raw in [
      b">", b">>", b">>>", b">>>=", b"?", b"?.", b"??", b"??=", b"*", b"**", b"**=",
    ] {
    let scanner = @lexer.Scanner(input(raw))
    let token = scanner.next()
    assert_eq(token.span.end, raw.length())
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.diagnostics().length(), 0)
  }
  let scanner = @lexer.Scanner(input(b"... ... .5 ?.5 ??= <<=>>>=!====>"))
  let kinds : Array[@lexer.TokenKind] = [
    Ellipsis,
    Ellipsis,
    NumericLiteral,
    QuestionMark,
    NumericLiteral,
    NullishEquals,
    ShiftLeftEquals,
    ShiftUnsignedEquals,
    StrictNotEquals,
    EqualsEquals,
    GreaterThan,
  ]
  for kind in kinds {
    assert_eq(scanner.next().kind, kind)
  }
  assert_eq(scanner.next().kind, Eof)
}
