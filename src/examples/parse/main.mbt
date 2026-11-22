///|
async fn main {
  let source = @ts.SourceText(
    b"// native\nconst answer=(1+2)*3;",
    file_id=@ts.FileId::from_index(7).unwrap(),
  )
  let result = @ts.parse(source, lang=JavaScript)
  assert_false(result.has_errors())
  result.tree.validate()
  @stdio.stdout.write(@ts.print(result.tree, comments=result.comments()))
}
