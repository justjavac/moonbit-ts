///|
test "registered kinds preserve IDs and every keyword has exact byte spelling" {
  assert_eq(@lexer.SCHEMA_VERSION, 3U)
  assert_eq(@lexer.TOKEN_KIND_COUNT, 158)
  let mut keywords = 0
  let mut assignments = 0
  for id in 0..<@lexer.TOKEN_KIND_COUNT {
    let kind = @lexer.TokenKind::from_id(id.reinterpret_as_uint()).unwrap()
    assert_eq(kind.id(), id.reinterpret_as_uint())
    if kind.is_keyword() {
      keywords += 1
      assert_true(kind.is_identifier_name())
      let spelling = kind.spelling().unwrap()
      assert_eq(@lexer.keyword(spelling), Some(kind))
      // Changing length or first byte must not select a different keyword slot.
      assert_true(
        @lexer.keyword(spelling[:spelling.length() - 1]) != Some(kind),
      )
      assert_true(@lexer.keyword(spelling[1:]) != Some(kind))
    }
    if kind.is_assignment_operator() {
      assignments += 1
      assert_eq(kind.precedence(), 2)
      assert_true(kind.is_right_associative())
    }
  }
  assert_eq(keywords, @lexer.KEYWORD_COUNT)
  assert_eq(keywords, 85)
  assert_eq(assignments, 16)
  assert_true(@lexer.TokenKind::from_id(158U) is None)
  assert_true(@lexer.TokenKind::from_id(0xffffffffU) is None)
  assert_true(@lexer.keyword(b"") is None)
  assert_true(@lexer.keyword(b"Const") is None)
  assert_true(@lexer.keyword(b"constx") is None)
  assert_true(@lexer.keyword(b"con\x00st") is None)
  assert_true(@lexer.keyword(b"\xffonst") is None)
}

///|
test "token kind equality agrees with every registered tag pair" {
  let kinds = Array::makei(@lexer.TOKEN_KIND_COUNT, index => {
    @lexer.TokenKind::from_id(index.reinterpret_as_uint()).unwrap()
  })
  for left, a in kinds {
    for right, b in kinds {
      assert_eq(a == b, left == right)
    }
  }
}

///|
test "operator ordering and reserved/contextual roles are independent" {
  let plus : @lexer.TokenKind = Plus
  let star : @lexer.TokenKind = Star
  let power : @lexer.TokenKind = Power
  let shift : @lexer.TokenKind = ShiftLeft
  let equal : @lexer.TokenKind = StrictEquals
  assert_true(plus.precedence() < star.precedence())
  assert_true(star.precedence() < power.precedence())
  assert_true(shift.precedence() < plus.precedence())
  assert_true(equal.precedence() < shift.precedence())
  assert_true(power.is_right_associative())
  assert_false(star.is_right_associative())
  assert_true(
    (@lexer.TokenKind::KwClass.properties() & @lexer.CATEGORY_RESERVED) != 0U,
  )
  assert_true(
    (@lexer.TokenKind::KwLet.properties() & @lexer.CATEGORY_STRICT) != 0U,
  )
  assert_true(
    (@lexer.TokenKind::KwAwait.properties() & @lexer.CATEGORY_AWAIT_CONTEXT) !=
    0U,
  )
  assert_true(
    (@lexer.TokenKind::KwAs.properties() & @lexer.CATEGORY_TYPESCRIPT) != 0U,
  )
  assert_true(
    (@lexer.TokenKind::KwSource.properties() & @lexer.CATEGORY_PROPOSAL) != 0U,
  )
  assert_eq(@lexer.TokenKind::QuestionDot.spelling(), Some(b"?."))
  assert_eq(@lexer.TokenKind::ShiftUnsignedEquals.spelling(), Some(b">>>="))
  assert_false(@lexer.TokenKind::PrivateIdentifier.is_identifier_name())
}

///|
test "Unicode identifiers use scalar values and preserve ECMAScript additions" {
  assert_eq(@lexer.UNICODE_VERSION, "17.0.0")
  assert_eq(@lexer.UNICODE_ID_START_COUNT, 145916)
  assert_eq(@lexer.UNICODE_ID_CONTINUE_COUNT, 149240)
  for code in [0x61U, 0x3b1U, 0x4e2dU, 0x10400U, 0x20000U, 0x30000U] {
    assert_true(@lexer.unicode_id_start(code))
    assert_true(@lexer.unicode_id_continue(code))
  }
  assert_false(@lexer.unicode_id_start(0x24U))
  assert_false(@lexer.unicode_id_start(0x5fU))
  assert_true(@lexer.identifier_start(0x24U))
  assert_true(@lexer.identifier_start(0x5fU))
  for code in [0x30U, 0x301U, 0x200cU, 0x200dU] {
    assert_false(@lexer.identifier_start(code))
    assert_true(@lexer.identifier_continue(code))
  }
  for code in [0U, 0x1f600U, 0xd800U, 0xdfffU, 0x110000U, 0xffffffffU] {
    assert_false(@lexer.identifier_start(code))
    assert_false(@lexer.identifier_continue(code))
  }
}

///|
test "ASCII classes distinguish whitespace, line endings and digit roles" {
  for byte in 0..<256 {
    let value = byte.to_byte()
    let flags = @lexer.ascii_flags(value)
    if byte >= 128 {
      assert_eq(flags, 0U)
    }
    let decimal = byte >= 48 && byte <= 57
    let hex = decimal ||
      (byte >= 65 && byte <= 70) ||
      (byte >= 97 && byte <= 102)
    assert_eq((flags & @lexer.ASCII_DECIMAL) != 0U, decimal)
    assert_eq((flags & @lexer.ASCII_HEX) != 0U, hex)
  }
  for
    code in [
      9U, 11U, 12U, 32U, 160U, 0x1680U, 0x2000U, 0x202fU, 0x205fU, 0x3000U, 0xfeffU,
    ] {
    assert_true(@lexer.whitespace(code))
    assert_false(@lexer.line_terminator(code))
  }
  for code in [10U, 13U, 0x2028U, 0x2029U] {
    assert_false(@lexer.whitespace(code))
    assert_true(@lexer.line_terminator(code))
  }
  for code in [0x85U, 0x180eU, 0x200bU, 0xd800U, 0x110000U] {
    assert_false(@lexer.whitespace(code))
    assert_false(@lexer.line_terminator(code))
  }
}
