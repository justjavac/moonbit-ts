///|
test "root JSX text and name methods use the public lexer owner" {
  let source : @ts.SourceText = @ts.SourceText(
    b"&amp;",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let token : @ts.Token = {
    kind: JsxText,
    flags: 0U,
    span: { start: 0, end: source.length(), },
  }
  let store : @ts.CookedStore = @ts.CookedStore(source)
  assert_eq(store.jsx_text(token).units(), [38])
  let source = @ts.SourceText(
    b"my-name",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let token : @ts.Token = {
    kind: JsxIdentifier,
    flags: 0U,
    span: { start: 0, end: source.length(), },
  }
  assert_eq(token.jsx_name(source), b"my-name"[:])
}
