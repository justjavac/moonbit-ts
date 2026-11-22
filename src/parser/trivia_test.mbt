///|
test "script and commonjs parse accept Annex B trivia with explicit source targets" {
  let source = @source.SourceText(
    b"<!-- header\nconst x=1;\n--> tail",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  for source_type in [@parser.SourceType::Script, CommonJs] {
    let result = @parser.parse(source, lang=JavaScript, source_type~)
    assert_false(result.has_errors())
    assert_eq(result.comments().length(), 2)
    result.tree.validate()
  }
  let module_result = @parser.parse(source, lang=JavaScript, source_type=Module)
  assert_true(module_result.has_errors())
}
