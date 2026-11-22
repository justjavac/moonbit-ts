///|
test "resource lookahead rewinds lexer tables and charges work without provisional syntax" {
  let context : Context = {
    ..statement_context(
      b"await /*a*/ using /*b*/ value = src;",
      source_type=Module,
    ),
    resource_management: Tc39V1,
  }
  let checkpoint = context.checkpoint()
  let state = context.save_state()
  let no_provisional_nodes = () => {
    let next = @ast.NodeId::from_index(1).unwrap()
    try context.builder.data(next) catch {
      @ast.AstError::InvalidNode(actual) => assert_eq(actual, next)
      error => fail("wrong provisional node check: \{Repr(error)}")
    } noraise {
      _ => fail("lookahead appended provisional syntax")
    }
  }
  no_provisional_nodes()
  let steps = context.steps
  assert_true(context.starts_resource(for_head=false))
  assert_eq(context.current.kind, KwAwait)
  no_provisional_nodes()
  assert_eq(context.scratch.length(), state.scratch)
  assert_eq(context.parameter_scratch.length(), state.parameters)
  assert_true(context.steps > steps)
  let parsed = context.variables()
  assert_eq(context.current.kind, Eof)
  assert_true(
    context.builder.data(parsed.id) is VariableStatement(AwaitUsing, _),
  )
  assert_eq(context.parameter_scratch.length(), state.parameters)
  assert_eq(context.parameter_slots.length(), state.parameter_slots)
  let charged = context.steps
  context.rewind(checkpoint)
  same_parser_state(context, state)
  assert_eq(context.steps, charged)
  assert_eq(context.resource_management, Tc39V1)
  assert_eq(context.scanner.tokens().length(), 1)
  assert_eq(context.scanner.comments().length(), 0)
  no_provisional_nodes()
  assert_true(context.starts_resource(for_head=false))
}

///|
test "resource heads restore independent function method loop and name scratch frames" {
  for
    bytes in [
      b"async function f({x},...rest){await using r=src;for await(using v of xs){return ()=>new.target;}}",
      b"const o={async m(a=super.x){for(await using r of super.values){return ()=>super.x;}}};",
      b"for(let {[(a,b)]:x=(()=>{using r=src;return r;})()} of values){break;}",
      b"try{}catch({x,y=()=>{using r=src;return r;}}){}",
    ] {
    let context : Context = {
      ..statement_context(bytes, source_type=Script),
      resource_management: Tc39V1,
    }
    let before = context.save_state()
    let parsed = context.statement()
    assert_false(context.diagnostics.any(d => d.code == InvalidAst))
    assert_eq(
      context.diagnostics.length(),
      0,
      msg="\{Repr(bytes)} \{Repr(context.diagnostics)}",
    )
    assert_eq(context.current.kind, Eof)
    assert_eq(context.depth, before.depth)
    assert_eq(context.parameter_scratch.length(), before.parameters)
    assert_eq(context.parameter_slots.length(), before.parameter_slots)
    assert_eq(context.scratch.length(), before.scratch)
    assert_eq(context.quasi_scratch.length(), before.quasi_scratch)
    let after = context.save_frame()
    assert_eq(after.functions, before.frame.functions)
    assert_eq(after.new_target, before.frame.new_target)
    assert_eq(after.super_property, before.frame.super_property)
    assert_eq(after.super_call, before.frame.super_call)
    assert_eq(after.await_context, before.frame.await_context)
    assert_eq(after.yield_context, before.frame.yield_context)
    assert_eq(after.in_parameters, before.frame.in_parameters)
    assert_eq(after.strict, before.frame.strict)
    assert_eq(after.loops, before.frame.loops)
    assert_eq(after.switches, before.frame.switches)
    let source = context.scanner.source()
    let root = context.builder.program(
      context.builder.statement_list([parsed.id]),
      { start: 0, end: source.length(), },
    )
    context.builder.finish(root).validate()
  }
}

///|
test "resource lexer lookahead checkpoint and work limits return recoverable stops" {
  for max_depth in [0, 64] {
    let context : Context = {
      ..statement_context(b"await using value=src;", max_depth~),
      resource_management: Tc39V1,
    }
    if max_depth != 0 {
      context.steps = context.max_steps - 4
    }
    try context.starts_resource(for_head=false) catch {
      ParseStop::WorkLimit => ()
      error => fail("wrong resource lookahead stop: \{Repr(error)}")
    } noraise {
      _ => fail("ignored resource lookahead limit")
    }
    assert_eq(context.current.kind, KwAwait)
    assert_eq(context.parameter_scratch.length(), 0)
    assert_eq(context.parameter_slots.length(), 0)
  }
}

///|
test "single direct lexical and resource bindings do not start name buffers" {
  for
    bytes in [
      b"let x=src;", b"const x=src;", b"using x=src;", b"await using x=src;",
    ] {
    let context : Context = {
      ..statement_context(bytes),
      resource_management: Tc39V1,
    }
    let names = context.parameter_scratch.capacity()
    let slots = context.parameter_slots.capacity()
    ignore(context.statement())
    assert_eq(context.diagnostics.length(), 0)
    assert_eq(context.current.kind, Eof)
    assert_eq(context.parameter_scratch.capacity(), names)
    assert_eq(context.parameter_slots.capacity(), slots)
  }
}
