///|
test "actual scan bytes include trivia and rescans while cached tokens and rewinds preserve work" {
  let source = @source.SourceText(
    b" a/*x*/ b;",
    file_id=@source.FileId::from_index(95).unwrap(),
  )
  let scanner = @lexer.Scanner(source, tokens=true)
  assert_eq(scanner.scanned_bytes(), 0UL)
  ignore(scanner.next())
  assert_eq(scanner.scanned_bytes(), 2UL)
  let checkpoint = scanner.checkpoint()
  ignore(scanner.peek())
  assert_eq(scanner.position(), 2)
  assert_eq(scanner.scanned_bytes(), 9UL)
  ignore(scanner.peek())
  ignore(scanner.next())
  assert_eq(scanner.scanned_bytes(), 9UL)
  scanner.rewind(checkpoint)
  assert_eq(scanner.position(), 2)
  assert_eq(scanner.scanned_bytes(), 9UL)
  ignore(scanner.next())
  assert_eq(scanner.scanned_bytes(), 16UL)
  let regexp = @lexer.Scanner(source.revise(b"/x/;").unwrap())
  let slash = regexp.next()
  assert_eq(regexp.scanned_bytes(), 1UL)
  assert_true(regexp.rescan_regexp(slash) is Some(_))
  assert_eq(regexp.scanned_bytes(), 4UL)
  ignore(regexp.next())
  ignore(regexp.peek())
  ignore(regexp.next())
  assert_eq(regexp.scanned_bytes(), 5UL)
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
    let scanner = @lexer.Scanner(source.revise(b"x").unwrap())
    ignore(scanner.next(goal~))
    assert_eq(scanner.scanned_bytes(), 1UL)
    ignore(scanner.peek(goal~))
    assert_eq(scanner.scanned_bytes(), 1UL)
  }
  println("budget-scan-ledger cached-and-rewind=1 regexp-rescan=1 goals=7")
}
