///|
test "methods and parameter properties print their TypeScript syntax" {
  let source = @source.SourceText(
    b"class Box<T> { constructor(public readonly x: T) {} get item(): T { return this.x; } run(x: number): number; run<U>(x: U): U { return x; } }",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  for compact in [false, true] {
    let bytes = @codegen.print(parsed.tree, compact~)
    let again = @parser.parse(source.revise(bytes).unwrap(), lang=TypeScript)
    assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
    again.tree.validate()
    assert_eq(@codegen.print(again.tree, compact~), bytes)
  }
}
