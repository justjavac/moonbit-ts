///|
/// Independent structural notation for low-precedence grammar and fixed cases.
fn low_shape(tree : @ast.Tree, id : @ast.NodeId) -> String raise {
  match tree.data(id) {
    ParenthesizedExpression(inner) => low_shape(tree, inner)
    AssignmentExpression(left, right, operator) =>
      "assign(\{operator.spelling()},\{low_shape(tree, left)},\{low_shape(tree, right)})"
    BinaryExpression(left, right, operator) =>
      "bin(\{operator.spelling()},\{low_shape(tree, left)},\{low_shape(tree, right)})"
    LogicalExpression(left, right, operator) =>
      "log(\{operator.spelling()},\{low_shape(tree, left)},\{low_shape(tree, right)})"
    ConditionalExpression(condition, consequent, alternate) =>
      "cond(\{low_shape(tree, condition)},\{low_shape(tree, consequent)},\{low_shape(tree, alternate)})"
    SequenceExpression(expressions) => {
      let text = StringBuilder()
      text.write_string("seq(")
      for i in 0..<expressions.length() {
        if i > 0 {
          text.write_string(",")
        }
        text.write_string(low_shape(tree, tree.list_at(expressions, i)))
      }
      text.write_string(")")
      text.to_string()
    }
    _ => lhs_shape(tree, id)
  }
}

///|
test "conditional and comma fixed oracle covers association grouping and assignment arms" {
  let cases : Array[(Bytes, String)] = [
    (b"a?b:c;", "cond(a,b,c)"),
    (b"a?b:c?d:e;", "cond(a,b,cond(c,d,e))"),
    (b"a?b?c:d:e;", "cond(a,cond(b,c,d),e)"),
    (b"(a?b:c)?d:e;", "cond(cond(a,b,c),d,e)"),
    (b"a=b?c:d;", "assign(=,a,cond(b,c,d))"),
    (b"a?b=c:d=e;", "cond(a,assign(=,b,c),assign(=,d,e))"),
    (b"a?b+=c:d??=e;", "cond(a,assign(+=,b,c),assign(??=,d,e))"),
    (b"a||b?c:d;", "cond(log(||,a,b),c,d)"),
    (b"a??b?c:d;", "cond(log(??,a,b),c,d)"),
    (b"(a=b)?c:d;", "cond(assign(=,a,b),c,d)"),
    (b"a,b,c;", "seq(a,b,c)"),
    (b"a?b:c,d=e;", "seq(cond(a,b,c),assign(=,d,e))"),
    (b"a,b?c=d:e=f,g;", "seq(a,cond(b,assign(=,c,d),assign(=,e,f)),g)"),
    (b"a?(b,c):d;", "cond(a,seq(b,c),d)"),
    (b"a?b:(c,d);", "cond(a,b,seq(c,d))"),
    (b"(a,b)?c:d;", "cond(seq(a,b),c,d)"),
    (b"(a,b),c;", "seq(seq(a,b),c)"),
    (b"a,(b,c);", "seq(a,seq(b,c))"),
    (b"a in b?c:d instanceof e;", "cond(bin(in,a,b),c,bin(instanceof,d,e))"),
  ]
  for (bytes, expected) in cases {
    for tokens in [false, true] {
      for preserve_parens in [false, true] {
        let result = @parser.parse(
          input(bytes),
          lang=JavaScript,
          tokens~,
          preserve_parens~,
        )
        assert_false(result.has_errors(), msg=expected)
        let root = primary(result)
        assert_eq(low_shape(result.tree, root), expected)
        assert_eq(result.tree.span(root), { start: 0, end: bytes.length() - 1, })
        result.tree.validate()
      }
    }
  }
}

///|
test "variable initializer commas separate declarations while grouped commas remain expressions" {
  let result = @parser.parse(
    input(b"const x=a,y=b?c:d,z=(e,f=g);"),
    lang=JavaScript,
    preserve_parens=false,
  )
  assert_false(result.has_errors())
  let tree = result.tree
  let variables = tree.child_at(tree.root(), 0)
  assert_eq(tree.child_count(variables), 3)
  let expected = ["a", "cond(b,c,d)", "seq(e,assign(=,f,g))"]
  for i in 0..<3 {
    let declaration = tree.child_at(variables, i)
    assert_eq(tree.identifier_role(tree.child_at(declaration, 0)), Binding)
    assert_eq(low_shape(tree, tree.child_at(declaration, 1)), expected[i])
  }
  tree.validate()
}

///|
test "argument array and object roles separate list commas from grouped expressions" {
  let result = @parser.parse(
    input(
      b"f(a,b?c:d,(e,f),g=h,...(i,j));[a,b?c:d,(e,f),g=h];({[(a,b)]:(c,d),x:e?f:g,...(h,i)});",
    ),
    lang=JavaScript,
    preserve_parens=false,
  )
  assert_false(result.has_errors())
  let tree = result.tree
  let call = tree.child_at(tree.child_at(tree.root(), 0), 0)
  guard tree.data(call) is CallExpression(_, arguments, false) else {
    fail("expected call")
  }
  assert_eq(arguments.length(), 5)
  let expected = ["a", "cond(b,c,d)", "seq(e,f)", "assign(=,g,h)"]
  for i in 0..<4 {
    assert_eq(low_shape(tree, tree.list_at(arguments, i)), expected[i])
  }
  guard tree.data(tree.list_at(arguments, 4)) is SpreadElement(spread) else {
    fail("expected spread")
  }
  assert_eq(low_shape(tree, spread), "seq(i,j)")
  let array = tree.child_at(tree.child_at(tree.root(), 1), 0)
  guard tree.data(array) is ArrayExpression(elements) else {
    fail("expected array")
  }
  assert_eq(elements.length(), 4)
  for i in 0..<4 {
    assert_eq(low_shape(tree, tree.list_at(elements, i)), expected[i])
  }
  let object_node = tree.child_at(tree.child_at(tree.root(), 2), 0)
  guard tree.data(object_node) is ObjectExpression(properties) else {
    fail("expected object")
  }
  assert_eq(properties.length(), 3)
  guard tree.data(tree.list_at(properties, 0))
    is ObjectProperty(key, value, Init, false, false, true) else {
    fail("expected computed property")
  }
  assert_eq(low_shape(tree, key), "seq(a,b)")
  assert_eq(low_shape(tree, value), "seq(c,d)")
  tree.validate()
}

///|
test "template substitutions return full expressions and resume raw lexical goals once" {
  let result = @parser.parse(
    input(b"tag`h${a,b=c?d:e}m${f?g=h:i=j}t`;"),
    lang=JavaScript,
    tokens=true,
    preserve_parens=false,
  )
  assert_false(result.has_errors())
  let tree = result.tree
  guard tree.data(primary(result)) is TaggedTemplateExpression(_, literal) else {
    fail("expected tag")
  }
  guard tree.data(literal) is TemplateLiteral(quasis, expressions) else {
    fail("expected template")
  }
  assert_eq(quasis.length(), 3)
  assert_eq(expressions.length(), 2)
  assert_eq(
    low_shape(tree, tree.list_at(expressions, 0)),
    "seq(a,assign(=,b,cond(c,d,e)))",
  )
  assert_eq(
    low_shape(tree, tree.list_at(expressions, 1)),
    "cond(f,assign(=,g,h),assign(=,i,j))",
  )
  assert_eq(
    result.tokens().filter(token => token.kind == TemplateMiddle).length(),
    1,
  )
  assert_eq(
    result.tokens().filter(token => token.kind == TemplateTail).length(),
    1,
  )
  assert_eq(
    result.tokens().filter(token => token.kind == RightBrace).length(),
    0,
  )
  tree.validate()
}

///|
test "conditional spans remain relative to a nonzero UTF8 source view" {
  let bytes = @utf8.encode("junk甲 ? 乙 = 丙 : 丁, 戊 **= 己;tail")
  let result = @parser.parse(
    input(bytes[4:bytes.length() - 4]),
    lang=JavaScript,
    preserve_parens=false,
  )
  assert_false(result.has_errors())
  let tree = result.tree
  guard tree.data(primary(result)) is SequenceExpression(expressions) else {
    fail("expected sequence")
  }
  assert_eq(expressions.length(), 2)
  let first = tree.list_at(expressions, 0)
  guard tree.data(first) is ConditionalExpression(condition, _, _) else {
    fail("expected conditional")
  }
  assert_eq(tree.span(condition), { start: 0, end: 3, })
  assert_eq(tree.span(first), {
    start: 0,
    end: @utf8.encode("甲 ? 乙 = 丙 : 丁").length(),
  })
  assert_eq(tree.raw_text(condition), @utf8.encode("甲")[:])
  for index in 0..<tree.node_count() {
    assert_true(
      tree.source().slice(tree.span(@ast.NodeId::from_index(index).unwrap()))
      is Some(_),
    )
  }
  tree.validate()
}

///|
test "missing conditional arms colon and trailing comma retain bounded valid recovery" {
  for
    bytes in [
      b"a?b;", b"a?:b;", b"a?b:;", b"a?;", b"a?b,c:d;", b"a,b,;", b"f(a?b:,c);",
      b"`${a?b:}`;",
    ] {
    for preserve_parens in [false, true] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        preserve_parens~,
      )
      assert_true(result.has_errors())
      assert_false(result.diagnostics().any(item => item.code == InvalidAst))
      for diagnostic in result.diagnostics() {
        assert_true(result.source().slice(diagnostic.span) is Some(_))
      }
      result.tree.validate()
    }
  }
  let missing_arm = @parser.parse(input(b"a?:b;"), lang=JavaScript)
  assert_eq(missing_arm.diagnostics().length(), 1)
  assert_eq(missing_arm.diagnostics()[0].code, ExpectedExpression)
  assert_eq(missing_arm.diagnostics()[0].span, { start: 2, end: 3, })
}

///|
test "flat comma lists use bounded recursion while right recursive assignment respects depth" {
  let text = StringBuilder()
  for i in 0..<2048 {
    if i > 0 {
      text.write_string(",")
    }
    text.write_string("a")
  }
  text.write_string(";")
  let result = @parser.parse(
    input(@utf8.encode(text.to_string())),
    lang=JavaScript,
    max_depth=8,
  )
  assert_false(result.has_errors())
  assert_eq(result.tree.node_count(), 2051)
  assert_eq(result.tree.child_count(primary(result)), 2048)
  result.tree.validate()
  for unit in ["a=", "a?b:"] {
    let text = StringBuilder()
    for _ in 0..<256 {
      text.write_string(unit)
    }
    text.write_string("c;")
    let limited = @parser.parse(
      input(@utf8.encode(text.to_string())),
      lang=JavaScript,
      max_depth=32,
    )
    assert_eq(limited.tree.node_count(), 1)
    assert_true(
      limited.diagnostics().any(item => item.code == WorkBudgetExceeded),
    )
    assert_false(limited.diagnostics().any(item => item.code == InvalidAst))
  }
}
