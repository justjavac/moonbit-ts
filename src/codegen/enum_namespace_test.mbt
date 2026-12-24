///|
test "enum and namespace printing preserves contextual spellings and round trips" {
  let original = @source.SourceText(
    b"export const enum E { A, ['value'] = A + 1 } namespace N.Deep { export interface T {} export function value() { return E.A; } } declare module 'pkg' { export const value: number; } declare module 'empty'; declare global { interface Window {} }",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(original, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  for compact in [false, true] {
    let printed = @codegen.print(parsed.tree, compact~)
    let again = @parser.parse(
      original.revise(printed).unwrap(),
      lang=TypeScript,
    )
    assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
    again.tree.validate()
    assert_eq(@codegen.print(again.tree, compact~), printed)
    assert_eq(again.tree.node_count(), parsed.tree.node_count())
  }
}
