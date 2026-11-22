///|
/// Fixed ECMA assignment positions, independent of generated adapters.
fn assignment_cases() -> Array[(String, @ast.Operator)] {
  [
    ("=", Assign),
    ("+=", AddAssign),
    ("-=", SubtractAssign),
    ("*=", MultiplyAssign),
    ("/=", DivideAssign),
    ("%=", ModuloAssign),
    ("**=", ExponentAssign),
    ("|=", BitwiseOrAssign),
    ("^=", BitwiseXorAssign),
    ("&=", BitwiseAndAssign),
    ("<<=", ShiftLeftAssign),
    (">>=", ShiftRightAssign),
    (">>>=", ShiftUnsignedAssign),
    ("||=", LogicalOrAssign),
    ("&&=", LogicalAndAssign),
    ("??=", NullishAssign),
  ]
}

///|
fn assignment_operator(
  tree : @ast.Tree,
  id : @ast.NodeId,
) -> @ast.Operator raise {
  guard tree.data(id) is AssignmentExpression(_, _, operator) else {
    fail("expected assignment projection")
  }
  operator
}

///|
test "all 16 assignment positions retain operator roles spans and source order" {
  for (spelling, operator) in assignment_cases() {
    let bytes = @utf8.encode("a \{spelling} b;")
    let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
    assert_false(result.has_errors(), msg=spelling)
    let tree = result.tree
    let node = primary(result)
    assert_eq(assignment_operator(tree, node), operator)
    assert_eq(tree.span(node), { start: 0, end: bytes.length() - 1, })
    assert_leaf(tree, tree.child_at(node, 0), b"a")
    assert_leaf(tree, tree.child_at(node, 1), b"b")
    assert_eq(tree.child_count(node), 2)
    assert_eq(result.tokens().length(), 5)
    tree.validate()
  }
}

///|
test "256 assignment pairs associate right in both table and parenthesis modes" {
  let mut checked = 0
  for (first, first_operator) in assignment_cases() {
    for (second, second_operator) in assignment_cases() {
      for tokens in [false, true] {
        for preserve_parens in [false, true] {
          let result = @parser.parse(
            input(@utf8.encode("a \{first} b \{second} c;")),
            lang=JavaScript,
            tokens~,
            preserve_parens~,
          )
          assert_false(result.has_errors())
          let tree = result.tree
          let root = primary(result)
          assert_eq(assignment_operator(tree, root), first_operator)
          assert_leaf(tree, tree.child_at(root, 0), b"a")
          let right = tree.child_at(root, 1)
          assert_eq(assignment_operator(tree, right), second_operator)
          assert_leaf(tree, tree.child_at(right, 0), b"b")
          assert_leaf(tree, tree.child_at(right, 1), b"c")
          assert_eq(tree.node_count(), 7)
          tree.validate()
          checked += 1
        }
      }
    }
  }
  assert_eq(checked, 1024)
}

///|
test "all assignments bind below binary logical and conditional productions" {
  let mut checked = 0
  for (assignment, assignment_op) in assignment_cases() {
    for (binary, binary_op, _) in binary_cases() {
      let result = @parser.parse(
        input(@utf8.encode("a \{assignment} b \{binary} c;")),
        lang=JavaScript,
      )
      assert_false(result.has_errors())
      let root = primary(result)
      assert_eq(assignment_operator(result.tree, root), assignment_op)
      let right = result.tree.child_at(root, 1)
      assert_eq(node_operator(result.tree, right), binary_op)
      result.tree.validate()
      let invalid = @parser.parse(
        input(@utf8.encode("a \{binary} b \{assignment} c;")),
        lang=JavaScript,
      )
      assert_true(
        invalid.diagnostics().any(item => item.code == InvalidAssignmentTarget),
      )
      invalid.tree.validate()
      checked += 1
    }
    let result = @parser.parse(
      input(@utf8.encode("a \{assignment} b ? c : d;")),
      lang=JavaScript,
    )
    assert_false(result.has_errors())
    assert_eq(assignment_operator(result.tree, primary(result)), assignment_op)
    assert_eq(
      result.tree.kind(result.tree.child_at(primary(result), 1)),
      ConditionalExpression,
    )
  }
  assert_eq(checked, 400)
}

///|
test "simple targets distinguish grouped members optional extents and nonreferences" {
  let source_types : Array[@parser.SourceType] = [Script, Module]
  let valid = [
    "a", "(a)", "((a))", "obj.x", "obj[k]", "f().x", "new C().x", "(obj?.x).y", "(obj?.x)[k]",
    "obj.#x", "(obj.#x)", "eval.x", "参量",
  ]
  let invalid = [
    "a?.x", "(a?.x)", "a?.x.y", "(a?.x)?.y", "f()", "new C()", "new C", "this", "1",
    "(a+b)", "(a?b:c)", "(a,b)", "(a=b)", "tag``", "import.meta",
  ]
  let mut checked = 0
  for (operator, _) in assignment_cases() {
    for preserve_parens in [false, true] {
      for source_type in source_types {
        for target in valid {
          let result = @parser.parse(
            input(@utf8.encode("\{target} \{operator} value;")),
            lang=JavaScript,
            source_type~,
            preserve_parens~,
          )
          assert_false(result.has_errors(), msg=target)
          result.tree.validate()
          checked += 1
        }
        for target in invalid {
          let result = @parser.parse(
            input(@utf8.encode("\{target} \{operator} value;")),
            lang=JavaScript,
            source_type~,
            preserve_parens~,
          )
          assert_true(result.has_errors(), msg=target)
          assert_true(
            result
            .diagnostics()
            .any(item => item.code == InvalidAssignmentTarget),
            msg=target,
          )
          assert_false(
            result.diagnostics().any(item => item.code == InvalidAst),
          )
          result.tree.validate()
          checked += 1
        }
      }
    }
  }
  assert_eq(checked, 1792)
}

///|
test "strict eval arguments restrictions apply to every assignment and escaped target" {
  let source_types : Array[@parser.SourceType] = [Script, CommonJs, Module]
  let targets = [
    "eval", "arguments", "(eval)", "((arguments))", "e\\u0076al", "arg\\u0075ments",
  ]
  let mut checked = 0
  for (operator, _) in assignment_cases() {
    for target in targets {
      for preserve_parens in [false, true] {
        for source_type in source_types {
          let result = @parser.parse(
            input(@utf8.encode("\{target} \{operator} value;")),
            lang=JavaScript,
            source_type~,
            preserve_parens~,
          )
          assert_eq(result.has_errors(), source_type == Module)
          if source_type == Module {
            assert_eq(result.diagnostics().length(), 1)
            assert_eq(result.diagnostics()[0].code, InvalidAssignmentTarget)
            assert_eq(result.diagnostics()[0].span, {
              start: 0,
              end: @utf8.encode(target).length(),
            })
          }
          result.tree.validate()
          checked += 1
        }
      }
    }
  }
  assert_eq(checked, 576)
}

///|
test "array and object expressions cannot become compound assignment patterns" {
  for (spelling, operator) in assignment_cases() {
    if operator == Assign {
      continue
    }
    for target in ["[a]", "({a})", "([a,b])"] {
      let result = @parser.parse(
        input(@utf8.encode("\{target} \{spelling} value;")),
        lang=JavaScript,
      )
      assert_true(
        result.diagnostics().any(item => item.code == InvalidAssignmentTarget),
      )
      result.tree.validate()
    }
  }
}
