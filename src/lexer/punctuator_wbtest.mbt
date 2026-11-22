///|
test "generated matcher covers all registered punctuators and rejects invalid offsets" {
  let mut checked = 0
  for id in 0..<TOKEN_KIND_COUNT {
    let kind = TokenKind::from_id(id.reinterpret_as_uint()).unwrap()
    if (kind.properties() & CATEGORY_PUNCTUATOR) == 0U {
      continue
    }
    let raw = kind.spelling().unwrap()
    let matched = punctuator(raw, 0)
    assert_eq(matched.kind, kind)
    assert_eq(matched.length, raw.length())
    checked += 1
  }
  assert_eq(checked, 59)
  assert_eq(punctuator(b"", 0).length, 0)
  assert_eq(punctuator(b"+", -1).length, 0)
  assert_eq(punctuator(b"+", 1).length, 0)
  assert_eq(punctuator(b"\\", 0).kind, Unknown)
  assert_eq(punctuator(b"?.0", 0).kind, QuestionMark)
  assert_eq(punctuator(b"?.x", 0).kind, QuestionDot)
}
