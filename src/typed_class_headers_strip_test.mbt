///|
test "typed class header erasure retains the same evaluated heritage and name" {
  let source = strip_input(
    b"export abstract class Box<T> extends factory()<T> implements Shape<T> { static x = init(); }",
  )
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let output = result.output.unwrap()
  assert_eq(output.length(), source.length())
  let js = @ts.parse(strip_input(output), lang=JavaScript)
  assert_false(js.has_errors())
  let tree = js.tree
  let declaration = tree.child_at(tree.child_at(tree.root(), 0), 0)
  guard tree.data(declaration)
    is ClassDeclaration(Some(name), Some(heritage), _) else {
    fail("runtime class declaration required")
  }
  assert_eq(tree.raw_text(name), b"Box")
  assert_eq(tree.kind(heritage), CallExpression)
}
