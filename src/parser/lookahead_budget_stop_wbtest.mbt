///|
test "two-token probes consume their inner checkpoint once when the final work charge stops" {
  let mut checks = 0
  for is_module in [false, true] {
    for pending in [false, true] {
      for limit in [4, 5] {
        let context : Context = {
          ..statement_context(
            if is_module {
              b"source /*first*/ from /*second*/ from 'm';"
            } else {
              b"using /*first*/ of /*second*/ = value;"
            },
          ),
          max_steps: limit,
        }
        if pending {
          ignore(context.scanner.peek())
        }
        let state = context.save_state()
        let tokens = context.scanner.tokens().to_owned()
        let comments = context.scanner.comments().to_owned()
        let position = context.scanner.position()
        let scanned = context.scanner.scanned_bytes()
        let outer = context.scanner.checkpoint()
        let result = Some(
          if is_module {
            context.second_lookahead()
          } else {
            context.resource_second()
          },
        ) catch {
          ParseStop::WorkLimit => None
          error =>
            fail(
              "two-token probe escaped its work-stop contract: \{Repr(error)}",
            )
        }
        if limit == 4 {
          assert_true(result is None)
        } else {
          assert_eq(
            result.unwrap().kind,
            if is_module {
              KwFrom
            } else {
              Equals
            },
          )
        }
        assert_eq(context.steps, limit)
        same_parser_state(context, state)
        assert_eq(context.scanner.position(), position)
        assert_eq(context.scanner.tokens(), tokens[:])
        assert_eq(context.scanner.comments(), comments[:])
        assert_true(context.scanner.scanned_bytes() > scanned)
        context.scanner.preflight_checkpoint(outer, latest=true)
        let consumed = context.scanner.scanned_bytes()
        context.scanner.rewind(outer)
        assert_eq(context.scanner.scanned_bytes(), consumed)
        assert_eq(context.scanner.tokens(), tokens[:])
        checks += 1
      }
    }
  }
  assert_eq(checks, 8)
  println(
    "budget-two-token-probes helpers=2 pending-policies=2 final-charge-boundaries=2 preserved-outer-checkpoints=8",
  )
}
