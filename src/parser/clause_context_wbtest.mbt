///|
test "clauses and functions restore all label loop switch and scratch checkpoints" {
  for
    bytes in [
      b"L:while(x){function f(){L:;return x;}continue L;}", b"switch(x){case 0:try{break;}catch(e){throw e;}finally{debugger;}}",
      b"switch(x){case 0:if(a)case 1:break;}", b"L:L:for(;;)continue L;", b"try{}catch(e)finally{}",
      b"try{}",
    ] {
    let context = statement_context(bytes)
    let scratch = context.scratch[:].to_owned()
    let quasis = context.quasi_scratch[:].to_owned()
    ignore(context.statement())
    assert_eq(context.current.kind, Eof)
    assert_eq(context.scratch, scratch)
    assert_eq(context.quasi_scratch, quasis)
    assert_eq(context.labels.length(), 0)
    assert_eq(context.loops, 0)
    assert_eq(context.switches, 0)
    assert_eq(context.label_base, 0)
    assert_eq(context.functions, 0)
    assert_eq(context.depth, 0)
  }
}

///|
test "repeated label lookahead keeps current token and deduplicates owned trivia" {
  let context = statement_context(
    b"let/*prefix*/:while(x){continue let;} //tail",
    source_type=Script,
  )
  let before = context.current
  assert_true(context.starts_label())
  assert_true(context.starts_label())
  assert_eq(context.current, before)
  assert_eq(context.scanner.comments().length(), 1)
  assert_eq(context.steps, 2)
  ignore(context.statement())
  assert_eq(context.current.kind, Eof)
  assert_true(context.diagnostics.is_empty())
  assert_eq(context.scanner.comments().length(), 2)
  assert_eq(context.labels.length(), 0)
  let eof = context.scanner.tokens().filter(token => token.kind == Eof).length()
  assert_eq(eof, 1)
}

///|
test "raw label comparisons charge bytes monotonically before their work" {
  let context : Context = {
    ..statement_context(b"aaaa:;"),
    max_scratch: 1_000_000,
    max_steps: 5,
  }
  let token : @lexer.Token = {
    kind: Identifier,
    flags: 0U,
    span: { start: 0, end: 4, },
  }
  let frame : LabelFrame = {
    span: token.span,
    escaped: false,
    iteration: false,
  }
  try context.label_matches(frame, token) catch {
    ParseStop::WorkLimit => ()
    _ => fail("unexpected label work error")
  } noraise {
    _ => fail("comparison ignored its work budget")
  }
  assert_eq(context.steps, 4)
  assert_eq(context.labels.length(), 0)
}
