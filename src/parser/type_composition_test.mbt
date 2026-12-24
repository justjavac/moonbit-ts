///|
test "TS composition preserves type precedence and explicit type parentheses" {
  let parsed = @parser.parse(
    input(b"let x: | keyof A[] | (B | C)[] & readonly D[][];"),
    lang=TypeScript,
    preserve_parens=false,
  )
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let declaration = tree.child_at(tree.child_at(tree.root(), 0), 0)
  let union = tree.child_at(declaration, 1)
  assert_eq(tree.kind(union), UnionType)
  assert_eq(tree.child_count(union), 2)
  let left = tree.child_at(union, 0)
  let right = tree.child_at(union, 1)
  assert_true(tree.data(left) is TypeOperator(_, Keyof))
  assert_eq(tree.kind(tree.child_at(left, 0)), ArrayType)
  assert_eq(tree.kind(right), IntersectionType)
  let array = tree.child_at(right, 0)
  assert_eq(tree.kind(array), ArrayType)
  assert_eq(tree.kind(tree.child_at(array, 0)), ParenthesizedType)
  assert_true(tree.data(tree.child_at(right, 1)) is TypeOperator(_, Readonly))
  assert_eq(
    tree.source().slice(tree.span(union)).unwrap(),
    b"| keyof A[] | (B | C)[] & readonly D[][]",
  )
}

///|
test "TS missing union constituent leaves the statement boundary available" {
  let parsed = @parser.parse(
    input(b"let first: A | ;\nlet next: number;"),
    lang=TypeScript,
  )
  let tree = parsed.tree
  tree.validate()
  assert_eq(parsed.diagnostics().length(), 1)
  assert_eq(parsed.diagnostics()[0].span, { start: 15, end: 16, })
  let declaration = tree.child_at(tree.child_at(tree.root(), 0), 0)
  let union = tree.child_at(declaration, 1)
  assert_eq(tree.kind(union), UnionType)
  let missing = tree.child_at(union, 1)
  assert_eq(tree.kind(missing), ErrorNode)
  assert_eq(tree.span(missing), { start: 14, end: 14, })
  assert_eq(tree.child_count(tree.root()), 2)
}
