///|
fn same_class_frame(context : Context, frame : GrammarFrame) -> Unit raise {
  let actual = context.save_frame()
  assert_eq(actual.functions, frame.functions)
  assert_eq(actual.new_target, frame.new_target)
  assert_eq(actual.super_property, frame.super_property)
  assert_eq(actual.super_call, frame.super_call)
  assert_eq(actual.await_context, frame.await_context)
  assert_eq(actual.yield_context, frame.yield_context)
  assert_eq(actual.in_parameters, frame.in_parameters)
  assert_eq(actual.class_initializer.id(), frame.class_initializer.id())
  assert_eq(actual.strict, frame.strict)
  assert_eq(actual.loops, frame.loops)
  assert_eq(actual.switches, frame.switches)
  assert_eq(actual.label_base, frame.label_base)
}

///|
test "class heritage uses caller target super and suspension permissions rather than opening new ones" {
  let sources : Array[Bytes] = [
    b"class A extends new.target{}", b"class A extends super.x{}", b"class A extends super(){}",
    b"class A extends (await Base){}", b"class A extends (yield Base){}",
  ]
  for bytes in sources {
    for enabled in [false, true] {
      let context = statement_context(bytes, source_type=Script)
      context.functions = 1
      context.new_target = enabled
      context.super_property = enabled
      context.super_call = enabled
      context.await_context = enabled
      context.yield_context = enabled
      let before = context.save_frame()
      ignore(context.class_definition(declaration=true))
      same_class_frame(context, before)
      assert_eq(
        context.diagnostics.is_empty(),
        enabled,
        msg="\{Repr(bytes)} enabled=\{enabled}",
      )
    }
  }
}

///|
test "class frames restore all caller permissions and shared scratch across 128 combinations" {
  for bits in 0..<128 {
    let context = statement_context(
      b"class A extends (base){}tail;",
      source_type=Script,
    )
    context.strict = (bits & 1) != 0
    context.await_context = (bits & 2) != 0
    context.yield_context = (bits & 4) != 0
    context.new_target = (bits & 8) != 0
    context.super_property = (bits & 16) != 0
    context.in_parameters = (bits & 32) != 0
    context.super_call = (bits & 64) != 0
    context.functions = 4
    context.loops = 2
    context.switches = 3
    context.labels.push({
      span: { start: 6, end: 7, },
      escaped: false,
      iteration: true,
    })
    context.label_base = 1
    context.parameter_scratch.push(context.current)
    context.parameter_slots.push({ hash: 7UL, index: 0, })
    let state = context.save_state()
    let checkpoint = context.checkpoint()
    let parsed = context.class_definition(declaration=true)
    assert_true(
      context.builder.data(parsed.id) is ClassDeclaration(Some(_), Some(_), _),
    )
    assert_eq(context.current.kind, Identifier)
    assert_true(context.diagnostics.is_empty())
    same_class_frame(context, state.frame)
    assert_eq(context.depth, state.depth)
    assert_eq(context.scratch.length(), state.scratch)
    assert_eq(context.quasi_scratch.length(), state.quasi_scratch)
    assert_eq(context.labels.length(), state.labels)
    assert_eq(context.parameter_scratch.length(), state.parameters)
    assert_eq(context.parameter_slots.length(), state.parameter_slots)
    let work = context.steps
    context.rewind(checkpoint)
    same_parser_state(context, state)
    assert_eq(context.steps, work)
  }
  println("class-header-frames combinations=128 checkpoints=128")
}

///|
test "class error cleanup restores inherited frame and parameter frontiers on work stops" {
  for limit in [3, 12, 24] {
    let context : Context = {
      ..statement_context(
        b"class A extends (function f(a=()=>({x:1}),b=2){return a;}){}",
        source_type=Script,
      ),
      max_scratch: 1_000_000,
      max_steps: limit,
    }
    context.loops = 3
    context.functions = 2
    context.super_property = true
    context.super_call = true
    context.new_target = true
    context.parameter_scratch.push(context.current)
    context.parameter_slots.push({ hash: 9UL, index: 0, })
    let before = context.save_state()
    try context.class_definition(declaration=true) catch {
      ParseStop::WorkLimit => ()
      error => fail("unexpected class stop \{Repr(error)}")
    } noraise {
      _ => fail("class work budget did not stop")
    }
    same_class_frame(context, before.frame)
    assert_eq(context.depth, before.depth)
    assert_eq(context.scratch.length(), before.scratch)
    assert_eq(context.quasi_scratch.length(), before.quasi_scratch)
    assert_eq(context.parameter_scratch.length(), before.parameters)
    assert_eq(context.parameter_slots.length(), before.parameter_slots)
    assert_true(context.steps > 0)
  }
}
