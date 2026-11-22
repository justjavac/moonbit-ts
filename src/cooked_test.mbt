///|
test "root facade loads cooked UTF-16 methods from the public lexer owner" {
  let source : @ts.SourceText = @ts.SourceText(
    b"const x='\\uD800';",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let result = @ts.parse(source, lang=JavaScript, tokens=true)
  assert_false(result.has_errors())
  let store : @ts.CookedStore = @ts.CookedStore(source)
  let text : @ts.CookedText = store.string_text(result.tokens()[3])
  assert_eq(text.units(), [0xd800])
  assert_eq(text.length(), 1)
  assert_eq(store.value_count(), 1)
  try store.string_text(result.tokens()[0]) catch {
    @ts.LiteralError::InvalidToken => ()
    _ => fail("unexpected root literal error")
  } noraise {
    _ => fail("a keyword was accepted as a cooked string")
  }
}
