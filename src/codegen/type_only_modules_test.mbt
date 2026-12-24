///|
test "type-only imports and exports round trip with names, comments, and attributes" {
  let original = @source.SourceText(
    b"import type { /* keep */ Label as Key } from 'types'; import type {} from 'empty'; import type * as Types from 'types'; import { type as word, type as as Name, type Other } from 'pkg' with { mode: 'eager' }; export type * as Shape from 'types'; export { type Name as Label, word };",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(original, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  for compact in [false, true] {
    let printed = @codegen.print(
      parsed.tree,
      comments=parsed.comments(),
      compact~,
    )
    let again = @parser.parse(
      original.revise(printed).unwrap(),
      lang=TypeScript,
    )
    assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
    @exprcheck.verify_round_trip(parsed, again)
    assert_eq(
      @codegen.print(again.tree, comments=again.comments(), compact~),
      printed,
    )
  }
}
