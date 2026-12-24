///|
fn dense_formals_text() -> String {
  let text = StringBuilder()
  text.write_string("first=()=>({x:1})")
  for index in 1..<64 {
    text.write_string(",p\{index}")
  }
  text.to_string()
}

///|
test "formal names frontier is retained until owner validation and scalar slots are reused" {
  let bytes = @utf8.encode("(" + dense_formals_text() + "){}")
  let context = statement_context(bytes, source_type=Module)
  context.functions = 1
  context.new_target = true
  context.await_context = false
  context.in_parameters = true
  let baseline = context.save_state()
  let parameters = context.formal_parameters()
  assert_eq(parameters.nodes.length(), 64)
  assert_eq(context.parameter_scratch.length() - baseline.parameters, 64)
  assert_eq(context.scratch.length(), baseline.scratch)
  assert_eq(context.quasi_scratch.length(), baseline.quasi_scratch)
  context.in_parameters = false
  let body = context.function_body()
  context.validate_formals(
    parameters,
    baseline.parameters,
    body.id,
    unique=true,
  )
  assert_eq(context.parameter_slots.length(), baseline.parameter_slots)
  assert_true(context.parameter_slots.capacity() >= 128)
  let name_capacity = context.parameter_scratch.capacity()
  let slot_capacity = context.parameter_slots.capacity()
  context.parameter_scratch.truncate(baseline.parameters)
  assert_eq(context.parameter_scratch.length(), baseline.parameters)
  assert_eq(context.current.kind, Eof)
  assert_eq(context.diagnostics.length(), 0)
  let function_node = context.builder.function_expression(
    None,
    parameters.nodes,
    body.id,
    { start: 0, end: bytes.length(), },
  )
  let statement = context.builder.expression_statement(function_node, {
    start: 0,
    end: bytes.length(),
  })
  context.builder
  .finish(
    context.builder.program(context.builder.statement_list([statement]), {
      start: 0,
      end: bytes.length(),
    }),
  )
  .validate()
  println(
    "function-formals-frontier bound-names=64 name-capacity=\{name_capacity} slot-capacity=\{slot_capacity}",
  )
}

///|
test "sibling async generators restore transient lengths while reusing bounded parameter storage" {
  let text = StringBuilder()
  for index in 0..<64 {
    text.write_string(
      "async function* f\{index}(" +
      dense_formals_text() +
      "){const o={m(a=super.x){return()=>super.x;}};await using resource=seed;for await(let [x] of xs){yield x;}const fallback=async({x:p=1});}",
    )
  }
  let bytes = @utf8.encode(text.to_string())
  let context : Context = {
    ..statement_context(bytes, source_type=Module, max_depth=64),
    resource_management: Tc39V1,
    max_scratch: 1_000_000,
    max_steps: 2000000,
    preserve_parens: false,
  }
  let baseline = context.save_state()
  let statements : Array[@ast.NodeId] = []
  let mut names = 0
  let mut slots = 0
  let mut scratch = 0
  for index in 0..<64 {
    let statement = context.statement()
    statements.push(statement.id)
    assert_eq(context.diagnostics.length(), 0, msg="sibling \{index}")
    assert_eq(context.depth, baseline.depth)
    let frame = baseline.frame
    assert_eq(context.functions, frame.functions)
    assert_eq(context.new_target, frame.new_target)
    assert_eq(context.super_property, frame.super_property)
    assert_eq(context.super_call, frame.super_call)
    assert_eq(context.await_context, frame.await_context)
    assert_eq(context.yield_context, frame.yield_context)
    assert_eq(context.in_parameters, frame.in_parameters)
    assert_eq(context.strict, frame.strict)
    assert_eq(context.loops, frame.loops)
    assert_eq(context.switches, frame.switches)
    assert_eq(context.label_base, frame.label_base)
    assert_eq(context.parameter_scratch.length(), baseline.parameters)
    assert_eq(context.parameter_slots.length(), baseline.parameter_slots)
    assert_eq(context.scratch.length(), baseline.scratch)
    assert_eq(context.quasi_scratch.length(), baseline.quasi_scratch)
    assert_eq(context.labels.length(), baseline.labels)
    assert_true(context.active_checkpoints.unwrap().is_empty())
    if index == 0 {
      names = context.parameter_scratch.capacity()
      slots = context.parameter_slots.capacity()
      scratch = context.scratch.capacity()
      assert_true(names >= 65 && slots >= 128)
    } else {
      assert_eq(context.parameter_scratch.capacity(), names)
      assert_eq(context.parameter_slots.capacity(), slots)
      assert_eq(context.scratch.capacity(), scratch)
    }
  }
  assert_eq(context.current.kind, Eof)
  assert_true(context.checkpoint_nonce >= 64UL)
  assert_true(
    context.arrow_rejection_count > 0 && context.arrow_rejection_count <= 4096,
  )
  let root = context.builder.program(
    context.builder.statement_list(statements[:]),
    { start: 0, end: bytes.length(), },
  )
  let tree = context.builder.finish(root)
  tree.validate()
  println(
    "function-sibling-storage statements=64 name-capacity=\{names} slot-capacity=\{slots} scratch-capacity=\{scratch} rejected-arrows=\{context.arrow_rejection_count} checkpoints=\{context.checkpoint_nonce} work=\{context.steps} nodes=\{tree.node_count()}",
  )
}
