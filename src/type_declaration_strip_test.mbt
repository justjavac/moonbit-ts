///|
test "type aliases and exported interfaces erase fully without touching runtime bytes" {
  let input = strip_input(
    b"export type Item = number;\r\nexport default interface Hidden {}\r\nconst n: Item = 42;",
  )
  let output = @ts.strip_types(input, lang=TypeScript)
  assert_eq(
    output.diagnostics().length(),
    0,
    msg="\{Repr(output.diagnostics())}",
  )
  assert_eq(
    output.output.unwrap(),
    b"                          \r\n                                  \r\nconst n       = 42;",
  )
  assert_eq(output.source_type, @ts.SourceType::Module)
}

///|
test "type declaration removal protects statement and directive boundaries" {
  let input = strip_input(
    b"function f() { 'first'; type T = string; 'use strict'; return this; }\nconst tag = f\ninterface Marker {}\ntype Alias = Marker\n(f)();",
  )
  let output = @ts.strip_types(input, lang=TypeScript, source_type=Script)
  assert_eq(
    output.diagnostics().length(),
    0,
    msg="\{Repr(output.diagnostics())}",
  )
  let bytes = output.output.unwrap()
  let parsed = @ts.parse(
    strip_input(bytes),
    lang=JavaScript,
    source_type=Script,
  )
  assert_false(parsed.has_errors())
  let tree = parsed.tree
  assert_eq(tree.child_count(tree.root()), 3)
  let function = tree.child_at(tree.root(), 0)
  guard tree.data(function) is FunctionDeclaration(_, _, _, _, body) else {
    fail("function required")
  }
  assert_eq(tree.flags(tree.child_at(body, 0)) & @ts.DIRECTIVE, @ts.DIRECTIVE)
  assert_eq(tree.flags(tree.child_at(body, 1)) & @ts.DIRECTIVE, 0U)
  assert_eq(
    @ts.strip_types(strip_input(bytes), lang=JavaScript, source_type=Script).output.unwrap(),
    bytes,
  )
}

///|
test "type declaration removal does not patch strings in ordinary blocks" {
  let input = strip_input(
    b"{ type T = string; 'use strict'; }\nconst n: T = 0;",
  )
  let output = @ts.strip_types(input, lang=TypeScript, source_type=Script)
  assert_eq(output.diagnostics().length(), 0)
  assert_eq(output.output.unwrap().length(), input.length())
}
