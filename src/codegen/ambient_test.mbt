///|
test "ambient declarations and overload signatures print in source order" {
  let original = @source.SourceText(
    b"declare const n: number; declare function init(): void; export function f(x: number): number; export function f(x: number) { return x; }",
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

///|
test "declaration-file printer retains exported ambient variables" {
  let original = @source.SourceText(
    b"export const n: number; export function get(): number;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(original, lang=TypeScript, declaration_file=true)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let printed = @codegen.print(parsed.tree)
  let again = @parser.parse(
    original.revise(printed).unwrap(),
    lang=TypeScript,
    declaration_file=true,
  )
  assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
  assert_eq(@codegen.print(again.tree), printed)
}
