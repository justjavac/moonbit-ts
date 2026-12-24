///|
test "field initializer isolates lexical permissions and restores all caller frames and checkpoint frontiers" {
  for bits in 0..<256 {
    let context = statement_context(
      b"class C{x=new.target;y=()=>super.value;z=await+1;w=function(){return arguments;};}tail;",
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
      context.builder.data(parsed.id) is ClassDeclaration(Some(_), None, _),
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
  println("class-field-frames combinations=256 checkpoints=256")
}

///|
test "field computed key permissions remain in caller while initializer opens its own target and HomeObject" {
  let sources = [
    (
      b"class C{[new.target]=()=>new.target;}",
      @diagnostics.Code::InvalidMetaProperty,
    ),
    (b"class C{[super.value]=()=>super.value;}", InvalidSuperProperty),
    (b"class C{[super()]=()=>super.value;}", InvalidSuperCall),
    (b"class C{[(await key)]=1;}", ExpectedToken),
    (b"class C{[(yield key)]=1;}", ExpectedExpression),
  ]
  for (bytes, code) in sources {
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
test "field initializer work stops restore its caller scalar frame and temporary lists" {
  for limit in [0, 3, 12, 24] {
    let context : Context = {
      ..statement_context(
        b"()=>({a:function(a=1){return a;},b:`${(x,y)}`,c:class{x=1;}})",
        source_type=Script,
      ),
      max_scratch: 1_000_000,
      max_steps: limit,
    }
    context.functions = 2
    context.loops = 3
    context.switches = 1
    context.strict = false
    context.in_parameters = true
    context.await_context = true
    context.yield_context = true
    context.super_property = false
    context.super_call = true
    context.new_target = false
    context.class_initializer = None
    context.parameter_scratch.push(context.current)
    context.parameter_slots.push({ hash: 11UL, index: 0, })
    let state = context.save_state()
    try context.class_field_initializer() catch {
      ParseStop::WorkLimit => ()
      error => fail("unexpected initializer work error \{Repr(error)}")
    } noraise {
      _ => fail("field initializer did not exhaust work")
    }
    same_class_frame(context, state.frame)
    assert_eq(context.depth, state.depth)
    assert_eq(context.scratch.length(), state.scratch)
    assert_eq(context.quasi_scratch.length(), state.quasi_scratch)
    assert_eq(context.parameter_scratch.length(), state.parameters)
    assert_eq(context.parameter_slots.length(), state.parameter_slots)
  }
}
