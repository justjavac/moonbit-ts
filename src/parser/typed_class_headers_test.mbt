///|
test "typed class headers retain source order and value heritage" {
  let source = input(
    b"abstract class Box<T extends Item = Item> extends makeBase()<T> implements Readable<T>, pkg.Writable<T> {} const Alias = class<U> extends Box<U> implements Readable<U> {};",
  )
  let result = @parser.parse(source, lang=TypeScript, tokens=true)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  tree.validate()
  let declared = tree.child_at(tree.root(), 0)
  guard tree.data(declared)
    is TypedClassDeclaration(
      Some(name),
      types,
      Some(heritage),
      interfaces,
      body,
    ) else {
    fail("typed class declaration required")
  }
  assert_eq(tree.flags(declared) & @ast.ABSTRACT_CLASS, @ast.ABSTRACT_CLASS)
  assert_eq(tree.raw_text(name), b"Box")
  assert_eq(types.length(), 1)
  assert_eq(interfaces.length(), 2)
  assert_eq(tree.kind(heritage), InstantiationExpression)
  assert_eq(tree.child_at(declared, 2), heritage)
  assert_eq(tree.child_at(declared, 5), body)
  let variables = tree.child_at(tree.root(), 1)
  let expression = tree.child_at(tree.child_at(variables, 0), 1)
  assert_true(
    tree.data(expression) is TypedClassExpression(None, _, Some(_), _, _),
  )
}

///|
test "class header type clauses keep a JS fallback and recover incomplete bases" {
  let source = input(
    b"class Simple extends Base {} const a = abstract; const b = implementsValue;",
  )
  for lang in [@parser.Lang::JavaScript, TypeScript] {
    let result = @parser.parse(source, lang~)
    assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
    assert_eq(
      result.tree.kind(result.tree.child_at(result.tree.root(), 0)),
      ClassDeclaration,
    )
  }
  let source = input(b"class Broken implements {}\nconst tail = 1;")
  let result = @parser.parse(source, lang=TypeScript)
  assert_true(result.has_errors())
  result.tree.validate()
  assert_eq(result.tree.child_count(result.tree.root()), 2)
}
