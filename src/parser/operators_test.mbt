///|
/// Independent ECMA operator ordering; this table does not read generated metadata.
fn binary_cases() -> Array[(String, @ast.Operator, Int32)] {
  [
    ("+", Add, 12),
    ("-", Subtract, 12),
    ("*", Multiply, 13),
    ("/", Divide, 13),
    ("%", Modulo, 13),
    ("**", Exponent, 14),
    ("==", Equal, 9),
    ("!=", NotEqual, 9),
    ("===", StrictEqual, 9),
    ("!==", StrictNotEqual, 9),
    ("<", LessThan, 10),
    ("<=", LessThanOrEqual, 10),
    (">", GreaterThan, 10),
    (">=", GreaterThanOrEqual, 10),
    ("|", BitwiseOr, 6),
    ("^", BitwiseXor, 7),
    ("&", BitwiseAnd, 8),
    ("<<", ShiftLeft, 11),
    (">>", ShiftRight, 11),
    (">>>", ShiftUnsigned, 11),
    ("in", In, 10),
    ("instanceof", Instanceof, 10),
    ("&&", LogicalAnd, 5),
    ("||", LogicalOr, 4),
    ("??", Nullish, 4),
  ]
}

///|
fn node_operator(tree : @ast.Tree, id : @ast.NodeId) -> @ast.Operator raise {
  match tree.data(id) {
    BinaryExpression(_, _, operator) | LogicalExpression(_, _, operator) =>
      operator
    _ => fail("expected infix operator node")
  }
}

///|
fn assert_leaf(
  tree : @ast.Tree,
  id : @ast.NodeId,
  text : BytesView,
) -> Unit raise {
  assert_eq(tree.kind(id), Identifier)
  assert_eq(tree.raw_text(id), text)
  assert_eq(tree.identifier_role(id), Reference)
}

///|
test "all 25 binary/logical positions produce typed metadata and byte spans" {
  for (spelling, operator, _) in binary_cases() {
    let bytes = @utf8.encode("a \{spelling} b;")
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_false(result.has_errors())
    let tree = result.tree
    let node = primary(result)
    assert_eq(node_operator(tree, node), operator)
    assert_eq(
      tree.kind(node),
      if operator is (LogicalAnd | LogicalOr | Nullish) {
        LogicalExpression
      } else {
        BinaryExpression
      },
    )
    assert_eq(tree.span(node), { start: 0, end: bytes.length() - 1, })
    assert_leaf(tree, tree.child_at(node, 0), b"a")
    assert_leaf(tree, tree.child_at(node, 1), b"b")
    tree.validate()
  }
}

///|
test "625 ordered infix pairs obey independent precedence and exponent association" {
  let cases = binary_cases()
  let mut valid = 0
  let mut rejected = 0
  for (first, first_op, first_precedence) in cases {
    for (second, second_op, second_precedence) in cases {
      let mixed = (first_op == Nullish && second_op is (LogicalAnd | LogicalOr)) ||
        (second_op == Nullish && first_op is (LogicalAnd | LogicalOr))
      for preserve_parens in [false, true] {
        let result = @parser.parse(
          input(@utf8.encode("a \{first} b \{second} c;")),
          lang=JavaScript,
          preserve_parens~,
        )
        result.tree.validate()
        if mixed {
          assert_true(
            result.diagnostics().any(item => item.code == InvalidNullishMix),
          )
          rejected += 1
          continue
        }
        assert_false(result.has_errors())
        let tree = result.tree
        let root = primary(result)
        let bind_right = first_precedence < second_precedence ||
          (first_precedence == second_precedence && first_op == Exponent)
        if bind_right {
          assert_eq(node_operator(tree, root), first_op)
          assert_leaf(tree, tree.child_at(root, 0), b"a")
          let nested = tree.child_at(root, 1)
          assert_eq(node_operator(tree, nested), second_op)
          assert_leaf(tree, tree.child_at(nested, 0), b"b")
          assert_leaf(tree, tree.child_at(nested, 1), b"c")
        } else {
          assert_eq(node_operator(tree, root), second_op)
          assert_leaf(tree, tree.child_at(root, 1), b"c")
          let nested = tree.child_at(root, 0)
          assert_eq(node_operator(tree, nested), first_op)
          assert_leaf(tree, tree.child_at(nested, 0), b"a")
          assert_leaf(tree, tree.child_at(nested, 1), b"b")
        }
        assert_eq(tree.node_count(), 7)
        valid += 1
      }
    }
  }
  assert_eq(valid, 1242)
  assert_eq(rejected, 8)
}

///|
test "unary and update positions preserve prefix postfix spans and roles" {
  let unary : Array[(String, @ast.Operator)] = [
    ("+a;", Positive),
    ("-a;", Negate),
    ("!a;", LogicalNot),
    ("~a;", BitwiseNot),
    ("typeof a;", Typeof),
    ("void a;", Void),
    ("delete a;", Delete),
  ]
  for (text, expected) in unary {
    let result = @parser.parse(
      input(@utf8.encode(text)),
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(result.has_errors())
    let node = primary(result)
    guard result.tree.data(node) is UnaryExpression(argument, operator) else {
      fail("expected unary")
    }
    assert_eq(operator, expected)
    assert_leaf(result.tree, argument, b"a")
    assert_eq(result.tree.span(node), { start: 0, end: text.length() - 1, })
    result.tree.validate()
  }
  for
    (text, expected, prefix) in [
      ("++a;", @ast.Operator::Increment, true),
      ("--a;", Decrement, true),
      ("a++;", Increment, false),
      ("a--;", Decrement, false),
    ] {
    let result = @parser.parse(input(@utf8.encode(text)), lang=JavaScript)
    assert_false(result.has_errors())
    guard result.tree.data(primary(result))
      is UpdateExpression(argument, operator, actual_prefix) else {
      fail("expected update")
    }
    assert_eq(operator, expected)
    assert_eq(actual_prefix, prefix)
    assert_leaf(result.tree, argument, b"a")
    result.tree.validate()
  }
}

///|
test "ungrouped unary left of power is rejected independently of parenthesis retention" {
  for preserve_parens in [false, true] {
    for
      text in [
        "-a**b;", "+a**b;", "!a**b;", "~a**b;", "typeof a**b;", "void a**b;", "delete a**b;",
        "+(a)**b;",
      ] {
      let result = @parser.parse(
        input(@utf8.encode(text)),
        lang=JavaScript,
        source_type=Script,
        preserve_parens~,
      )
      assert_true(
        result.diagnostics().any(item => item.code == InvalidExponentiation),
      )
      assert_false(result.diagnostics().any(item => item.code == InvalidAst))
      result.tree.validate()
    }
    for
      text in [
        "(-a)**b;", "(+a)**(-b);", "a**-b;", "-(a**b);", "++a**b;", "a++**b;", "a**++b;",
        "a**b**c;",
      ] {
      let result = @parser.parse(
        input(@utf8.encode(text)),
        lang=JavaScript,
        preserve_parens~,
      )
      assert_false(result.has_errors())
      result.tree.validate()
    }
  }
}

///|
test "nullish mixing is delimited by grouping rather than stored parentheses" {
  for preserve_parens in [false, true] {
    for text in ["a??b||c;", "a||b??c;", "a??b&&c;", "a&&b??c;", "a??b||c&&d;"] {
      let result = @parser.parse(
        input(@utf8.encode(text)),
        lang=JavaScript,
        preserve_parens~,
      )
      assert_true(
        result.diagnostics().any(item => item.code == InvalidNullishMix),
      )
      result.tree.validate()
    }
    for
      text in [
        "(a??b)||c;", "a??(b||c);", "(a&&b)??c;", "a&&(b??c);", "a??b??c;", "a||b&&c;",
      ] {
      let result = @parser.parse(
        input(@utf8.encode(text)),
        lang=JavaScript,
        preserve_parens~,
      )
      assert_false(result.has_errors())
      result.tree.validate()
    }
  }
}

///|
test "update line restrictions and strict target/delete obligations are local" {
  let separated = @parser.parse(input(b"a\n++b;a\r\n--c;"), lang=JavaScript)
  assert_false(separated.has_errors())
  assert_eq(separated.tree.child_count(separated.tree.root()), 4)
  for bytes in [b"++\na;", b"(a)++;", b"++(a);", b"a/*plain*/++;"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_false(result.has_errors())
    result.tree.validate()
  }
  for
    bytes in [
      b"++1;", b"(a+b)++;", b"a()++;", b"++a++;", b"++(-a);", b"eval++;", b"--arguments;",
      b"++\\u0065val;",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Module,
    )
    assert_true(
      result.diagnostics().any(item => item.code == InvalidAssignmentTarget),
    )
    assert_false(result.diagnostics().any(item => item.code == InvalidAst))
    result.tree.validate()
  }
  for bytes in [b"delete a;", b"delete (a);", b"delete ((a));"] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Module,
      preserve_parens=false,
    )
    assert_true(result.diagnostics().any(item => item.code == InvalidDelete))
    result.tree.validate()
  }
  for
    bytes in [
      b"delete this;", b"delete null;", b"delete (a+b);", b"delete f();",
    ] {
    assert_false(
      @parser.parse(input(bytes), lang=JavaScript, source_type=Module).has_errors(),
    )
  }
  for bytes in [b"eval++;", b"++arguments;", b"++\\u0065val;", b"delete a;"] {
    assert_false(
      @parser.parse(input(bytes), lang=JavaScript, source_type=Script).has_errors(),
    )
  }
}

///|
test "escaped word operators remain invalid and missing operands recover structurally" {
  for
    bytes in [
      b"typ\\u0065of a;", b"v\\u006fid a;", b"d\\u0065lete a;", b"a i\\u006e b;",
      b"a instanc\\u0065of b;",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_true(
      result.diagnostics().any(item => item.code == InvalidEscapedOperator),
    )
    result.tree.validate()
  }
  for bytes in [b"+;", b"a**;", b"a&&;", b"++;", b"~)", b"a>>;let next=1;"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(result.has_errors())
    assert_false(result.diagnostics().any(item => item.code == InvalidAst))
    result.tree.validate()
  }
  let source = input(@utf8.encode([ for _ in 0..<512 => "+" ].join("") + "a;"))
  let limited = @parser.parse(source, lang=JavaScript, max_depth=16)
  assert_true(
    limited.diagnostics().any(item => item.code == WorkBudgetExceeded),
  )
  assert_eq(limited.tree.node_count(), 1)
  limited.tree.validate()
}
