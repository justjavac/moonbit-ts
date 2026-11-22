///|
test "arrow headers resume In while expression bodies inherit their caller permission" {
  for
    (bytes, header_in) in [
      (b"x=>x in y", 0),
      (b"(x=a in b)=>x in y", 1),
      (b"async(x=a in b)=>x in y", 1),
      (b"x=>(x in y) in z", 1),
    ] {
    for preserve_parens in [false, true] {
      for allow_in in [false, true] {
        let (tree, expression, token, diagnostics) = expression_prefix(
          bytes,
          allow_in~,
          preserve_parens~,
        )
        assert_true(diagnostics.is_empty(), msg="\{Repr(bytes)}")
        assert_true(
          tree.data(expression.id) is ArrowFunctionExpression(_, _, _, _, true),
        )
        assert_eq(token.kind, if allow_in { Eof } else { KwIn })
        let mut count = 0
        for index in 0..<tree.node_count() {
          if tree.data(@ast.NodeId::from_index(index).unwrap())
            is BinaryExpression(_, _, In) {
            count += 1
          }
        }
        assert_eq(count, header_in + (if allow_in { 1 } else { 0 }))
      }
    }
  }
}

///|
test "arrows inherit header await yield and lexical new target but reset their body" {
  let context = statement_context(
    b"(yield)=>{const f=()=>await;return new.target;}",
    source_type=Script,
  )
  context.await_context = true
  context.yield_context = true
  context.new_target = false
  context.functions = 3
  context.loops = 2
  context.switches = 4
  let state = context.save_state()
  let result = context.expression(1)
  assert_true(
    context.builder.data(result.id)
    is ArrowFunctionExpression(_, _, _, _, false),
  )
  assert_eq(context.current.kind, Eof)
  assert_eq(context.functions, state.frame.functions)
  assert_eq(context.new_target, state.frame.new_target)
  assert_eq(context.await_context, state.frame.await_context)
  assert_eq(context.yield_context, state.frame.yield_context)
  assert_eq(context.in_parameters, state.frame.in_parameters)
  assert_eq(context.loops, state.frame.loops)
  assert_eq(context.switches, state.frame.switches)
  assert_true(context.diagnostics.any(d => d.code == InvalidBindingIdentifier))
  assert_true(context.diagnostics.any(d => d.code == InvalidMetaProperty))
  assert_eq(context.depth, 0)
}

///|
test "ordinary function expression names reset await yield and declarations use the caller" {
  for declaration in [false, true] {
    let context = statement_context(
      b"function await(yield){return await+yield;}",
      source_type=Script,
    )
    context.await_context = true
    context.yield_context = true
    ignore(context.function(declaration~))
    assert_eq(context.current.kind, Eof)
    assert_true(context.await_context)
    assert_true(context.yield_context)
    assert_eq(context.diagnostics.length(), if declaration { 1 } else { 0 })
    if declaration {
      assert_eq(context.diagnostics[0].code, InvalidBindingIdentifier)
    }
  }
}
