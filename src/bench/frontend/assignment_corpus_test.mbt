///|
test "assignment corpus contains all positions real lists templates and canonical output" {
  for groups in [1, 17, 64] {
    let source = @ts.SourceText(
      @frontend.assignment_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let result = @ts.parse(source, lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    result.tree.validate()
    assert_eq(result.tree.node_count(), groups * 297 + 1)
    let mut assignments = 0
    let mut conditionals = 0
    let mut sequences = 0
    for index in 0..<result.tree.node_count() {
      match result.tree.kind(@ts.NodeId::from_index(index).unwrap()) {
        AssignmentExpression => assignments += 1
        ConditionalExpression => conditionals += 1
        SequenceExpression => sequences += 1
        _ => ()
      }
    }
    assert_eq(assignments, groups * 54)
    assert_eq(conditionals, groups * 24)
    assert_eq(sequences, groups * 8)
    for compact in [true, false] {
      let output = @ts.print(result.tree, comments=result.comments(), compact~)
      let again = @ts.parse(source.revise(output).unwrap(), lang=JavaScript)
      assert_false(again.has_errors())
      assert_eq(again.tree.node_count(), result.tree.node_count())
      assert_eq(
        @ts.print(again.tree, comments=again.comments(), compact~),
        output,
      )
    }
  }
  assert_true(@frontend.assignment_corpus(0) is None)
  assert_true(@frontend.assignment_corpus(2049) is None)
}
