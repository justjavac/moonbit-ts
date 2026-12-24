///|
test "type-only module flags distinguish whole clauses and per-name modifiers" {
  let text = input(
    b"import type { Shape } from 'type-lib'; import { type, type as alias, type as as Local, type T, type as } from 'mixed'; export type * as Types from 'type-lib'; export { alias, type Local as Shape } from 'mixed';",
  )
  let parsed = @parser.parse(text, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let first = tree.child_at(tree.root(), 0)
  assert_eq(tree.flags(first), @ast.TYPE_ONLY_MODULE)
  assert_eq(tree.flags(tree.child_at(first, 0)), 0U)
  let mixed = tree.child_at(tree.root(), 1)
  assert_eq(tree.flags(mixed), 0U)
  let expected = [
    (b"type", b"type", 0U),
    (b"type", b"alias", 0U),
    (b"as", b"Local", @ast.TYPE_ONLY_MODULE),
    (b"T", b"T", @ast.TYPE_ONLY_MODULE),
    (b"as", b"as", @ast.TYPE_ONLY_MODULE),
  ]
  for i, (origin, binding, flags) in expected {
    let specifier = tree.child_at(mixed, i)
    assert_eq(tree.flags(specifier), flags)
    guard tree.data(specifier) is ImportSpecifier(from, bound) else {
      fail("named import expected")
    }
    assert_eq(tree.raw_text(from), origin)
    assert_eq(tree.raw_text(bound), binding)
  }
  assert_eq(tree.flags(tree.child_at(tree.root(), 2)), @ast.TYPE_ONLY_MODULE)
  let exported = tree.child_at(tree.root(), 3)
  assert_eq(tree.flags(exported), 0U)
  assert_eq(tree.flags(tree.child_at(exported, 0)), 0U)
  let specifier = tree.child_at(exported, 1)
  assert_eq(tree.flags(specifier), @ast.TYPE_ONLY_MODULE)
  assert_eq(text.slice(tree.span(specifier)).unwrap(), b"type Local as Shape")
}

///|
test "contextual type and named imports retain their JavaScript grammar" {
  let source = input(b"import type from 'pkg'; export { type as as };")
  for lang in [@parser.Lang::JavaScript, @parser.Lang::TypeScript] {
    let parsed = @parser.parse(source, lang~)
    assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
    let tree = parsed.tree
    tree.validate()
    for i in 0..<2 {
      let declaration = tree.child_at(tree.root(), i)
      assert_eq(tree.flags(declaration), 0U)
      assert_eq(tree.flags(tree.child_at(declaration, 0)), 0U)
    }
  }
  let type_only = input(
    b"import type * as Types from 'pkg'; export type { Types };",
  )
  for goal in [@parser.SourceType::Script, Module, CommonJs] {
    let parsed = @parser.parse(type_only, source_type=goal, lang=TypeScript)
    assert_eq(parsed.has_errors(), goal != Module)
    parsed.tree.validate()
  }
}

///|
test "malformed type-only lists recover to the next declaration" {
  for
    text in [
      b"import type { Bad as , Next } from 'pkg';\nconst tail = 1;", b"export type { Bad as , Next } from 'pkg';\nconst tail = 1;",
    ] {
    let parsed = @parser.parse(input(text), lang=TypeScript)
    assert_true(parsed.has_errors())
    assert_false(parsed.diagnostics().any(issue => issue.code == InvalidAst))
    let tree = parsed.tree
    tree.validate()
    assert_eq(tree.child_count(tree.root()), 2)
    assert_eq(
      tree.kind(tree.child_at(tree.root(), 1)),
      @ast.NodeKind::VariableStatement,
    )
  }
}
