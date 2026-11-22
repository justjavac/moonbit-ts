///|
test "facade-owned method lookup and immutable result tables" {
  let source = @ts.SourceText(b"x", file_id=@ts.FileId::from_index(0).unwrap())
  let builder = @ts.Builder(source)
  let id = builder.identifier({ start: 0, end: 1, })
  let root = builder.program(builder.list([id]), { start: 0, end: 1, })
  let tree : @ts.Tree = builder.finish(root)
  let diagnostics : Array[@ts.Diagnostic] = [
    @ts.Diagnostic(@ts.Code::ExpectedExpression, { start: 0, end: 1, }),
  ]
  let result : @ts.ParseResult = @ts.ParseResult::from_tree(
    tree,
    lang=JavaScript,
    diagnostics~,
  )
  diagnostics.clear()
  assert_true(result.has_errors())
  assert_eq(result.diagnostics().length(), 1)
  assert_eq(result.tokens().length(), 0)
  assert_eq(result.comments().length(), 0)
  assert_eq(result.source().length(), 1)
  tree.validate()
  assert_eq(tree.kind(id), Identifier)
}

///|
test "facade source decoding and line map keep public method owners" {
  let source = @ts.SourceText(
    b"\xf0\x9f\x98\x80\nX",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  @ts.validate_utf8(source.bytes())
  source.validate_utf8()
  let rune : @ts.Rune = @ts.decode_rune(source.bytes(), 0)
  assert_eq(rune.utf16_width(), 2)
  let map : @ts.LineMap = @ts.LineMap(source, invalid_utf8=Reject)
  let position : @ts.Position = map.position(4)
  assert_eq(position.column, 2)
  assert_eq(map.byte_offset(1, 0), 5)
  assert_eq(map.source().generation(), source.generation())
}
