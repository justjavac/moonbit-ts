///|
fn complex_type_text(
  tree : @ast.Tree,
  id : @ast.NodeId,
) -> BytesView raise @ast.AstError {
  tree.source().slice(tree.span(id)).unwrap()
}

///|
test "indexed access chains with arrays and stops before a newline bracket" {
  let source = input(
    @utf8.encode(
      "// 😀\nlet v: Ω['key'][number][]; let w: T\n['value'].map(fn);",
    ),
  )
  let parsed = @parser.parse(source, lang=TypeScript, tokens=true)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  assert_eq(tree.child_count(tree.root()), 3)
  let declaration = tree.child_at(tree.child_at(tree.root(), 0), 0)
  let annotation = tree.child_at(declaration, 1)
  guard tree.data(annotation) is ArrayType(indexed) &&
    tree.data(indexed) is IndexedAccessType(base, number) &&
    tree.data(base) is IndexedAccessType(reference, key) else {
    fail("missing indexed access chain")
  }
  assert_eq(
    complex_type_text(tree, annotation),
    @utf8.encode("Ω['key'][number][]"),
  )
  assert_eq(complex_type_text(tree, reference), @utf8.encode("Ω"))
  assert_eq(complex_type_text(tree, key), b"'key'")
  assert_true(tree.data(number) is KeywordType(Number))
  let second = tree.child_at(tree.child_at(tree.root(), 1), 0)
  assert_eq(complex_type_text(tree, tree.child_at(second, 1)), b"T")
  assert_true(
    tree.data(tree.child_at(tree.root(), 2)) is ExpressionStatement(_),
  )
}

///|
test "conditional types nest after extends, index access and union binding" {
  let parsed = @parser.parse(
    input(
      b"let x: T extends A | B ? K : Y extends C ? D : E; let y: (T extends U ? X : Y)[K] & Z;",
    ),
    lang=TypeScript,
  )
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let x = tree.child_at(tree.child_at(tree.root(), 0), 0)
  let conditional = tree.child_at(x, 1)
  guard tree.data(conditional)
    is ConditionalType(check, constraint, consequent, alternate) else {
    fail("missing conditional type")
  }
  assert_eq(tree.child_count(conditional), 4)
  for i, child in [check, constraint, consequent, alternate] {
    assert_eq(tree.child_at(conditional, i), child)
  }
  assert_eq(tree.kind(constraint), UnionType)
  assert_eq(complex_type_text(tree, alternate), b"Y extends C ? D : E")
  assert_eq(tree.kind(alternate), ConditionalType)
  let y = tree.child_at(tree.child_at(tree.root(), 1), 0)
  let indexed = tree.child_at(tree.child_at(y, 1), 0)
  guard tree.data(indexed) is IndexedAccessType(base, _) &&
    tree.data(base) is ParenthesizedType(inner) else {
    fail("missing parenthesized conditional index base")
  }
  assert_eq(tree.kind(inner), ConditionalType)
}

///|
test "infer rewind gives extends to the outer conditional only in the allowed context" {
  let source = input(
    b"let x: infer U extends V ? U : never; let y: T extends infer U extends V ? U : never; let z: Box<infer U extends V>;",
  )
  let parsed = @parser.parse(source, lang=TypeScript, tokens=true)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let x = tree.child_at(tree.child_at(tree.root(), 0), 0)
  let y = tree.child_at(tree.child_at(tree.root(), 1), 0)
  guard tree.data(tree.child_at(x, 1)) is ConditionalType(first, _, _, _) &&
    tree.data(tree.child_at(y, 1)) is ConditionalType(_, second, _, _) &&
    tree.data(first) is InferType(first_parameter) &&
    tree.data(second) is InferType(second_parameter) else {
    fail("missing infer nodes")
  }
  assert_true(tree.data(first_parameter) is TypeParameter(_, None, None))
  guard tree.data(second_parameter) is TypeParameter(_, Some(constraint), None) else {
    fail("missing inference constraint")
  }
  assert_eq(complex_type_text(tree, constraint), b"V")
  assert_eq(complex_type_text(tree, first), b"infer U")
  assert_eq(complex_type_text(tree, second), b"infer U extends V")
  let tokens = parsed.tokens()
  for i in 1..<tokens.length() {
    assert_true(tokens[i - 1].span.end <= tokens[i].span.start)
  }
  let pending = [tree.root()]
  let mut reachable = 0
  while pending.pop() is Some(id) {
    reachable += 1
    for i in 0..<tree.child_count(id) {
      pending.push(tree.child_at(id, i))
    }
  }
  assert_eq(reachable, tree.node_count())
}

///|
test "conditional payload and speculative inference obey native budgets" {
  let payload = @parser.parse(
    input(b"let value: A extends B ? C : D;"),
    lang=TypeScript,
    max_extras=3,
  )
  assert_eq(payload.diagnostics()[0].code, NodeBudgetExceeded)
  payload.tree.validate()
  let text = StringBuilder()
  text.write_string("let value: infer U extends ")
  for _ in 0..<20 {
    text.write_char('(')
  }
  text.write_char('V')
  for _ in 0..<20 {
    text.write_char(')')
  }
  text.write_string(" ? U : never;")
  let nesting = @parser.parse(
    input(@utf8.encode(text.to_string())),
    lang=TypeScript,
    tokens=true,
    max_depth=8,
  )
  assert_eq(nesting.diagnostics()[0].code, WorkBudgetExceeded)
  nesting.tree.validate()
}

///|
test "broken index or conditional types preserve the following declaration" {
  let cases : Array[(Bytes, @ast.NodeKind)] = [
    (b"let x: T[; let tail: number;", ArrayType),
    (b"let x: T[K; let tail: number;", IndexedAccessType),
    (b"let x: T extends U ? A; let tail: number;", ConditionalType),
  ]
  for (bytes, kind) in cases {
    let parsed = @parser.parse(input(bytes), lang=TypeScript)
    let tree = parsed.tree
    tree.validate()
    assert_eq(
      parsed.diagnostics().length(),
      1,
      msg="\{Repr(parsed.diagnostics())}",
    )
    assert_eq(tree.child_count(tree.root()), 2)
    let declaration = tree.child_at(tree.child_at(tree.root(), 0), 0)
    let original = tree.child_at(declaration, 1)
    assert_eq(tree.kind(original), kind)
    assert_true((tree.flags(original) & @ast.RECOVERED) != 0U)
    assert_eq(
      parsed.source().slice(parsed.diagnostics()[0].span).unwrap(),
      b";",
    )
    let next = tree.child_at(tree.child_at(tree.root(), 1), 0)
    assert_eq(tree.raw_text(tree.child_at(next, 0)), b"tail")
  }
}
