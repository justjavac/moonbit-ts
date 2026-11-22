///|
test "function names use outer declaration or own expression Await Yield and restore every frame" {
  let mut checks = 0
  for outer_await in [false, true] {
    for outer_yield in [false, true] {
      for is_async in [false, true] {
        for is_generator in [false, true] {
          for declaration in [false, true] {
            for name in ["await", "yield"] {
              let text = "\{if is_async { "async " } else { "" }}function\{if is_generator { "*" } else { "" }} \{name}(){return 1;}"
              let context = statement_context(
                @utf8.encode(text),
                source_type=Script,
              )
              context.await_context = outer_await
              context.yield_context = outer_yield
              context.functions = 4
              context.new_target = false
              context.loops = 2
              context.switches = 3
              context.in_parameters = true
              let frame = context.save_frame()
              let parameters = context.parameter_scratch.length()
              let scratch = context.scratch.length()
              let quasis = context.quasi_scratch.length()
              let function = context.function(declaration~, is_async~)
              let invalid_name = if name == "await" {
                if declaration {
                  outer_await
                } else {
                  is_async
                }
              } else if declaration {
                outer_yield
              } else {
                is_generator
              }
              assert_eq(
                context.diagnostics.length(),
                if invalid_name {
                  1
                } else {
                  0
                },
                msg=text,
              )
              if invalid_name {
                assert_eq(context.diagnostics[0].code, InvalidBindingIdentifier)
                assert_eq(
                  context.scanner.source().slice(context.diagnostics[0].span),
                  Some(@utf8.encode(name)[:]),
                )
              }
              assert_eq(context.current.kind, Eof)
              assert_eq(context.depth, 0)
              assert_eq(context.functions, frame.functions)
              assert_eq(context.new_target, frame.new_target)
              assert_eq(context.await_context, frame.await_context)
              assert_eq(context.yield_context, frame.yield_context)
              assert_eq(context.in_parameters, frame.in_parameters)
              assert_eq(context.strict, frame.strict)
              assert_eq(context.loops, frame.loops)
              assert_eq(context.switches, frame.switches)
              assert_eq(context.label_base, frame.label_base)
              assert_eq(context.parameter_scratch.length(), parameters)
              assert_eq(context.parameter_slots.length(), 0)
              assert_eq(context.scratch.length(), scratch)
              assert_eq(context.quasi_scratch.length(), quasis)
              assert_eq(
                context.builder.flags(function.id),
                (if is_async { @ast.ASYNC } else { 0U }) |
                (if is_generator { @ast.GENERATOR } else { 0U }),
              )
              checks += 1
            }
          }
        }
      }
    }
  }
  assert_eq(checks, 64)
}

///|
test "yield operands inherit NoIn while grouped and consequent grammar islands resume In" {
  for
    (bytes, inner_in) in [
      (b"yield x in y", 0),
      (b"yield* x in y", 0),
      (b"yield x=y in z", 0),
      (b"yield x?y in z:a in b", 1),
      (b"yield (x in y) in z", 1),
      (b"yield [x in y] in z", 1),
      (b"yield await (x in y) in z", 1),
      (b"await x in y", 0),
    ] {
    for preserve_parens in [false, true] {
      for allow_in in [false, true] {
        let context = {
          ..statement_context(bytes, source_type=Script),
          preserve_parens,
        }
        context.await_context = true
        context.yield_context = true
        let base = context.scratch.length()
        let expression = context.expression(2, allow_in~)
        assert_eq(
          context.current.kind,
          if allow_in {
            Eof
          } else {
            KwIn
          },
          msg="\{Repr(bytes)}",
        )
        assert_true(
          context.diagnostics.is_empty(),
          msg="\{Repr(context.diagnostics)}",
        )
        assert_eq(context.depth, 0)
        assert_eq(context.scratch.length(), base)
        let tree = context.builder.finish(
          context.builder.program(context.builder.list([expression.id]), {
            start: 0,
            end: bytes.length(),
          }),
        )
        tree.validate()
        let mut actual = 0
        for index in 0..<tree.node_count() {
          if tree.data(@ast.NodeId::from_index(index).unwrap())
            is BinaryExpression(_, _, In) {
            actual += 1
          }
        }
        assert_eq(actual, inner_in + (if allow_in { 1 } else { 0 }))
      }
    }
  }
}

///|
test "rejected async calls rewind provisional Await Yield nodes and parameter diagnostics" {
  let bytes = b"async(a=await x,b=(yield 1),c=async function*(){yield await value;}) + z"
  let context = {
    ..statement_context(bytes, source_type=Script),
    preserve_parens: false,
  }
  context.await_context = true
  context.yield_context = true
  context.functions = 2
  context.loops = 3
  context.new_target = true
  ignore(context.scanner.peek())
  let state = context.save_state()
  let position = context.scanner.position()
  let tokens = context.scanner.tokens().to_owned()
  let comments = context.scanner.comments().to_owned()
  let work = context.steps
  assert_true(context.try_arrow(true) is NotArrow)
  same_parser_state(context, state)
  assert_eq(context.scanner.position(), position)
  assert_eq(context.scanner.tokens(), tokens[:])
  assert_eq(context.scanner.comments(), comments[:])
  assert_true(context.steps > work)
  assert_true(context.checkpoint_nonce > 0UL)
  assert_true(context.active_checkpoints.unwrap().is_empty())
  let expression = context.expression(1)
  assert_eq(context.current.kind, Eof)
  assert_true(
    context.diagnostics.is_empty(),
    msg="\{Repr(context.diagnostics)}",
  )
  let tree = context.builder.finish(
    context.builder.program(context.builder.list([expression.id]), {
      start: 0,
      end: bytes.length(),
    }),
  )
  tree.validate()
  let mut yields = 0
  let mut awaits = 0
  for index in 0..<tree.node_count() {
    let kind = tree.kind(@ast.NodeId::from_index(index).unwrap())
    if kind == YieldExpression {
      yields += 1
    }
    if kind == AwaitExpression {
      awaits += 1
    }
  }
  assert_eq(yields, 2)
  assert_eq(awaits, 2)
  assert_eq(context.parameter_scratch.length(), state.parameters)
  assert_eq(context.depth, 0)
}
