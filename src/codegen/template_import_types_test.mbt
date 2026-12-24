///|
test "template and import types round trip without changing JS template printing" {
  let source = @source.SourceText(
    b"let x: `prefix${{ [K in Keys]: import('p').T<K> }}`; let y: typeof import('p', { with: { mode: get() } }).Value; const z = `prefix${fn()}`;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let first = @parser.parse(source, lang=TypeScript)
  assert_false(first.has_errors(), msg="\{Repr(first.diagnostics())}")
  for compact in [false, true] {
    let printed = @codegen.print(
      first.tree,
      comments=first.comments(),
      compact~,
    )
    let second = @parser.parse(source.revise(printed).unwrap(), lang=TypeScript)
    second.tree.validate()
    assert_false(second.has_errors(), msg="\{Repr(second.diagnostics())}")
    assert_eq(second.tree.node_count(), first.tree.node_count())
    assert_eq(@codegen.print(second.tree, compact~), printed)
  }
}
