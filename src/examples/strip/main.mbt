///|
fn main raise {
  let source = @ts.SourceText(
    b"const answer: number = 42;",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let erased = @ts.strip_types(source, lang=TypeScript, source_type=Module)
  guard erased.output is Some(bytes) else {
    fail("Cannot erase the example: \{Repr(erased.diagnostics())}")
  }
  assert_eq(erased.lang, @ts.Lang::JavaScript)
  assert_eq(bytes, b"const answer         = 42;")
  println(@utf8.decode(bytes))
}
