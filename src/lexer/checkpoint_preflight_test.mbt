///|
test "checkpoint preflight is read only and current goal follows every lexical mode" {
  let source = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  for
    goal in [
      @lexer.LexicalGoal::Div,
      RegExp,
      TemplateTail,
      RegExpOrTemplateTail,
      JsxTag,
      JsxText,
      JsxAttribute,
    ] {
    let scanner = @lexer.Scanner(source, tokens=true)
    let checkpoint = scanner.checkpoint()
    ignore(scanner.peek(goal~))
    assert_eq(scanner.current_goal(), goal)
    let tokens = scanner.tokens().to_owned()
    let position = scanner.position()
    scanner.preflight_checkpoint(checkpoint, latest=true)
    assert_eq(scanner.current_goal(), goal)
    assert_eq(scanner.tokens(), tokens[:])
    assert_eq(scanner.position(), position)
    scanner.rewind(checkpoint)
    assert_eq(scanner.current_goal(), @lexer.LexicalGoal::Div)
    assert_true(scanner.tokens().is_empty())
    try scanner.preflight_checkpoint(checkpoint) catch {
      @lexer.CheckpointError::Expired => ()
      _ => fail("wrong consumed preflight error")
    } noraise {
      _ => fail("validated consumed lexical checkpoint")
    }
  }
}
