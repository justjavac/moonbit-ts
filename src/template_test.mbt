///|
test "root template methods preserve TV TRV and source views through the public owner" {
  let source : @ts.SourceText = @ts.SourceText(
    b"`\\uD800`",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let token : @ts.Token = {
    kind: NoSubstitutionTemplate,
    flags: 0U,
    span: { start: 0, end: source.length(), },
  }
  let store : @ts.CookedStore = @ts.CookedStore(source)
  assert_eq(store.template_text(token).unwrap().units(), [0xd800])
  assert_eq(token.template_source(source), b"\\uD800"[:])
  assert_eq(store.template_raw_text(token).length(), 6)
  assert_eq(store.token_count(), 2)
}
