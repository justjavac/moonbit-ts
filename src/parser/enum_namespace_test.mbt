///|
test "enum nodes preserve source order, computed keys, and initializer expressions" {
  let src = input(
    b"export const enum Status { Ready, Done = Ready + 1, ['ok'] = 2 }",
  )
  let parsed = @parser.parse(src, lang=TypeScript, tokens=true)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let summary = tree.child_at(tree.child_at(tree.root(), 0), 0)
  guard tree.data(summary) is EnumDeclaration(name, members) else {
    fail("expected a const enum")
  }
  assert_eq(tree.raw_text(name), b"Status")
  assert_eq(tree.identifier_role(name), @ast.IdentifierRole::Binding)
  assert_eq(tree.flags(summary), @ast.CONST_ENUM)
  assert_eq(members.length(), 3)
  assert_eq(tree.child_at(summary, 0), name)
  let done = tree.child_at(summary, 2)
  assert_eq(done, tree.list_at(members, 1))
  guard tree.data(done) is EnumMember(key, Some(value)) else {
    fail("expected an initialized enum member")
  }
  assert_eq(tree.raw_text(key), b"Done")
  assert_eq(tree.identifier_role(key), @ast.IdentifierRole::Name)
  assert_eq(tree.kind(value), @ast.NodeKind::BinaryExpression)
  let computed = tree.child_at(summary, 3)
  assert_eq(tree.flags(computed), @ast.COMPUTED_ENUM_MEMBER)
  assert_eq(tree.raw_text(tree.child_at(computed, 0)), b"'ok'")
  assert_eq(tree.raw_text(tree.child_at(computed, 1)), b"2")
}

///|
test "dotted ambient names and global augmentations have their own body nodes" {
  let src = input(
    b"declare namespace API.Errors { export function fail(): never; const version: string; } declare module 'pkg'; declare global { interface Window {} }",
  )
  let parsed = @parser.parse(src, lang=TypeScript, source_type=Script)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let declaration = tree.child_at(tree.child_at(tree.root(), 0), 0)
  guard tree.data(declaration)
    is NamespaceDeclaration(NamespaceKeyword, root, Some(segment)) &&
    tree.data(segment) is NamespaceDeclaration(DottedSegment, leaf, Some(body)) &&
    tree.data(body) is NamespaceBody(items) else {
    fail("expected a dotted namespace with declarations")
  }
  assert_eq(tree.raw_text(root), b"API")
  assert_eq(tree.raw_text(leaf), b"Errors")
  assert_eq(tree.identifier_role(leaf), @ast.IdentifierRole::Name)
  assert_eq(items.length(), 2)
  assert_eq(
    tree.kind(tree.list_at(items, 0)),
    @ast.NodeKind::ExportNamedDeclaration,
  )
  assert_eq(tree.kind(tree.list_at(items, 1)), @ast.NodeKind::VariableStatement)
  let quoted = tree.child_at(tree.child_at(tree.root(), 1), 0)
  guard tree.data(quoted) is NamespaceDeclaration(ModuleKeyword, name, None) else {
    fail("expected a quoted ambient declaration without a body")
  }
  assert_eq(tree.raw_text(name), b"'pkg'")
  let global = tree.child_at(tree.child_at(tree.root(), 2), 0)
  guard tree.data(global)
    is NamespaceDeclaration(GlobalAugmentation, name, Some(body)) else {
    fail("expected a global augmentation")
  }
  assert_eq(tree.raw_text(name), b"global")
  assert_eq(tree.child_count(body), 1)
}

///|
test "enum recovery retains the next member and following statement" {
  let src = input(b"enum Bad { First = , Next }\nconst tail = 1;")
  let parsed = @parser.parse(src, lang=TypeScript)
  let tree = parsed.tree
  tree.validate()
  assert_eq(parsed.diagnostics().length(), 1)
  let issue = parsed.diagnostics()[0]
  assert_eq(issue.code, @diagnostics.Code::ExpectedExpression)
  assert_eq(src.slice(issue.span).unwrap(), b",")
  let declaration = tree.child_at(tree.root(), 0)
  assert_eq(tree.child_count(declaration), 3)
  assert_eq(
    tree.raw_text(tree.child_at(tree.child_at(declaration, 2), 0)),
    b"Next",
  )
  assert_eq(
    tree.kind(tree.child_at(tree.root(), 1)),
    @ast.NodeKind::VariableStatement,
  )
}

///|
test "namespace bodies confine local exports and restore runtime grammar" {
  let src = input(
    b"const namespace = 1, module = 2, global = 3; namespace N { export function f() { return 1; } } return namespace + module + global;",
  )
  for lang in [@parser.Lang::TypeScript, @parser.Lang::JavaScript] {
    let parsed = @parser.parse(src, lang~, source_type=CommonJs)
    parsed.tree.validate()
    assert_eq(
      parsed.has_errors(),
      lang == JavaScript,
      msg="\{Repr(parsed.diagnostics())}",
    )
  }
  for
    bytes in [
      b"namespace N { return 1; }", b"namespace N { { export const value = 1; } }",
      b"namespace N { import { value } from 'pkg'; }", b"module 'pkg' {}",
    ] {
    let parsed = @parser.parse(
      input(bytes),
      lang=TypeScript,
      source_type=CommonJs,
    )
    assert_true(parsed.has_errors(), msg="\{Repr(bytes)}")
    assert_false(parsed.diagnostics().any(issue => issue.code == InvalidAst))
    parsed.tree.validate()
  }
}

///|
test "dotted and braced namespaces stop at the parser depth limit" {
  for
    bytes in [
      b"namespace A.B.C.D.E {}", b"namespace A { namespace B { namespace C { namespace D {} } } }",
    ] {
    let parsed = @parser.parse(input(bytes), lang=TypeScript, max_depth=3)
    assert_true(parsed.has_errors())
    parsed.tree.validate()
    assert_false(parsed.diagnostics().any(issue => issue.code == InvalidAst))
  }
}
