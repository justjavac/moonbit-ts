///|
test "compiled operator metadata covers every JS lexical position exactly once" {
  let seen : Map[UInt32, Unit] = Map([])
  for index in 0..<@lexer.TOKEN_KIND_COUNT {
    let token = @lexer.TokenKind::from_id(index.reinterpret_as_uint()).unwrap()
    for
      (value, position) in [
        (token.operator(), @ast.OperatorPosition::Binary),
        (token.unary_operator(), Unary),
        (token.update_operator(), Update),
      ] {
      guard value is Some(operator) else { continue }
      assert_false(seen.contains(operator.id()))
      seen[operator.id()] = ()
      assert_eq(@ast.Operator::from_id(operator.id()), Some(operator))
      assert_eq(operator.bytes(), token.spelling().unwrap())
      assert_eq(operator.spelling(), @utf8.decode(operator.bytes()))
      if position == Binary {
        assert_true(operator.position() is (Binary | Logical | Assignment))
        assert_eq(operator.precedence(), token.precedence())
      } else {
        assert_eq(operator.position(), position)
        assert_eq(
          operator.precedence(),
          if position == Unary {
            15
          } else {
            16
          },
        )
      }
      assert_eq(operator.is_right_associative(), token.is_right_associative())
      assert_eq(operator.is_word(), token.is_keyword())
      assert_true(operator.spelling().length() > 0)
    }
  }
  assert_eq(seen.length(), @ast.OPERATOR_COUNT)
  for id in 1..<=@ast.OPERATOR_COUNT {
    assert_true(seen.contains(id.reinterpret_as_uint()))
  }
  assert_true(@ast.Operator::from_id(0U) is None)
  assert_true(@ast.Operator::from_id(51U) is None)
  assert_true(@lexer.TokenKind::KwAs.operator() is None)
  assert_true(@lexer.TokenKind::KwSatisfies.operator() is None)
  assert_true(@lexer.TokenKind::KwAwait.unary_operator() is None)
  assert_eq(@lexer.TokenKind::Plus.operator(), Some(@ast.Operator::Add))
  assert_eq(
    @lexer.TokenKind::Plus.unary_operator(),
    Some(@ast.Operator::Positive),
  )
}
