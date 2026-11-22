///|
test "template quasis preserve raw spans roles and source-order expression children" {
  for tokens in [false, true] {
    let result = @parser.parse(
      input(b"`a${b}c${d}e`;"),
      lang=JavaScript,
      tokens~,
    )
    assert_false(result.has_errors())
    let tree = result.tree
    let node = primary(result)
    guard tree.data(node) is TemplateLiteral(quasis, expressions) else {
      fail("expected template")
    }
    assert_eq(quasis.length(), 3)
    assert_eq(expressions.length(), 2)
    assert_eq(tree.child_count(node), 5)
    let expected : Array[(@source.Span, @source.Span, @ast.TemplateRole, Bytes)] = [
      ({ start: 1, end: 2, }, { start: 0, end: 4, }, Head, b"a"),
      ({ start: 6, end: 7, }, { start: 5, end: 9, }, Middle, b"c"),
      ({ start: 11, end: 12, }, { start: 10, end: 13, }, Tail, b"e"),
    ]
    for i, (raw, span, role, bytes) in expected {
      let quasi = tree.list_at(quasis, i)
      assert_eq(tree.data(quasi), TemplateElement(raw, role, false))
      assert_eq(tree.span(quasi), span)
      assert_eq(tree.source().slice(raw).unwrap(), bytes[:])
      assert_eq(tree.child_at(node, i * 2), quasi)
      if i < expressions.length() {
        assert_eq(tree.child_at(node, i * 2 + 1), tree.list_at(expressions, i))
      }
    }
    assert_eq(tree.raw_text(tree.list_at(expressions, 0)), b"b")
    assert_eq(tree.raw_text(tree.list_at(expressions, 1)), b"d")
    tree.validate()
    if tokens {
      assert_eq(result.tokens().map(token => token.kind), [
        TemplateHead,
        Identifier,
        TemplateMiddle,
        Identifier,
        TemplateTail,
        Semicolon,
        Eof,
      ])
    }
  }
}

///|
test "template source TV and TRV are checked independently without eager AST cooking" {
  let cases : Array[(Bytes, Bytes, Array[UInt16], Array[UInt16])] = [
    (b"``;", b"", [], []),
    (b"`a\r\nb\rc`;", b"a\r\nb\rc", [97, 10, 98, 10, 99], [97, 10, 98, 10, 99]),
    (
      b"`\\uD800\\n`;",
      b"\\uD800\\n",
      [0xd800, 10],
      [92, 117, 68, 56, 48, 48, 92, 110],
    ),
    (
      b"`\xe4\xb8\xad\\`\\${x}`;",
      b"\xe4\xb8\xad\\`\\${x}",
      [0x4e2d, 96, 36, 123, 120, 125],
      [0x4e2d, 92, 96, 92, 36, 123, 120, 125],
    ),
  ]
  for (bytes, raw, tv, trv) in cases {
    let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    let tree = result.tree
    let quasi = tree.child_at(primary(result), 0)
    guard tree.data(quasi) is TemplateElement(content, NoSubstitution, false) else {
      fail("expected plain quasi")
    }
    assert_eq(tree.source().slice(content).unwrap(), raw[:])
    let token = result.tokens()[0]
    assert_eq(token.template_source(tree.source()), raw[:])
    assert_eq(token.template_text(tree.source()).unwrap().units(), tv[:])
    assert_eq(token.template_raw_text(tree.source()).units(), trv[:])
    tree.validate()
  }
}

///|
test "nested template object and regexp callers replace braces without duplicate tokens" {
  let bytes = b"`a${{x:`b${y}c`}.x}d${/[}]/g.test(z)}e`;"
  let expected : Array[@lexer.TokenKind] = [
    TemplateHead,
    LeftBrace,
    Identifier,
    Colon,
    TemplateHead,
    Identifier,
    TemplateTail,
    RightBrace,
    Dot,
    Identifier,
    TemplateMiddle,
    RegExpLiteral,
    Dot,
    Identifier,
    LeftParen,
    Identifier,
    RightParen,
    TemplateTail,
    Semicolon,
    Eof,
  ]
  for preserve_parens in [false, true] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      tokens=true,
      preserve_parens~,
    )
    assert_false(result.has_errors())
    assert_eq(result.tokens().map(token => token.kind), expected)
    let tree = result.tree
    let templates = [
      for i in 0..<tree.node_count() if tree.kind(
        @ast.NodeId::from_index(i).unwrap(),
      ) ==
      TemplateLiteral => i
    ]
    assert_eq(templates.length(), 2)
    tree.validate()
  }
  for
    bytes in [
      b"f(`a${x}`,`b${`c${y}`}`);", b"[`a${{x:[y,,]}}`];", b"tag`a${import('x').then(f)}b`;",
      b"`a${1 / /x/.test(y)}b`;",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_false(result.has_errors())
    result.tree.validate()
  }
}

///|
test "undefined cooked values require a tag but source errors always remain errors" {
  for
    raw in [
      "`\\x`", "`\\x0g`", "`\\u`", "`\\u0GG0`", "`\\u{}`", "`\\u{110000}`", "`\\01`",
      "`\\08`", "`\\8`", "`\\9`", "`\\1`", "`\\x${a}\\8`",
    ] {
    for preserve_parens in [false, true] {
      let tagged = @parser.parse(
        input(@utf8.encode("tag" + raw + ";")),
        lang=JavaScript,
        tokens=true,
        preserve_parens~,
      )
      assert_false(tagged.has_errors())
      assert_true(
        tagged.tree.data(primary(tagged)) is TaggedTemplateExpression(_, _),
      )
      assert_true(
        tagged
        .tokens()
        .any(token => (token.flags & @lexer.INVALID_ESCAPE) != 0U),
      )
      let untagged = @parser.parse(
        input(@utf8.encode(raw + ";")),
        lang=JavaScript,
        preserve_parens~,
      )
      assert_true(
        untagged.diagnostics().any(item => item.code == InvalidTemplateEscape),
      )
      assert_false(untagged.diagnostics().any(item => item.code == InvalidAst))
      tagged.tree.validate()
      untagged.tree.validate()
    }
  }
  for bytes in [b"tag`\xff`;", b"tag`\\\xff`;", b"tag`a${x}\xff`;"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(result.diagnostics().any(item => item.code == InvalidUtf8))
    assert_false(result.diagnostics().any(item => item.code == InvalidAst))
    result.tree.validate()
  }
}

///|
test "tagged template new call chain boundaries and malformed templates are explicit" {
  for
    bytes in [
      b"tag`x`;", b"f()`x`(a).b;", b"new tag`x`();", b"new (f()`x`)();", b"(a?.b)`x`;",
      b"new C()`x`;", b"({x:1})`y`;", b"tag\n`x`;",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      preserve_parens=false,
    )
    assert_false(result.has_errors())
    result.tree.validate()
  }
  for bytes in [b"a?.b`x`;", b"a?.()`x`;", b"a?.`x`;"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(
      result.diagnostics().any(item => item.code == InvalidOptionalChain),
    )
    assert_false(result.diagnostics().any(item => item.code == InvalidAst))
    result.tree.validate()
  }
  for
    bytes in [
      b"`", b"`a${b;", b"`a${b}tail", b"`a${}`;", b"`a${{x:1}}tail", b"tag`a${b)",
      b"`a${b}\\x",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(result.has_errors())
    assert_false(result.diagnostics().any(item => item.code == InvalidAst))
    result.tree.validate()
  }
  let nested = input(
    @utf8.encode(
      [ for _ in 0..<128 => "`a${" ].join("") +
      "x" +
      [ for _ in 0..<128 => "}b`" ].join("") +
      ";",
    ),
  )
  let result = @parser.parse(nested, lang=JavaScript, max_depth=16)
  assert_true(result.diagnostics().any(item => item.code == WorkBudgetExceeded))
  assert_eq(result.tree.node_count(), 1)
}
