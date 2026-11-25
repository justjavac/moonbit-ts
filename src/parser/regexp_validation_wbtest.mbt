///|
test "every literal validation charge survives rewind and replay restores only structure" {
  for
    (raw, mask, suffix) in [
      (b"/a/;", 0U, 1),
      (b"/(?<n>a)\\k<n>/u;", 32U, 2),
      (b"/[[a]--[b]]/v;", 64U, 2),
      (b"/a{2,1}/u;", 32U, 2),
    ] {
    let context = statement_context(raw)
    let token = context.primary_token()
    assert_eq(token.kind, RegExpLiteral)
    let pattern : @source.Span = {
      start: token.span.start + 1,
      end: token.span.end - suffix,
    }
    let reference = @regexp.validate(
      @regexp.RegExpInput(context.scanner.source(), pattern, flags=mask),
      max_work=100000,
      max_depth=64,
      max_captures=100000,
    )
    let checkpoint = context.checkpoint()
    let state = context.save_state()
    let before = context.steps
    let node = context.regexp_literal(token)
    let charged = context.steps
    assert_eq(charged - before, suffix + reference.work())
    let diagnostics = context.diagnostics[:].to_owned()
    assert_eq(diagnostics.length(), reference.diagnostics().length())
    context.rewind(checkpoint)
    assert_eq(context.steps, charged)
    same_parser_state(context, state)
    assert_true(
      try {
        ignore(context.builder.kind(node))
        false
      } catch {
        @ast.AstError::InvalidNode(_) => true
        _ => false
      },
    )
    let replay = context.regexp_literal(context.current)
    assert_eq(context.steps - charged, suffix + reference.work())
    assert_eq(context.builder.kind(replay), RegExpLiteral)
    assert_eq(context.diagnostics.length(), diagnostics.length())
    if diagnostics.length() > 0 {
      assert_eq(context.diagnostics[0].span, diagnostics[0].span)
      assert_eq(
        context.diagnostics[0].parameters(),
        diagnostics[0].parameters(),
      )
      assert_eq(context.diagnostics[0].parameters()[0], Number(10))
    }
  }
}

///|
test "regexp work stops preserve their charged prefix without an AST allocation" {
  let context = statement_context(b"/(?<n>a)\\k<n>/u;")
  let token = context.primary_token()
  context.steps = context.max_steps - 5
  let initial = context.steps
  let stopped = try {
    ignore(context.regexp_literal(token))
    false
  } catch {
    ParseStop::RegExpLimit(issue) => {
      assert_eq(issue.code, @regexp.RegExpCode::WorkLimit)
      ignore(context.scanner.source().slice(issue.span).unwrap())
      true
    }
    _ => false
  }
  assert_true(stopped)
  assert_true(context.steps > initial && context.steps <= context.max_steps)
  let next = context.builder.empty_statement({ start: 0, end: 0, })
  assert_eq(next.raw(), 1U)
  assert_eq(context.diagnostics.length(), 0)
}
