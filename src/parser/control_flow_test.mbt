///|
test "ordinary if while do and all nonawait for statement families are accepted" {
  let bytes = b"if(a)b;else c;while(a)b;do b;while(a);for(;;);for(let i=0;i<n;i++);for(var x in obj);for(const y of values);"
  let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
  assert_false(result.has_errors())
  assert_eq(result.tree.child_count(result.tree.root()), 7)
  result.tree.validate()
}

///|
test "if else binds nearest if while do and for fields follow source order" {
  let result = @parser.parse(
    input(
      b"if(a)if(b)c;else d;else e;while(a)b;do c;while(d);for(i=0;i<n;i++);",
    ),
    lang=JavaScript,
  )
  assert_false(result.has_errors())
  let tree = result.tree
  guard tree.data(tree.child_at(tree.root(), 0))
    is IfStatement(condition, consequent, Some(alternate)) else {
    fail("expected outer if")
  }
  assert_eq(tree.raw_text(condition), b"a"[:])
  guard tree.data(consequent) is IfStatement(inner, _, Some(inner_alternate)) else {
    fail("else did not bind nearest if")
  }
  assert_eq(tree.raw_text(inner), b"b"[:])
  assert_eq(tree.raw_text(tree.child_at(inner_alternate, 0)), b"d"[:])
  assert_eq(tree.raw_text(tree.child_at(alternate, 0)), b"e"[:])
  guard tree.data(tree.child_at(tree.root(), 1))
    is WhileStatement(predicate, body) else {
    fail("expected while")
  }
  assert_eq(tree.raw_text(predicate), b"a"[:])
  assert_eq(tree.raw_text(tree.child_at(body, 0)), b"b"[:])
  guard tree.data(tree.child_at(tree.root(), 2))
    is DoWhileStatement(body, predicate) else {
    fail("expected do while")
  }
  assert_eq(tree.raw_text(tree.child_at(body, 0)), b"c"[:])
  assert_eq(tree.raw_text(predicate), b"d"[:])
  guard tree.data(tree.child_at(tree.root(), 3))
    is ForStatement(Some(initializer), Some(predicate), Some(update), body) else {
    fail("expected all for clauses")
  }
  assert_true(tree.data(initializer) is AssignmentExpression(_, _, Assign))
  assert_true(tree.data(predicate) is BinaryExpression(_, _, LessThan))
  assert_true(tree.data(update) is UpdateExpression(_, Increment, false))
  assert_eq(tree.kind(body), EmptyStatement)
  tree.validate()
}

///|
test "for declaration validation enforces count initializer and current source goal" {
  let goals : Array[@parser.SourceType] = [Script, CommonJs, Module]
  for source_type in goals {
    for
      bytes in [
        b"for(var x,y in obj);", b"for(let x=0 in obj);", b"for(const x=0 of obj);",
        b"for(var x=0 of obj);", b"for(const x;;);", b"for(x=0 in obj);", b"for(x,y of obj);",
        b"for(a?.x in obj);", b"for(f() of obj);", b"for(x of a,b);",
      ] {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_true(result.has_errors())
      assert_false(
        result.diagnostics().any(diagnostic => diagnostic.code == InvalidAst),
      )
      result.tree.validate()
    }
    let legacy = @parser.parse(
      input(b"for(var x=0 in obj);"),
      lang=JavaScript,
      source_type~,
    )
    assert_eq(legacy.has_errors(), source_type == Module)
    if source_type == Module {
      assert_eq(legacy.diagnostics()[0].code, InvalidForHead)
    }
    legacy.tree.validate()
  }
}

///|
test "for In permission and Of lookahead retain grouping and escaped names" {
  let legal = [
    b"for(var x=a?b in c:d;;);", b"for(var x=(a in b);;);", b"for(x in a,b);", b"for(x of (a,b));",
    b"for((let).x of obj);", b"for(l\\u0065t.x of obj);", b"for((async) of obj);",
    b"for(a\\u0073ync of obj);", b"for(let in obj);", b"for(let of of obj);", b"for((a?.b).c of obj);",
  ]
  for bytes in legal {
    for preserve_parens in [false, true] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        source_type=Script,
        preserve_parens~,
        tokens=true,
      )
      assert_false(result.has_errors())
      result.tree.validate()
    }
  }
  for
    bytes in [
      b"for(let.x of obj);", b"for(async of obj);", b"for(x o\\u0066 obj);", b"for(x \\u0069n obj);",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_true(result.has_errors())
    result.tree.validate()
  }
}

///|
test "single control bodies reject declarations and do while permits same-line insertion" {
  for bytes in [b"if(a)let x=0;", b"while(a)const x=0;", b"for(;;)let x=0;"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(result.has_errors())
    result.tree.validate()
  }
  for
    bytes in [
      b"if(a){let x=0;}", b"while(a)var x;", b"for(;;){const x=0;}", b"do{}while(a)b;",
      b"do;while(a)/* same */b;",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_false(result.has_errors())
    result.tree.validate()
  }
  let result = @parser.parse(input(b"do{}while(a)b;"), lang=JavaScript)
  assert_eq(result.tree.child_count(result.tree.root()), 2)
  assert_eq(result.tree.span(result.tree.child_at(result.tree.root(), 0)), {
    start: 0,
    end: 12,
  })
}

///|
test "missing control bodies preserve else and closing brace for their owners" {
  for bytes in [b"if(a)else b;", b"{while(a)}", b"{for(;;)}", b"do while(a);"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_eq(result.diagnostics().length(), 1)
    assert_eq(result.diagnostics()[0].code, ExpectedToken)
    result.tree.validate()
  }
  let result = @parser.parse(input(b"if(a)else b;"), lang=JavaScript)
  guard result.tree.data(result.tree.child_at(result.tree.root(), 0))
    is IfStatement(_, missing, Some(alternate)) else {
    fail("else clause was lost")
  }
  assert_eq(result.tree.kind(missing), ErrorNode)
  assert_eq(result.tree.span(missing), { start: 5, end: 5, })
  assert_eq(result.tree.raw_text(result.tree.child_at(alternate, 0)), b"b"[:])
}

///|
test "nested control grammar is depth bounded and for-await remains deferred" {
  let source = StringBuilder()
  for _ in 0..<256 {
    source.write_string("if(a)")
  }
  source.write_string("b;")
  let result = @parser.parse(
    input(@utf8.encode(source.to_string())),
    lang=JavaScript,
    max_depth=64,
  )
  assert_eq(result.tree.node_count(), 1)
  assert_true(
    result
    .diagnostics()
    .any(diagnostic => diagnostic.code == WorkBudgetExceeded),
  )
  result.tree.validate()
  let pending = @parser.parse(input(b"for await(x of y);"), lang=JavaScript)
  assert_true(pending.has_errors())
  assert_true(
    pending
    .diagnostics()
    .any(diagnostic => diagnostic.code == UnsupportedSyntax),
  )
  assert_true(
    pending.tree.data(pending.tree.child_at(pending.tree.root(), 0))
    is ForOfStatement(_, _, _, true),
  )
  pending.tree.validate()
}

///|
test "empty for allocates only body loop and Program within exact node and token budgets" {
  let source = input(b"for(;;);")
  let complete = @parser.parse(
    source,
    lang=JavaScript,
    max_nodes=3,
    max_work=source.length() + 6,
  )
  assert_false(complete.has_errors())
  assert_eq(complete.tree.node_count(), 3)
  assert_eq(complete.tree.extras_count(), 5)
  for
    (nodes, work, expected) in [
      (2, source.length() + 6, @diagnostics.Code::NodeBudgetExceeded),
      (3, source.length() + 5, WorkBudgetExceeded),
    ] {
    let result = @parser.parse(
      source,
      lang=JavaScript,
      max_nodes=nodes,
      max_work=work,
    )
    assert_eq(result.tree.node_count(), 1)
    assert_eq(result.diagnostics().length(), 1)
    assert_eq(result.diagnostics()[0].code, expected)
    result.tree.validate()
  }
}

///|
test "for headers preserve grouped In expressions and simple member targets" {
  let result = @parser.parse(
    input(b"for(var x=(a in b);x;x--);for((obj.x) of values);"),
    lang=JavaScript,
  )
  assert_false(result.has_errors())
  assert_eq(result.tree.child_count(result.tree.root()), 2)
  result.tree.validate()
}
