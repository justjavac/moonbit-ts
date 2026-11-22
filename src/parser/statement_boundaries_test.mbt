///|
test "unterminated blocks include skipped trailing trivia through the EOF boundary" {
  for bytes in [b"{a;  ", b"{ /* tail */  ", b"{{a; /* tail */  "] {
    for tokens in [false, true] {
      let result = @parser.parse(input(bytes), lang=JavaScript, tokens~)
      assert_true(result.has_errors())
      let tree = result.tree
      let outer = tree.child_at(tree.root(), 0)
      assert_eq(tree.kind(outer), Block)
      assert_eq(tree.span(outer), { start: 0, end: bytes.length(), })
      for index in 0..<tree.node_count() {
        let id = @ast.NodeId::from_index(index).unwrap()
        if tree.kind(id) == Block {
          assert_eq(tree.span(id).end, bytes.length())
        }
      }
      for diagnostic in result.diagnostics() {
        assert_eq(diagnostic.code, ExpectedToken)
        assert_eq(diagnostic.span, {
          start: bytes.length(),
          end: bytes.length(),
        })
        assert_eq(
          diagnostic.parameters(),
          [@diagnostics.Parameter::Text("'}'")][:],
        )
      }
      tree.validate()
    }
  }
}

///|
test "unmatched root braces consume one recovery node and retain following statements" {
  let result = @parser.parse(input(b"}a;}b;"), lang=JavaScript, tokens=true)
  let tree = result.tree
  assert_eq(result.diagnostics().length(), 2)
  assert_eq(tree.child_count(tree.root()), 4)
  for (index, start) in [(0, 0), (2, 3)] {
    let error = tree.child_at(tree.root(), index)
    assert_eq(tree.kind(error), ErrorNode)
    assert_eq(tree.flags(error), @ast.RECOVERED)
    assert_eq(tree.span(error), { start, end: start + 1, })
    let diagnostic = result.diagnostics()[index / 2]
    assert_eq(diagnostic.code, UnexpectedToken)
    assert_eq(diagnostic.span, tree.span(error))
  }
  for (index, raw) in [(1, b"a"), (3, b"b")] {
    let statement = tree.child_at(tree.root(), index)
    guard tree.data(statement) is ExpressionStatement(expression) else {
      fail("following statement was lost")
    }
    assert_eq(tree.raw_text(expression), raw[:])
  }
  assert_eq(result.tokens().last().unwrap().kind, Eof)
  tree.validate()
}

///|
test "ASI completes only after expression continuation and never creates an empty statement" {
  let cases : Array[(Bytes, Int32, @ast.NodeKind)] = [
    (b"a\n(b)", 1, CallExpression),
    (b"a\n[b]", 1, MemberExpression),
    (b"a\n+b", 1, BinaryExpression),
    (b"a\n/r/g", 1, BinaryExpression),
    (b"a\n++b", 2, UpdateExpression),
    (b"1\n--b", 2, UpdateExpression),
    (b"a\nb", 2, Identifier),
    (b"a/*\n*/b", 2, Identifier),
    (b"a// line\nb", 2, Identifier),
  ]
  let source_types : Array[@parser.SourceType] = [Script, Module, CommonJs]
  for (bytes, count, final_kind) in cases {
    for source_type in source_types {
      for preserve_parens in [false, true] {
        let result = @parser.parse(
          input(bytes),
          lang=JavaScript,
          source_type~,
          preserve_parens~,
          tokens=true,
        )
        assert_false(result.has_errors())
        let tree = result.tree
        assert_eq(tree.child_count(tree.root()), count)
        let final_statement = tree.child_at(tree.root(), count - 1)
        guard tree.data(final_statement) is ExpressionStatement(expression) else {
          fail("ASI manufactured a non-expression statement")
        }
        assert_eq(tree.kind(expression), final_kind)
        for index in 0..<tree.node_count() {
          let id = @ast.NodeId::from_index(index).unwrap()
          assert_false(tree.kind(id) == EmptyStatement)
        }
        tree.validate()
      }
    }
  }
}

///|
test "explicit semicolon extends spans while brace EOF and newline insertions preserve source boundaries" {
  for
    (bytes, first_end, second_start) in [
      (b"a; b", 2, 3),
      (b"a\nb", 1, 2),
      (b"a\r\nb", 1, 3),
      (b"a/*\n*/b", 1, 6),
      (b"a//x\nb", 1, 5),
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    let tree = result.tree
    assert_eq(tree.span(tree.root()), { start: 0, end: bytes.length(), })
    assert_eq(tree.child_count(tree.root()), 2)
    assert_eq(tree.span(tree.child_at(tree.root(), 0)), {
      start: 0,
      end: first_end,
    })
    assert_eq(tree.span(tree.child_at(tree.root(), 1)), {
      start: second_start,
      end: bytes.length(),
    })
    tree.validate()
  }
  for (bytes, expected_end) in [(b"{a}", 2), (b"{a;}", 3)] {
    let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    let tree = result.tree
    let block = tree.child_at(tree.root(), 0)
    assert_eq(tree.span(block), { start: 0, end: bytes.length(), })
    assert_eq(tree.span(tree.child_at(block, 0)), {
      start: 1,
      end: expected_end,
    })
    tree.validate()
  }
}

///|
test "same-line missing semicolon retains the next statement and explicit empty statements stay distinct" {
  let result = @parser.parse(input(b"a b;"), lang=JavaScript)
  assert_eq(result.diagnostics().length(), 1)
  assert_eq(result.diagnostics()[0].code, ExpectedToken)
  assert_eq(result.diagnostics()[0].span, { start: 2, end: 3, })
  assert_eq(result.tree.child_count(result.tree.root()), 2)
  result.tree.validate()
  let empty = @parser.parse(input(b";\n;"), lang=JavaScript)
  assert_false(empty.has_errors())
  assert_eq(empty.tree.child_count(empty.tree.root()), 2)
  for index in 0..<2 {
    let statement = empty.tree.child_at(empty.tree.root(), index)
    assert_eq(empty.tree.kind(statement), EmptyStatement)
    assert_eq(empty.tree.span(statement), {
      start: index * 2,
      end: index * 2 + 1,
    })
  }
  let trivia = @parser.parse(
    input(b" //x\n /*y*/ "),
    lang=JavaScript,
    tokens=true,
  )
  assert_false(trivia.has_errors())
  assert_eq(trivia.tree.child_count(trivia.tree.root()), 0)
  assert_eq(trivia.comments().length(), 2)
  assert_eq(trivia.tokens().length(), 1)
}
