///|
test "TypeScript module assignments retain binding, target, and export wrapper" {
  let text = input(
    b"import Loader = require('pkg'); export import type Item = Model.Types.Item; export = Loader;",
  )
  let result = @parser.parse(text, lang=TypeScript)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  tree.validate()
  let imported = tree.child_at(tree.root(), 0)
  guard tree.data(imported) is ImportEqualsDeclaration(binding, target) &&
    tree.data(target) is ExternalModuleReference(source) else {
    fail("expected a require reference")
  }
  assert_eq(tree.raw_text(binding), b"Loader")
  assert_eq(tree.identifier_role(binding), @ast.IdentifierRole::Binding)
  assert_eq(tree.raw_text(source), b"'pkg'")
  assert_eq(text.slice(tree.span(target)).unwrap(), b"require('pkg')")
  let wrapped = tree.child_at(tree.child_at(tree.root(), 1), 0)
  guard tree.data(wrapped) is ImportEqualsDeclaration(name, qualified) else {
    fail("expected an exported import alias")
  }
  assert_eq(tree.raw_text(name), b"Item")
  assert_eq(text.slice(tree.span(qualified)).unwrap(), b"Model.Types.Item")
  assert_eq(tree.flags(wrapped), @ast.TYPE_ONLY_MODULE)
  guard tree.data(tree.child_at(tree.root(), 2))
    is ExportEqualsDeclaration(value) else {
    fail("expected an export assignment")
  }
  assert_eq(tree.raw_text(value), b"Loader")
}

///|
test "module assignments are distinct from ordinary imports and obey source goals" {
  let text = input(b"import Other = require('pkg'); export = Other;")
  for goal in [@parser.SourceType::Module, CommonJs, Script] {
    let parsed = @parser.parse(text, source_type=goal, lang=TypeScript)
    assert_eq(parsed.has_errors(), goal == Script)
    parsed.tree.validate()
  }
  assert_true(@parser.parse(text, lang=JavaScript).has_errors())
  let common = @parser.parse(
    input(b"import 'pkg'; export {};"),
    source_type=CommonJs,
    lang=TypeScript,
  )
  assert_true(common.has_errors())
  let nested = @parser.parse(
    input(b"{ import A = B; export = A; }"),
    source_type=CommonJs,
    lang=TypeScript,
  )
  assert_true(nested.has_errors())
  let internal_module = @parser.parse(
    input(b"namespace M { import A = require('x'); export = A; }"),
    lang=TypeScript,
  )
  assert_true(internal_module.has_errors())
  internal_module.tree.validate()
}

///|
test "module assignment recovery preserves the next statement" {
  for
    bytes in [
      b"import A = ;\nconst tail = 1;", b"export = ;\nconst tail = 1;", b"export =\nconst tail = 1;",
      b"import A = require('x';\nconst tail = 1;",
    ] {
    let parsed = @parser.parse(input(bytes), lang=TypeScript)
    let tree = parsed.tree
    tree.validate()
    assert_true(parsed.has_errors())
    assert_false(parsed.diagnostics().any(issue => issue.code == InvalidAst))
    assert_eq(tree.child_count(tree.root()), 2)
    assert_eq(
      tree.kind(tree.child_at(tree.root(), 1)),
      @ast.NodeKind::VariableStatement,
    )
  }
}
