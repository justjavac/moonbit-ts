///|
test "initial token IDs, byte keyword lookup and operator definitions agree" {
  let kinds : Array[@lexer.TokenKind] = [
    Eof,
    Identifier,
    NumericLiteral,
    StringLiteral,
    KwVar,
    KwLet,
    KwConst,
    KwFunction,
    KwReturn,
    LeftParen,
    RightParen,
    LeftBrace,
    RightBrace,
    Comma,
    Semicolon,
    Plus,
    Minus,
    Star,
    Slash,
    Equals,
    Unknown,
  ]
  for i, kind in kinds {
    assert_eq(kind.id(), i.reinterpret_as_uint())
  }
  assert_eq(@lexer.keyword(b"const"), Some(KwConst))
  assert_eq(@lexer.keyword(b"constructor"), Some(KwConstructor))
  assert_true(@lexer.keyword(b"Const") is None)
  assert_true(@lexer.TokenKind::Plus.operator() is Some(Add))
  let token : @lexer.Token = {
    kind: Identifier,
    flags: @lexer.NEWLINE_BEFORE,
    span: { start: 1, end: 2, },
  }
  assert_true(token.newline_before())
}

///|
test "token schema rejects invalid byte spans, EOF positions and reserved flags" {
  let source = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let eof : @lexer.Token = {
    kind: Eof,
    flags: 0U,
    span: { start: 1, end: 1, },
  }
  assert_true(eof.is_valid(source))
  let misplaced : @lexer.Token = {
    kind: Eof,
    flags: 0U,
    span: { start: 0, end: 0, },
  }
  assert_false(misplaced.is_valid(source))
  let bad_flags : @lexer.Token = {
    kind: Identifier,
    flags: 0x80000000U,
    span: { start: 0, end: 1, },
  }
  assert_false(bad_flags.is_valid(source))
  let bad_span : @lexer.Token = {
    kind: Identifier,
    flags: 0U,
    span: { start: 1, end: 2, },
  }
  assert_false(bad_span.is_valid(source))
}
