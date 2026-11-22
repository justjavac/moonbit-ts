///|
test "arrow Unicode byte spans binding roles nullable fields and UTF16 positions" {
  let source = input(@utf8.encode("const f=(中,\\u0061=1)=>({é:中});"))
  for preserve_parens in [false, true] {
    let result = @parser.parse(source, lang=JavaScript, preserve_parens~)
    assert_false(result.has_errors())
    let tree = result.tree
    let variable = tree.child_at(tree.root(), 0)
    guard tree.data(tree.child_at(variable, 0))
      is VariableDeclarator(_, Some(arrow)) else {
      fail("arrow initializer")
    }
    guard tree.data(arrow)
      is ArrowFunctionExpression(types, parameters, return_type, body, true) else {
      fail("expression arrow fields")
    }
    assert_eq(types.length(), 0)
    assert_true(return_type is None)
    assert_eq(parameters.length(), 2)
    assert_eq(tree.flags(arrow), @ast.ARROW_EXPRESSION_BODY)
    assert_eq(tree.span(arrow), { start: 8, end: 34, })
    let first = tree.list_at(parameters, 0)
    assert_eq(tree.span(first), { start: 9, end: 12, })
    assert_eq(tree.identifier_role(first), @ast.IdentifierRole::Binding)
    guard tree.data(tree.list_at(parameters, 1))
      is AssignmentPattern(second, value) else {
      fail("default parameter")
    }
    assert_eq(tree.span(second), { start: 13, end: 19, })
    assert_eq(tree.identifier_role(second), @ast.IdentifierRole::Binding)
    assert_eq(tree.raw_text(second), b"\\u0061")
    assert_eq(tree.span(value), { start: 20, end: 21, })
    let object_node = match tree.data(body) {
      ParenthesizedExpression(inner) => inner
      _ => body
    }
    let property = tree.child_at(object_node, 0)
    guard tree.data(property)
      is ObjectProperty(key, reference, Init, false, false, false) else {
      fail("object body property")
    }
    assert_eq(tree.span(key), { start: 26, end: 28, })
    assert_eq(tree.identifier_role(key), @ast.IdentifierRole::Name)
    assert_eq(tree.span(reference), { start: 29, end: 32, })
    assert_eq(tree.identifier_role(reference), @ast.IdentifierRole::Reference)
    let map = @source.LineMap(source)
    for (offset, utf16) in [(9, 9), (12, 10), (26, 24), (29, 26), (32, 27)] {
      assert_eq(map.position(offset), {
        byte_offset: offset,
        utf16_offset: utf16,
        line: 0,
        column: utf16,
      })
    }
    tree.validate()
  }
}

///|
test "arrow transactions do not duplicate committed tokens or source comments" {
  let source = input(b"/* lead */const f=(a,b=1)=>{return a;}; // end\n")
  let result = @parser.parse(source, lang=JavaScript, tokens=true)
  assert_false(result.has_errors())
  assert_eq(result.comments().length(), 2)
  let kinds = result.tokens().map(token => token.kind)
  assert_eq(kinds, [
    @lexer.TokenKind::KwConst,
    Identifier,
    Equals,
    LeftParen,
    Identifier,
    Comma,
    Identifier,
    Equals,
    NumericLiteral,
    RightParen,
    Arrow,
    LeftBrace,
    KwReturn,
    Identifier,
    Semicolon,
    RightBrace,
    Semicolon,
    Eof,
  ])
  assert_eq(result.tokens().filter(token => token.kind == Eof).length(), 1)
  result.tree.validate()
}
