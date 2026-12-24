///|
fn long_budget_probe(head : String, tail : String) -> Bytes {
  let text = StringBuilder()
  text.write_string(head)
  for _ in 0..<4096 {
    text.write_string("x")
  }
  text.write_string(tail)
  @utf8.encode(text.to_string())
}

///|
test "a repeated long lexical candidate exhausts work after its prepaid first scan" {
  let bytes = long_budget_probe("async(", ",a)")
  let context : Context = {
    ..statement_context(bytes, source_type=Script),
    max_scratch: 1_000_000,
    max_steps: 32,
  }
  let position = context.scanner.position()
  let tokens = context.scanner.tokens().to_owned()
  assert_true(context.parenthesized_arrow_candidate(skip_open=true))
  let scanned = context.scanner.scanned_bytes()
  let work = context.steps
  let stopped = try {
    ignore(context.parenthesized_arrow_candidate(skip_open=true))
    false
  } catch {
    ParseStop::WorkLimit => true
    error => fail("unexpected probe stop \{Repr(error)}")
  }
  assert_true(stopped, msg="a second 4096-byte probe escaped work accounting")
  assert_eq(context.scanner.position(), position)
  assert_eq(context.scanner.tokens(), tokens[:])
  assert_true(context.steps > 0 && context.steps <= context.max_steps)
  assert_true(context.steps >= work)
  assert_true(context.scanner.scanned_bytes() > scanned)
  assert_eq(context.current.kind, KwAsync)
  println(
    "budget-probe repeated-long-identifier=4096 first-scan-prepaid=1 lexer-prefix-restored=1",
  )
}

///|
test "a stopped full template cover restores every parser frontier and preserves monotonic work" {
  let bytes = long_budget_probe("async(a=`", "`)")
  let context : Context = {
    ..statement_context(bytes, source_type=Script),
    max_scratch: 1_000_000,
    max_steps: 200,
  }
  ignore(context.scanner.peek())
  let state = context.save_state()
  let tokens = context.scanner.tokens().to_owned()
  let comments = context.scanner.comments().to_owned()
  let position = context.scanner.position()
  let outer = context.checkpoint()
  let stopped = try {
    ignore(context.expression(1))
    false
  } catch {
    ParseStop::WorkLimit => true
    error => fail("unexpected cover stop \{Repr(error)}")
  }
  assert_true(
    stopped,
    msg="4096-byte template replay used only \{context.steps} work",
  )
  let accounted = context.lexical_accounted
  let scanned = context.scanner.scanned_bytes()
  context.rewind(outer)
  same_parser_state(context, state)
  assert_eq(context.scanner.position(), position)
  assert_eq(context.scanner.tokens(), tokens[:])
  assert_eq(context.scanner.comments(), comments[:])
  assert_true(context.steps > 0 && context.steps <= context.max_steps)
  assert_true(context.checkpoint_nonce > 0UL)
  assert_eq(context.lexical_accounted, accounted)
  assert_eq(context.scanner.scanned_bytes(), scanned)
  assert_true(context.active_checkpoints.unwrap().is_empty())
  let replacement = context.builder.error_node({ start: 0, end: 0, })
  assert_eq(replacement.raw(), 1U)
  context.builder
  .finish(
    context.builder.program(context.builder.list([replacement]), {
      start: 0,
      end: bytes.length(),
    }),
  )
  .validate()
  println("budget-probe template-replay=4096 parser-frontiers-restored=1")
}
