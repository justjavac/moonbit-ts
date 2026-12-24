///|
test "type erasure drops conditional branches and inference types without touching runtime expressions" {
  let source = @ts.SourceText(
    b"const x: T[K] = value as Box<T> extends Promise<infer U extends V> ? A : B; const y = get<Obj[Key]>(x);",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let output = @ts.strip_types(source, lang=TypeScript)
  assert_eq(
    output.diagnostics().length(),
    0,
    msg="\{Repr(output.diagnostics())}",
  )
  let bytes = output.output.unwrap()
  assert_eq(bytes.length(), source.length())
  let js = @ts.parse(source.revise(bytes).unwrap(), lang=JavaScript)
  assert_false(js.has_errors())
  let root = js.tree.root()
  assert_eq(js.tree.child_count(root), 2)
  let declaration = js.tree.child_at(js.tree.child_at(root, 0), 0)
  let value = js.tree.child_at(declaration, 1)
  assert_eq(js.tree.raw_text(value), b"value")
  let declaration = js.tree.child_at(js.tree.child_at(root, 1), 0)
  assert_true(
    js.tree.data(js.tree.child_at(declaration, 1))
    is CallExpression(_, _, false),
  )
}
