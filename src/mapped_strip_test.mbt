///|
test "mapped types erase in variable annotations and generic call arguments" {
  let source = @ts.SourceText(
    b"const row: { -readonly [K in keyof Input as 'kept']-?: Input[K] } = { kept: 17 }; const v = read<{ [K in Keys]: Value<K> }>(row);",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let output = result.output.unwrap()
  assert_eq(output.length(), source.length())
  let js = @ts.parse(source.revise(output).unwrap(), lang=JavaScript)
  assert_false(js.has_errors())
  let first = js.tree.child_at(js.tree.child_at(js.tree.root(), 0), 0)
  let obj = js.tree.child_at(first, 1)
  assert_eq(js.source().slice(js.tree.span(obj)).unwrap(), b"{ kept: 17 }")
  let second = js.tree.child_at(js.tree.child_at(js.tree.root(), 1), 0)
  assert_true(
    js.tree.data(js.tree.child_at(second, 1)) is CallExpression(_, _, false),
  )
}
