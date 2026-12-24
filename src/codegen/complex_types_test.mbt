///|
test "indexed access, conditionals and infer print to a stable type tree" {
  let source = @source.SourceText(
    b"let x: (T extends infer U extends V ? A : B)[keyof X][]; let y: infer U extends V ? U : never;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  for compact in [false, true] {
    let printed = @codegen.print(
      parsed.tree,
      comments=parsed.comments(),
      compact~,
    )
    let again = @parser.parse(source.revise(printed).unwrap(), lang=TypeScript)
    assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
    again.tree.validate()
    assert_eq(again.tree.node_count(), parsed.tree.node_count())
    assert_eq(@codegen.print(again.tree, compact~), printed)
  }
}
