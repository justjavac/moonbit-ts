///|
test "TS alias and interface printer keeps generic declaration and export forms" {
  let source = @source.SourceText(
    b"export type Name<T extends Model = Model> = T['name']; export interface Box<T> extends pkg.Base<T>, Iterable<T> { get(): T; readonly label?: string } export default interface Result extends Box<Model> {}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  parsed.tree.validate()
  for compact in [false, true] {
    let printed = @codegen.print(parsed.tree, compact~)
    let again = @parser.parse(source.revise(printed).unwrap(), lang=TypeScript)
    assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
    again.tree.validate()
    assert_eq(again.tree.node_count(), parsed.tree.node_count())
    assert_eq(@codegen.print(again.tree, compact~), printed)
  }
}
