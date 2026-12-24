///|
test "class field annotations, modifiers and index signatures round trip" {
  let source = @source.SourceText(
    b"abstract class C { static readonly count: number = 1; public name?: string; declare x: boolean; abstract y: unknown; [key: string]: unknown; #z!: number; }",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=TypeScript)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  for compact in [false, true] {
    let out = @codegen.print(result.tree, compact~)
    let again = @parser.parse(source.revise(out).unwrap(), lang=TypeScript)
    assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
    assert_eq(@codegen.print(again.tree, compact~), out)
  }
}
