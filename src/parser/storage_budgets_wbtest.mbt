///|
test "scratch admission refuses a parser marker before either participant can begin" {
  let context : Context = {
    ..statement_context(b"a;", source_type=Script),
    max_scratch: 2,
  }
  let state = context.save_state()
  let tokens = context.scanner.tokens().to_owned()
  try context.checkpoint() catch {
    ParseStop::ScratchLimit => ()
    error => fail("unexpected marker stop \{Repr(error)}")
  } noraise {
    _ => fail("unbounded checkpoint marker")
  }
  same_parser_state(context, state)
  assert_eq(context.scanner.tokens(), tokens[:])
  assert_eq(context.checkpoint_nonce, 0UL)
  assert_true(context.active_checkpoints is None)
  assert_true(context.steps > 0)
  let body = context.builder.list([context.scratch[0]])
  context.builder
  .finish(context.builder.program(body, { start: 0, end: 2, }))
  .validate()
  println("budget-marker no-partial-lexer-or-ast-transaction=1")
}

///|
test "rejection cache growth budgets both old and new arrays and preserves old decisions on failure" {
  let mut checks = 0
  for limit in [25, 26] {
    let context : Context = {
      ..statement_context(
        b"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        source_type=Script,
      ),
      max_scratch: limit,
    }
    for index in 0..<4 {
      context.reject_arrow({ offset: index * 4, context: 0U, })
    }
    assert_eq(context.rejected_arrows.unwrap().length(), 8)
    assert_eq(context.arrow_rejection_count, 4)
    let work = context.steps
    let stopped = try {
      context.reject_arrow({ offset: 16, context: 0U, })
      false
    } catch {
      ParseStop::ScratchLimit => true
      error => fail("unexpected cache stop \{Repr(error)}")
    }
    assert_eq(stopped, limit == 25)
    assert_true(context.steps > work)
    assert_eq(
      context.rejected_arrows.unwrap().length(),
      if stopped {
        8
      } else {
        16
      },
    )
    assert_eq(context.arrow_rejection_count, if stopped { 4 } else { 5 })
    for index in 0..<4 {
      assert_true(context.arrow_rejected({ offset: index * 4, context: 0U, }))
    }
    assert_true(context.scratch_size() <= limit)
    checks += 1
  }
  assert_eq(checks, 2)
  println(
    "budget-cache transient-overlap-boundaries=2 old-decisions-retained=8",
  )
}

///|
test "rewinding a complete candidate releases scratch frontiers while scalar cache and work survive" {
  let context : Context = {
    ..statement_context(b"async(a=1);", source_type=Script),
    max_scratch: 32,
  }
  let state = context.save_state()
  let outer = context.checkpoint()
  ignore(context.statement())
  assert_true(context.rejected_arrows is Some(_))
  let work = context.steps
  let nonce = context.checkpoint_nonce
  context.rewind(outer)
  same_parser_state(context, state)
  assert_eq(context.steps, work)
  assert_eq(context.checkpoint_nonce, nonce)
  assert_true(context.rejected_arrows is Some(_))
  assert_true(context.scratch_size() <= context.max_scratch)
  assert_true(context.active_checkpoints.unwrap().is_empty())
  let replacement = context.checkpoint()
  try context.commit(outer) catch {
    ParserCheckpointError::Expired => ()
    error => fail("unexpected consumed handle error \{Repr(error)}")
  } noraise {
    _ => fail("expired marker reused")
  }
  context.commit(replacement)
  assert_true(context.checkpoint_nonce > nonce)
  println(
    "budget-rewind scalar-cache-work-preserved=1 expired-handles-refused=1",
  )
}
