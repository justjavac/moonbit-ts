///|
test "object method HomeObject frame covers defaults body arrows and restores caller flags" {
  let forms = [
    ("m", "a=()=>super.x", "return ()=>super.x;"),
    ("async m", "a=()=>super.x", "return async()=>await super.x;"),
    ("*m", "a=()=>super.x", "yield super.x;"),
    ("async *m", "a=()=>super.x", "yield await super.x;"),
    ("get m", "", "return ()=>super.x;"),
    ("set m", "a=()=>super.x", "super.x=a;"),
  ]
  let mut checks = 0
  for property in [false, true] {
    for call in [false, true] {
      for awaited in [false, true] {
        for yielded in [false, true] {
          for (name, params, body) in forms {
            let bytes = @utf8.encode("({\{name}(\{params}){\{body}}});")
            let context = statement_context(bytes, source_type=Script)
            context.super_property = property
            context.super_call = call
            context.await_context = awaited
            context.yield_context = yielded
            context.new_target = false
            context.in_parameters = true
            context.functions = 3
            context.loops = 2
            context.switches = 1
            let state = context.save_state()
            let result = context.expression(1)
            assert_eq(
              context.diagnostics.length(),
              0,
              msg="\{Repr(bytes)} \{Repr(context.diagnostics)}",
            )
            assert_eq(context.super_property, state.frame.super_property)
            assert_eq(context.super_call, state.frame.super_call)
            assert_eq(context.await_context, state.frame.await_context)
            assert_eq(context.yield_context, state.frame.yield_context)
            assert_eq(context.new_target, state.frame.new_target)
            assert_eq(context.in_parameters, state.frame.in_parameters)
            assert_eq(context.functions, state.frame.functions)
            assert_eq(context.loops, state.frame.loops)
            assert_eq(context.switches, state.frame.switches)
            assert_eq(context.scratch.length(), state.scratch)
            assert_eq(context.quasi_scratch.length(), state.quasi_scratch)
            assert_eq(context.parameter_scratch.length(), state.parameters)
            assert_eq(context.parameter_slots.length(), state.parameter_slots)
            context.builder
            .finish(
              context.builder.program(context.builder.list([result.id]), {
                start: 0,
                end: bytes.length(),
              }),
            )
            .validate()
            checks += 1
          }
        }
      }
    }
  }
  assert_eq(checks, 96)
}

///|
test "computed method key keeps outer super while method refuses an inherited super call" {
  for property in [false, true] {
    for call in [false, true] {
      let context = statement_context(
        b"({[super.x](){super();return ()=>super.x;}});",
        source_type=Script,
      )
      context.super_property = property
      context.super_call = call
      let state = context.save_state()
      ignore(context.expression(1))
      assert_eq(
        context.diagnostics.filter(d => d.code == InvalidSuperProperty).length(),
        if property {
          0
        } else {
          1
        },
      )
      assert_eq(
        context.diagnostics.filter(d => d.code == InvalidSuperCall).length(),
        1,
      )
      assert_eq(context.super_property, state.frame.super_property)
      assert_eq(context.super_call, state.frame.super_call)
    }
  }
}

///|
test "super permissions partition arrow rejection keys and survive composite rollback" {
  let context = statement_context(
    b"async(a={m(){return super.x;}},b=()=>super.x)+end",
    source_type=Script,
  )
  let mut nonce = 0UL
  let keys : Array[ArrowKey] = []
  for property in [false, true] {
    for call in [false, true] {
      context.super_property = property
      context.super_call = call
      let state = context.save_state()
      let key = context.arrow_key(true)
      assert_false(keys.contains(key))
      keys.push(key)
      assert_eq((key.context & (1U << 14)) != 0U, property)
      assert_eq((key.context & (1U << 15)) != 0U, call)
      assert_true(context.try_arrow(true) is NotArrow)
      same_parser_state(context, state)
      assert_true(context.checkpoint_nonce > nonce)
      nonce = context.checkpoint_nonce
      let work = context.steps
      assert_true(context.try_arrow(true) is NotArrow)
      assert_eq(context.checkpoint_nonce, nonce)
      assert_true(context.steps > work)
      same_parser_state(context, state)
    }
  }
  assert_eq(context.arrow_rejection_count, 4)
  let state = context.save_state()
  let checkpoint = context.checkpoint()
  context.super_property = !context.super_property
  context.super_call = !context.super_call
  context.rewind(checkpoint)
  same_parser_state(context, state)
}

///|
test "method computed keys defaults and bodies use In while caller NoIn stops after object" {
  let mut checks = 0
  for prefix in ["", "async ", "*", "async *"] {
    for property in [false, true] {
      for awaited in [false, true] {
        for yielded in [false, true] {
          let bytes = @utf8.encode(
            "{\{prefix}[x in y](a=(x in y)){return super.x in y;}} in z",
          )
          let context = statement_context(bytes, source_type=Script)
          context.super_property = property
          context.await_context = awaited
          context.yield_context = yielded
          let frame = context.save_frame()
          ignore(context.expression(2, allow_in=false))
          assert_eq(context.current.kind, KwIn)
          assert_eq(context.diagnostics.length(), 0)
          assert_eq(context.super_property, frame.super_property)
          assert_eq(context.await_context, frame.await_context)
          assert_eq(context.yield_context, frame.yield_context)
          checks += 1
        }
      }
    }
  }
  assert_eq(checks, 32)
}
