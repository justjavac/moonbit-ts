///|
test "type template and import attributes erase while dynamic imports and JS templates remain" {
  let source = @ts.SourceText(
    b"const n: typeof import('p', {with: {value: ignored()}}).Name = `kept${1}`; const pair: `a${number}` = 'a1'; const p = import('runtime');",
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
  let tree = js.tree
  let first = tree.child_at(tree.child_at(tree.root(), 0), 0)
  assert_eq(tree.kind(tree.child_at(first, 1)), TemplateLiteral)
  let last = tree.child_at(tree.child_at(tree.root(), 2), 0)
  assert_eq(tree.kind(tree.child_at(last, 1)), ImportExpression)
}
