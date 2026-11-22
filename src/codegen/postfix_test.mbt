///|
/// Compare every edge, syntax bit and raw leaf after reparsing canonical output.
fn assert_postfix_tree(original : @ast.Tree, again : @ast.Tree) -> Unit raise {
  assert_eq(again.node_count(), original.node_count())
  for index in 0..<original.node_count() {
    let id = @ast.NodeId::from_index(index).unwrap()
    let kind = original.kind(id)
    assert_eq(again.kind(id), kind)
    assert_eq(again.flags(id), original.flags(id))
    match original.data(id) {
      Identifier(_) =>
        assert_eq(again.identifier_role(id), original.identifier_role(id))
      VariableStatement(form, declarations) => {
        guard again.data(id)
          is VariableStatement(actual_form, actual_declarations) else {
          fail("declaration projection changed")
        }
        assert_eq(actual_form, form)
        assert_eq(actual_declarations.length(), declarations.length())
      }
      ForOfStatement(_, _, _, iteration) => {
        guard again.data(id) is ForOfStatement(_, _, _, actual_iteration) else {
          fail("iteration projection changed")
        }
        assert_eq(actual_iteration, iteration)
      }
      PatternProperty(_, _, shorthand, computed) => {
        guard again.data(id)
          is PatternProperty(_, _, actual_short, actual_computed) else {
          fail("pattern property projection changed")
        }
        assert_eq(actual_short, shorthand)
        assert_eq(actual_computed, computed)
      }
      BinaryExpression(_, _, operator)
      | LogicalExpression(_, _, operator)
      | AssignmentExpression(_, _, operator) => {
        let actual_operator = match again.data(id) {
          BinaryExpression(_, _, value)
          | LogicalExpression(_, _, value)
          | AssignmentExpression(_, _, value) => value
          _ => fail("operator projection changed")
        }
        assert_eq(actual_operator, operator)
      }
      TemplateElement(raw, role, invalid) => {
        guard again.data(id)
          is TemplateElement(actual_raw, actual_role, actual_invalid) else {
          fail("quasi projection changed")
        }
        assert_eq(actual_role, role)
        assert_eq(actual_invalid, invalid)
        assert_eq(
          again.source().slice(actual_raw).unwrap(),
          original.source().slice(raw).unwrap(),
        )
      }
      MemberExpression(_, _, computed, optional) => {
        guard again.data(id)
          is MemberExpression(_, _, actual_computed, actual_optional) else {
          fail("member projection changed")
        }
        assert_eq(actual_computed, computed)
        assert_eq(actual_optional, optional)
      }
      ObjectProperty(_, _, form, is_method, shorthand, computed) => {
        guard again.data(id)
          is ObjectProperty(
            _,
            _,
            actual_form,
            actual_method,
            actual_short,
            actual_computed,
          ) else {
          fail("property projection changed")
        }
        assert_eq(actual_form, form)
        assert_eq(actual_method, is_method)
        assert_eq(actual_short, shorthand)
        assert_eq(actual_computed, computed)
      }
      _ => ()
    }
    assert_eq(again.child_count(id), original.child_count(id))
    for child in 0..<original.child_count(id) {
      assert_eq(again.child_at(id, child), original.child_at(id, child))
    }
    if kind
      is (Identifier
      | PrivateIdentifier
      | NumericLiteral
      | StringLiteral
      | BigIntLiteral
      | RegExpLiteral) {
      assert_eq(again.raw_text(id), original.raw_text(id))
    }
  }
}

///|
test "postfix triples keep every AST edge and syntax bit after canonical emission" {
  let suffixes = [".x", "[k]", "(v)", "?.x", "?.[k]", "?.(v)"]
  let mut checked = 0
  for head in ["a", "f()", "new C()", "(new C)", "(a?.b)"] {
    for code in 0..<216 {
      let mut digits = code
      let text = StringBuilder()
      text.write_string(head)
      for _ in 0..<3 {
        text.write_string(suffixes[digits % 6])
        digits /= 6
      }
      text.write_string(";")
      let original = @parser.parse(
        source(@utf8.encode(text.to_string())),
        lang=JavaScript,
        preserve_parens=false,
      )
      assert_false(original.has_errors())
      for compact in [false, true] {
        let output = @codegen.print(original.tree, compact~)
        let again = @parser.parse(
          source(output),
          lang=JavaScript,
          preserve_parens=false,
        )
        assert_false(again.has_errors())
        assert_postfix_tree(original.tree, again.tree)
        assert_eq(@codegen.print(again.tree, compact~), output)
        checked += 1
      }
    }
  }
  assert_eq(checked, 2160)
}

///|
test "postfix printer restores chain constructor and numeric member boundaries" {
  let cases : Array[(Bytes, Bytes)] = [
    (b"a?.b.c(d);", b"a?.b.c(d);"),
    (b"(a?.b).c(d);", b"(a?.b).c(d);"),
    (b"(a?.b)();", b"(a?.b)();"),
    (b"(a?.b)?.(c);", b"(a?.b)?.(c);"),
    (b"(a?.b)?.c;", b"(a?.b)?.c;"),
    (b"a.b?.(...c,d,);", b"a.b?.(...c,d);"),
    (b"new C;", b"new C;"),
    (b"new C();", b"new C();"),
    (b"new C.x(a);", b"new C.x(a);"),
    (b"new C().x(a);", b"new C().x(a);"),
    (b"new new C().x(a);", b"new new C().x(a);"),
    (b"new (new C)(a);", b"new (new C)(a);"),
    (b"new (f())(a);", b"new (f())(a);"),
    (b"new (f().x)(a);", b"new (f().x)(a);"),
    (b"new (a?.b)(c);", b"new (a?.b)(c);"),
    (b"new (a?.b).c(d);", b"new (a?.b).c(d);"),
    (b"(new C).x(a);", b"(new C).x(a);"),
    (b"new C()?.x;", b"new C()?.x;"),
    (b"(42).x;", b"(42).x;"),
    (b"(a+b).x;", b"(a+b).x;"),
    (b"(a?.b).x=1;", b"(a?.b).x=1;"),
    (b"(a?.b).x++;", b"(a?.b).x++;"),
    (b"a.#x++;", b"a.#x++;"),
    (b"#x in a;", b"#x in a;"),
    (b"import('x',opts,).then(f);", b"import('x',opts).then(f);"),
    (b"import('x')(a);", b"import('x')(a);"),
    (b"import('x')?.then(f);", b"import('x')?.then(f);"),
    (b"new (import('x'))(a);", b"new (import('x'))(a);"),
    (b"import.meta.url;", b"import.meta.url;"),
  ]
  for (bytes, expected) in cases {
    let original = @parser.parse(
      source(bytes),
      lang=JavaScript,
      preserve_parens=false,
    )
    assert_false(original.has_errors())
    for compact in [true, false] {
      let output = @codegen.print(original.tree, compact~)
      if compact {
        assert_eq(output, expected)
      }
      let again = @parser.parse(
        source(output),
        lang=JavaScript,
        preserve_parens=false,
      )
      assert_false(again.has_errors())
      again.tree.validate()
      assert_postfix_tree(original.tree, again.tree)
      assert_eq(@codegen.print(again.tree, compact~), output)
    }
  }
}

///|
test "builder bare optional member chains cannot become assignment targets" {
  let builder = @ast.Builder(source(b"a b c"))
  let span : @source.Span = { start: 0, end: 5, }
  let a = builder.identifier({ start: 0, end: 1, })
  let b = builder.identifier({ start: 2, end: 3, }, role=Name)
  let c = builder.identifier({ start: 4, end: 5, }, role=Name)
  let optional = builder.member_access(a, b, span, optional=true)
  let tail = builder.member_access(optional, c, span)
  let assignment = builder.assignment(tail, a, span)
  let statement = builder.expression_statement(assignment, span)
  let root = builder.program(builder.list([statement]), span)
  let tree = builder.finish(root)
  tree.validate()
  expect_print_error(tree)
}
