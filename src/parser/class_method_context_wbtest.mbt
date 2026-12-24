///|
test "class methods isolate and restore every caller frame and checkpoint frontier" {
  for bits in 0..<256 {
    let context = statement_context(
      b"class C extends Base{constructor(x=super.value){(()=>super())();}get value(){return new.target;}set value(x){this.x=x;}async m(){return await value;}*n(){yield value;}o(){return arguments;}}tail;",
      source_type=Script,
    )
    context.strict = (bits & 1) != 0
    context.await_context = (bits & 2) != 0
    context.yield_context = (bits & 4) != 0
    context.new_target = (bits & 8) != 0
    context.super_property = (bits & 16) != 0
    context.super_call = (bits & 32) != 0
    context.in_parameters = (bits & 64) != 0
    context.class_initializer = if (bits & 128) != 0 { Field } else { None }
    context.functions = 3
    context.loops = 2
    context.switches = 4
    context.labels.push({
      span: { start: 6, end: 7, },
      escaped: false,
      iteration: true,
    })
    context.label_base = 1
    context.parameter_scratch.push(context.current)
    context.parameter_slots.push({ hash: 5UL, index: 0, })
    let state = context.save_state()
    let checkpoint = context.checkpoint()
    let parsed = context.class_definition(declaration=true)
    assert_true(
      context.builder.data(parsed.id) is ClassDeclaration(Some(_), Some(_), _),
    )
    assert_true(
      context.diagnostics.is_empty(),
      msg="bits=\{bits} \{Repr(context.diagnostics)}",
    )
    assert_eq(context.current.kind, Identifier)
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
  println("class-method-frames combinations=256 checkpoints=256")
}

///|
test "class computed method key permissions stay caller parameterized while method bodies own HomeObject" {
  for
    (bytes, code) in [
      (
        b"class C{[new.target](){return new.target;}}",
        @diagnostics.Code::InvalidMetaProperty,
      ),
      (b"class C{[super.value](){return super.value;}}", InvalidSuperProperty),
      (b"class C{[super()](){return ()=>super.value;}}", InvalidSuperCall),
      (b"class C{[(await key)](){return 1;}}", ExpectedToken),
      (b"class C{[(yield key)](){return 1;}}", ExpectedExpression),
    ] {
    for enabled in [false, true] {
      let context = statement_context(bytes, source_type=Script)
      context.functions = 1
      context.new_target = enabled
      context.super_property = enabled
      context.super_call = enabled
      context.await_context = enabled
      context.yield_context = enabled
      let state = context.save_state()
      ignore(context.class_definition(declaration=true))
      same_class_frame(context, state.frame)
      if enabled {
        assert_true(
          context.diagnostics.is_empty(),
          msg="\{Repr(bytes)} \{Repr(context.diagnostics)}",
        )
      } else {
        assert_true(
          context.diagnostics.any(d => d.code == code),
          msg="\{Repr(bytes)} \{Repr(context.diagnostics)}",
        )
      }
    }
  }
}

///|
test "method work stops restore scalar frame depth and temporary lists without refunding work" {
  for limit in [0, 3, 12, 24, 48] {
    let context : Context = {
      ..statement_context(
        b"(a=()=>({key:`${(x,y)}`,value:function(x=1){return x;},inner:class{m(){return super.value;}}})){return a;}",
        source_type=Script,
      ),
      max_scratch: 1_000_000,
      max_steps: limit,
    }
    context.functions = 2
    context.loops = 3
    context.switches = 1
    context.strict = false
    context.in_parameters = false
    context.await_context = true
    context.yield_context = true
    context.super_property = false
    context.super_call = true
    context.new_target = false
    context.class_initializer = Field
    context.parameter_scratch.push(context.current)
    context.parameter_slots.push({ hash: 11UL, index: 0, })
    let state = context.save_state()
    let work = context.steps
    try context.method_function(Init, false, false, super_call=true) catch {
      ParseStop::WorkLimit => ()
      error => fail("unexpected method work error \{Repr(error)}")
    } noraise {
      _ => fail("method did not exhaust work")
    }
    same_class_frame(context, state.frame)
    assert_eq(context.depth, state.depth)
    assert_eq(context.scratch.length(), state.scratch)
    assert_eq(context.quasi_scratch.length(), state.quasi_scratch)
    assert_eq(context.labels.length(), state.labels)
    assert_eq(context.parameter_scratch.length(), state.parameters)
    assert_eq(context.parameter_slots.length(), state.parameter_slots)
    assert_true(context.steps >= work)
  }
}
