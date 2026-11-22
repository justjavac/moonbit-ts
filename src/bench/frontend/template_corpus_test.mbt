///|
test "template corpus constructs real quasis and nested canonical output" {
  for groups in [1, 17, 64] {
    let input = @ts.SourceText(
      @frontend.template_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let result = @ts.parse(input, lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    result.tree.validate()
    assert_eq(result.tree.node_count(), groups * 68 + 1)
    for compact in [true, false] {
      let output = @ts.print(result.tree, comments=result.comments(), compact~)
      let again = @ts.parse(input.revise(output).unwrap(), lang=JavaScript)
      assert_false(again.has_errors())
      assert_eq(again.tree.node_count(), result.tree.node_count())
      assert_eq(
        @ts.print(again.tree, comments=again.comments(), compact~),
        output,
      )
    }
  }
  assert_true(@frontend.template_corpus(0) is None)
  assert_true(@frontend.template_corpus(4097) is None)
}
