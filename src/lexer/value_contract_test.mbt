///|
test "owning literal APIs reject incompatible token roles without polluting caches" {
  let source = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let token = @lexer.Scanner(source).next()
  let store = @lexer.CookedStore(source)
  let operations : Array[() -> Unit raise @lexer.LiteralError] = [
    () => ignore(token.string_text(source)),
    () => ignore(token.template_source(source)),
    () => ignore(token.template_text(source)),
    () => ignore(token.template_raw_text(source)),
    () => ignore(token.jsx_text(source)),
    () => ignore(token.jsx_attribute_text(source)),
    () => ignore(store.string_text(token)),
    () => ignore(store.template_text(token)),
    () => ignore(store.template_raw_text(token)),
    () => ignore(store.jsx_text(token)),
    () => ignore(store.jsx_attribute_text(token)),
  ]
  for operation in operations {
    try operation() catch {
      @lexer.LiteralError::InvalidToken => ()
      _ => fail("unexpected literal role error")
    } noraise {
      _ => fail("incompatible token role was decoded")
    }
    assert_eq(store.token_count(), 0)
    assert_eq(store.value_count(), 0)
  }
}

///|
test "canonical name APIs validate forged escapes and private delimiters" {
  for
    (bytes, expected) in [
      (b"\\x61", @lexer.IdentifierError::InvalidEscape(0)),
      (b"\\u0030", @lexer.IdentifierError::InvalidIdentifier(0)),
    ] {
    let source = @source.SourceText(
      bytes,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    let token : @lexer.Token = {
      kind: Identifier,
      flags: 0U,
      span: { start: 0, end: bytes.length(), },
    }
    try token.identifier_text(source) catch {
      actual => assert_eq(actual, expected)
    } noraise {
      _ => fail("forged name escape was accepted")
    }
  }
  let source = @source.SourceText(
    b"ab",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let private : @lexer.Token = {
    kind: PrivateIdentifier,
    flags: 0U,
    span: { start: 0, end: 2, },
  }
  try private.identifier_text(source) catch {
    @lexer.IdentifierError::InvalidToken => ()
    _ => fail("unexpected private delimiter error")
  } noraise {
    _ => fail("missing private delimiter was accepted")
  }
  let escaped = @source.SourceText(
    b"\\u00e9",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let name = @lexer.Scanner(escaped).next().identifier_text(escaped)
  assert_eq(name, b"\xc3\xa9")
}
