///|
test "TS alias and extended interface retain range, roles and source-ordered children" {
  let source = input(
    @utf8.encode(
      "// 😀\r\ntype Résultat<T extends keyof Models = keyof Models> = Models[T];\r\ninterface Ω<T> extends model.Base<T>, Iterable<T> { readonly key?: string; read(): T; }",
    ),
  )
  let parsed = @parser.parse(source, lang=TypeScript, tokens=true)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let alias_node = tree.child_at(tree.root(), 0)
  guard tree.data(alias_node) is TypeAliasDeclaration(name, types, value) else {
    fail("type alias required")
  }
  assert_eq(tree.identifier_role(name), Binding)
  assert_eq(tree.raw_text(name), @utf8.encode("Résultat"))
  assert_eq(tree.span(alias_node).start, 9)
  assert_eq(tree.child_count(alias_node), 3)
  assert_eq(tree.child_at(alias_node, 0), name)
  assert_eq(tree.child_at(alias_node, 1), tree.list_at(types, 0))
  assert_eq(tree.child_at(alias_node, 2), value)
  assert_eq(tree.kind(value), IndexedAccessType)
  let interface = tree.child_at(tree.root(), 1)
  guard tree.data(interface) is InterfaceDeclaration(name, types, bases, body) else {
    fail("extended interface required")
  }
  assert_eq(tree.identifier_role(name), Binding)
  assert_eq(tree.raw_text(name), @utf8.encode("Ω"))
  assert_eq(tree.child_count(interface), 5)
  assert_eq(tree.child_at(interface, 1), tree.list_at(types, 0))
  assert_eq(tree.child_at(interface, 2), tree.list_at(bases, 0))
  assert_eq(tree.child_at(interface, 3), tree.list_at(bases, 1))
  assert_eq(tree.child_at(interface, 4), body)
  assert_eq(
    source.slice(tree.span(tree.child_at(interface, 2))).unwrap(),
    b"model.Base<T>",
  )
  assert_eq(
    source.slice(tree.span(tree.child_at(interface, 3))).unwrap(),
    b"Iterable<T>",
  )
  assert_eq(tree.kind(tree.child_at(body, 0)), PropertySignature)
  assert_eq(tree.kind(tree.child_at(body, 1)), MethodSignature)
}

///|
test "TS contextual declaration prefixes and module export wrappers retain their roles" {
  let source = input(
    b"export type T = number; export interface S {} export default interface I extends S {}",
  )
  let result = @parser.parse(source, lang=TypeScript)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  tree.validate()
  let alias_node = tree.child_at(tree.root(), 0)
  let interface = tree.child_at(tree.root(), 1)
  let default = tree.child_at(tree.root(), 2)
  assert_eq(tree.kind(alias_node), ExportNamedDeclaration)
  assert_eq(tree.kind(tree.child_at(alias_node, 0)), TypeAliasDeclaration)
  assert_eq(tree.kind(interface), ExportNamedDeclaration)
  assert_eq(tree.kind(tree.child_at(interface, 0)), InterfaceDeclaration)
  assert_eq(tree.kind(default), ExportDefaultDeclaration)
  assert_eq(tree.kind(tree.child_at(default, 0)), InterfaceDeclaration)
  assert_true(
    @parser.parse(source, lang=TypeScript, source_type=Script).has_errors(),
  )
  assert_true(@parser.parse(source, lang=JavaScript).has_errors())
  let names = input(
    b"type\nvalue; interfac\\u0065 = value; type: { break type; }",
  )
  let result = @parser.parse(names, lang=TypeScript, source_type=Script)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  assert_eq(result.tree.child_count(result.tree.root()), 4)
  let misplaced = @parser.parse(
    input(b"if (true) type T = number;"),
    lang=TypeScript,
  )
  assert_true(misplaced.has_errors())
}

///|
test "TS declaration recovery keeps owning ranges and the following variable" {
  for
    (bytes, expected) in [
      (
        b"type Broken = ;\nlet tail: number;",
        @ast.NodeKind::TypeAliasDeclaration,
      ),
      (
        b"interface Broken { name: string\nlet tail: number;",
        InterfaceDeclaration,
      ),
      (b"interface Broken extends \nlet tail: number;", InterfaceDeclaration),
    ] {
    let result = @parser.parse(input(bytes), lang=TypeScript)
    assert_true(result.has_errors())
    let tree = result.tree
    tree.validate()
    assert_eq(tree.child_count(tree.root()), 2)
    let first = tree.child_at(tree.root(), 0)
    assert_eq(tree.kind(first), expected)
    assert_true((tree.flags(first) & @ast.RECOVERED) != 0U)
    assert_eq(tree.kind(tree.child_at(tree.root(), 1)), VariableStatement)
  }
}
