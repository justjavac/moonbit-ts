///|
test "functions restore caller targets tokens slots and scratch after complex headers" {
  for
    bytes in [
      b"function f(a=new.target,b=function(c=new.target){return c;}){return b;}",
      b"function f(a=new.target,b=function(c=new.target){return c;}){'use strict';return b;}",
      b"function f([obj.x],...rest,){}",
    ] {
    let context = statement_context(bytes, source_type=Script)
    context.functions = 4
    context.loops = 2
    context.switches = 3
    context.labels.push({
      span: { start: 9, end: 10, },
      escaped: false,
      iteration: true,
    })
    context.parameter_scratch.push(context.current)
    context.parameter_slots.push({ hash: 7UL, index: 0, })
    context.legacy_directives.push({ start: 0, end: 1, })
    let scratch = context.scratch[:].to_owned()
    let quasis = context.quasi_scratch[:].to_owned()
    let parameter = context.parameter_scratch[0]
    ignore(context.statement())
    assert_eq(context.current.kind, Eof)
    assert_false(context.strict)
    assert_eq(context.functions, 4)
    assert_eq(context.loops, 2)
    assert_eq(context.switches, 3)
    assert_eq(context.label_base, 0)
    assert_eq(context.labels.length(), 1)
    assert_eq(context.parameter_scratch.length(), 1)
    assert_eq(context.parameter_scratch[0], parameter)
    assert_eq(context.parameter_slots.length(), 1)
    assert_eq(context.parameter_slots[0].hash, 7UL)
    assert_eq(context.parameter_slots[0].index, 0)
    assert_eq(context.legacy_directives.length(), 1)
    assert_eq(context.scratch, scratch)
    assert_eq(context.quasi_scratch, quasis)
    assert_eq(context.depth, 0)
    assert_true(context.steps > 0)
  }
}

///|
test "parameter nested functions cannot see caller jumps and the caller resumes afterwards" {
  let context = statement_context(
    b"function f(a=function(){break f;}){return new.target;};break f;",
    source_type=Script,
  )
  context.loops = 1
  context.labels.push({
    span: { start: 9, end: 10, },
    escaped: false,
    iteration: true,
  })
  ignore(context.function())
  assert_eq(context.diagnostics.length(), 1)
  assert_eq(context.diagnostics[0].code, InvalidJumpTarget)
  assert_eq(context.functions, 0)
  assert_eq(context.loops, 1)
  assert_eq(context.label_base, 0)
  assert_eq(context.labels.length(), 1)
  ignore(context.statement())
  ignore(context.statement())
  assert_eq(context.current.kind, Eof)
  assert_eq(context.diagnostics.length(), 1)
}

///|
test "parameter digest collisions compare canonical names and consume monotonic work" {
  let context = statement_context(b"a b \\u0061", source_type=Script)
  context.parameter_scratch.append([
    { kind: Identifier, flags: 0U, span: { start: 0, end: 1, }, },
    { kind: Identifier, flags: 0U, span: { start: 2, end: 3, }, },
    {
      kind: Identifier,
      flags: @lexer.HAS_ESCAPE,
      span: { start: 4, end: 10, },
    },
  ])
  context.parameter_slots.resize(4, { hash: 0UL, index: -1, })
  context.register_parameter(0, 5UL, 0, 3)
  context.register_parameter(1, 5UL, 0, 3)
  context.register_parameter(2, 5UL, 0, 3)
  assert_eq(context.diagnostics.length(), 1)
  assert_eq(context.diagnostics[0].code, DuplicateParameter)
  assert_eq(context.diagnostics[0].span, { start: 4, end: 10, })
  assert_eq(
    context.parameter_hash(context.parameter_scratch[0]),
    context.parameter_hash(context.parameter_scratch[2]),
  )
  assert_true(
    context.parameter_hash(context.parameter_scratch[0]) !=
    context.parameter_hash(context.parameter_scratch[1]),
  )
  context.parameter_slots.truncate(0)
  context.diagnostics.clear()
  context.validate_parameter_names(0, duplicates=true)
  assert_eq(context.parameter_slots.length(), 0)
  assert_eq(context.diagnostics.length(), 1)
  context.parameter_slots.resize(4, { hash: 0UL, index: -1, })
  context.register_parameter(0, 5UL, 0, 3)
  context.steps = context.max_steps - 1
  let stopped = try {
    context.register_parameter(1, 5UL, 0, 3)
    false
  } catch {
    ParseStop::WorkLimit => true
    _ => false
  }
  assert_true(stopped)
  assert_eq(context.steps, context.max_steps)
}
