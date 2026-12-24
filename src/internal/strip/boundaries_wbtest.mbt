///|
test "out of bounds and overlapping repairs return the original patch coordinates" {
  let input = b"01234567"
  let range : Erasure = {
    span: { start: 2, end: 5, },
    kind: Annotation,
    owner: @ast.NodeId::from_index(0).unwrap(),
  }
  let invalid_spans : Array[@source.Span] = [
    { start: 3, end: 4, },
    { start: 7, end: 9, },
  ]
  for span in invalid_spans {
    try
      render_patched(input, [range], [blank_patch(span)], input.length())
    catch {
      RangeError::UnrecognizedBoundary(actual) => assert_eq(actual, span)
      error => fail("unexpected patch error \{Repr(error)}")
    } noraise {
      _ => fail("invalid patch was published")
    }
  }
  assert_eq(
    render_patched(
      input,
      [range],
      [point_patch(2, b"("), point_patch(5, b")")],
      input.length() + 2,
    ),
    b"01(   )567",
  )
}

///|
test "candidate parser budget diagnostics use the input erasure anchor" {
  let source = @source.SourceText(
    b"let x: Type;",
    file_id=@source.FileId::from_index(1).unwrap(),
  )
  let parsed = @parser.parse(source, lang=TypeScript, tokens=true)
  let stopped = (candidate : @source.SourceText) => {
    @parser.parse(candidate, lang=JavaScript, max_work=0)
  }
  try erase_basic(parsed, stopped, max_output=source.length()) catch {
    OutputError::OutputBudget(WorkBudgetExceeded, span) =>
      assert_eq(source.slice(span).unwrap(), b": Type")
    error => fail("unexpected candidate error \{Repr(error)}")
  } noraise {
    _ => fail("budget-constrained candidate was published")
  }
}
