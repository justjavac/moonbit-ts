///|
test "template types interleave byte-backed quasis with nested type substitutions" {
  let source = input(
    @utf8.encode(
      "let x: `prefix${A extends B ? X : Y}${`Ω${K}`}tail`; let y: `raw\\n`;",
    ),
  )
  let parsed = @parser.parse(source, lang=TypeScript, tokens=true)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let x = tree.child_at(tree.child_at(tree.child_at(tree.root(), 0), 0), 1)
  guard tree.data(x) is TemplateLiteralType(quasis, types) else {
    fail("template type required")
  }
  assert_eq(quasis.length(), 3)
  assert_eq(types.length(), 2)
  assert_eq(tree.child_count(x), 5)
  assert_eq(tree.raw_text(tree.child_at(x, 0)), b"prefix")
  assert_eq(tree.kind(tree.child_at(x, 1)), ConditionalType)
  let inner = tree.child_at(x, 3)
  assert_eq(tree.kind(inner), TemplateLiteralType)
  assert_eq(tree.raw_text(tree.child_at(inner, 0)), @utf8.encode("Ω"))
  assert_eq(tree.raw_text(tree.child_at(x, 4)), b"tail")
  let y = tree.child_at(tree.child_at(tree.child_at(tree.root(), 1), 0), 1)
  assert_eq(tree.raw_text(tree.child_at(y, 0)), b"raw\\n")
  let tokens = parsed.tokens()
  for i in 1..<tokens.length() {
    assert_true(tokens[i - 1].span.end <= tokens[i].span.start)
  }
}

///|
test "import types retain source ordered attributes, qualifier and arguments" {
  let source = input(
    b"let x: typeof import('p', { assert: { count: two(), name: 'p' } }).Ns.Item<T>; let y: import('p', {with: {}})<>;",
  )
  let parsed = @parser.parse(source, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let x = tree.child_at(tree.child_at(tree.child_at(tree.root(), 0), 0), 1)
  guard tree.data(x)
    is ImportType(
      argument,
      LegacyAssert(attributes),
      Some(qualifier),
      arguments,
    ) else {
    fail("import type with attributes required")
  }
  assert_eq(
    tree.flags(x),
    @ast.TYPEOF_IMPORT_TYPE | @ast.TYPE_ARGUMENTS_PRESENT,
  )
  assert_eq(tree.child_count(x), 5)
  assert_eq(tree.child_at(x, 0), argument)
  let entry = tree.child_at(x, 1)
  assert_eq(entry, tree.list_at(attributes, 0))
  guard tree.data(entry) is ImportTypeAttribute(key, value) else {
    fail("attribute required")
  }
  assert_eq(tree.raw_text(key), b"count")
  assert_eq(tree.kind(value), CallExpression)
  assert_eq(tree.child_at(x, 3), qualifier)
  assert_eq(tree.child_at(x, 4), tree.list_at(arguments, 0))
  let y = tree.child_at(tree.child_at(tree.child_at(tree.root(), 1), 0), 1)
  guard tree.data(y) is ImportType(_, Present(attributes), None, arguments) else {
    fail("empty attribute list lost")
  }
  assert_eq(attributes.length(), 0)
  assert_eq(arguments.length(), 0)
  assert_eq(tree.flags(y), @ast.TYPE_ARGUMENTS_PRESENT)
}

///|
test "invalid template substitutions and import arguments leave the next statement" {
  let cases : Array[(Bytes, @ast.NodeKind)] = [
    (b"let x: `head${}tail`; let end: number;", TemplateLiteralType),
    (b"let x: import().A; let end: number;", ImportType),
  ]
  for (bytes, kind) in cases {
    let parsed = @parser.parse(input(bytes), lang=TypeScript)
    assert_eq(
      parsed.diagnostics().length(),
      1,
      msg="\{Repr(parsed.diagnostics())}",
    )
    let tree = parsed.tree
    tree.validate()
    let annotation = tree.child_at(
      tree.child_at(tree.child_at(tree.root(), 0), 0),
      1,
    )
    assert_eq(tree.kind(annotation), kind)
    assert_true((tree.flags(annotation) & @ast.RECOVERED) != 0U)
    let declaration = tree.child_at(tree.child_at(tree.root(), 1), 0)
    assert_eq(tree.raw_text(tree.child_at(declaration, 0)), b"end")
  }
}
