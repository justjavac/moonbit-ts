///|
fn primary(result : @parser.ParseResult) -> @ast.NodeId raise {
  result.tree.child_at(result.tree.child_at(result.tree.root(), 0), 0)
}

///|
test "ordinary literal primary kinds keep raw spans across source goals and table policies" {
  let cases : Array[(Bytes, @ast.NodeKind)] = [
    (b"true;", BooleanLiteral),
    (b"false;", BooleanLiteral),
    (b"null;", NullLiteral),
    (b"this;", ThisExpression),
    (b"0n;", BigIntLiteral),
    (b"123_456n;", BigIntLiteral),
    (b"0xffn;", BigIntLiteral),
    (b"0o77n;", BigIntLiteral),
    (b"0B1_0n;", BigIntLiteral),
    (b"'\\uD800';", StringLiteral),
    (b"\xe4\xb8\xad;", Identifier),
    (b"\\u0061;", Identifier),
    (b"async;", Identifier),
  ]
  for source_type in [@parser.SourceType::Module, Script, CommonJs] {
    for tokens in [false, true] {
      for (bytes, expected) in cases {
        let result = @parser.parse(
          input(bytes),
          lang=JavaScript,
          source_type~,
          tokens~,
        )
        assert_false(result.has_errors())
        let tree = result.tree
        tree.validate()
        let node = primary(result)
        assert_eq(tree.kind(node), expected)
        assert_eq(tree.span(node), { start: 0, end: bytes.length() - 1, })
        assert_eq(tree.child_count(node), 0)
        if expected != ThisExpression {
          assert_eq(tree.raw_text(node), bytes[:bytes.length() - 1])
        }
        if expected == Identifier {
          assert_eq(tree.identifier_role(node), Reference)
        }
        if !tokens {
          assert_eq(result.tokens().length(), 0)
        }
      }
    }
  }
}

///|
test "literal grouping facts and byte spans remain relative to an owning source view" {
  let backing = b"junk((true));tail"
  for preserve_parens in [false, true] {
    let result = @parser.parse(
      input(backing[4:13]),
      lang=JavaScript,
      preserve_parens~,
    )
    assert_false(result.has_errors())
    let tree = result.tree
    let outer = primary(result)
    let node = if preserve_parens {
      tree.child_at(tree.child_at(outer, 0), 0)
    } else {
      outer
    }
    assert_eq(tree.data(node), BooleanLiteral(true))
    assert_eq(tree.span(node), { start: 2, end: 6, })
    assert_eq(tree.span(tree.root()), { start: 0, end: 9, })
    assert_eq(tree.raw_text(node), b"true")
    tree.validate()
  }
}

///|
test "legacy literal facts survive without tokens and strict source goals reject them" {
  let cases : Array[(Bytes, @ast.NodeKind, UInt32, @diagnostics.Code)] = [
    (b"077;", NumericLiteral, 16U, InvalidNumber),
    (b"08.5;", NumericLiteral, 32U, InvalidNumber),
    (b"'\\1';", StringLiteral, 64U, InvalidStringEscape),
    (b"'\\8';", StringLiteral, 128U, InvalidStringEscape),
  ]
  for (bytes, kind, flag, diagnostic) in cases {
    for tokens in [false, true] {
      let source = input(bytes)
      let script = @parser.parse(
        source,
        lang=JavaScript,
        source_type=Script,
        tokens~,
      )
      assert_false(script.has_errors())
      assert_eq(script.tree.kind(primary(script)), kind)
      assert_eq(script.tree.flags(primary(script)), flag)
      script.tree.validate()
      let module_result = @parser.parse(
        source,
        lang=JavaScript,
        source_type=Module,
        tokens~,
      )
      assert_true(module_result.has_errors())
      assert_true(
        module_result.diagnostics().any(item => item.code == diagnostic),
      )
      assert_eq(module_result.tree.flags(primary(module_result)), flag)
      module_result.tree.validate()
    }
  }
  for bytes in [b"0o77;", b"'\\0';", b"'\\x38';"] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Module,
    )
    assert_false(result.has_errors())
    assert_eq(result.tree.flags(primary(result)), 0U)
  }
}

///|
test "escaped literal keywords and literal assignment targets remain invalid" {
  for
    bytes in [
      b"tr\\u0075e;", b"f\\u0061lse;", b"n\\u0075ll;", b"th\\u0069s;", b"true=1;",
      b"null=1;", b"this=1;", b"1n=1;", b"(/a/)=1;", b"01n;", b"1.2n;", b"0x_n;",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(result.has_errors())
    assert_false(result.diagnostics().any(item => item.code == InvalidAst))
    result.tree.validate()
  }
}
