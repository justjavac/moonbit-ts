///|
test "typed class header survives source-ordered printing in both modes" {
  let source = @source.SourceText(
    b"export default abstract class Box<T> extends Base<T> implements Shape<T>, lib.Named {} const Other = class<U> extends Box<U> {};",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=TypeScript)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  for compact in [false, true] {
    let bytes = @codegen.print(result.tree, compact~)
    let again = @parser.parse(source.revise(bytes).unwrap(), lang=TypeScript)
    assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
    assert_eq(again.tree.node_count(), result.tree.node_count())
    assert_eq(@codegen.print(again.tree, compact~), bytes)
  }
}
