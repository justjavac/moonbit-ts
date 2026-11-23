///|
fn same_parser_state(context : Context, state : ParserState) -> Unit raise {
  assert_eq(context.class_private_slots.length(), 0)
  assert_eq(context.current, state.current)
  assert_eq(context.depth, state.depth)
  assert_eq(context.functions, state.frame.functions)
  assert_eq(context.new_target, state.frame.new_target)
  assert_eq(context.super_property, state.frame.super_property)
  assert_eq(context.super_call, state.frame.super_call)
  assert_eq(context.await_context, state.frame.await_context)
  assert_eq(context.yield_context, state.frame.yield_context)
  assert_eq(context.in_parameters, state.frame.in_parameters)
  assert_eq(context.class_initializer.id(), state.frame.class_initializer.id())
  assert_eq(context.strict, state.frame.strict)
  assert_eq(context.loops, state.frame.loops)
  assert_eq(context.switches, state.frame.switches)
  assert_eq(context.label_base, state.frame.label_base)
  assert_eq(context.diagnostics.length(), state.diagnostics)
  assert_eq(context.scratch.length(), state.scratch)
  assert_eq(context.quasi_scratch.length(), state.quasi_scratch)
  assert_eq(context.labels.length(), state.labels)
  assert_eq(context.legacy_directives.length(), state.legacy_directives)
  assert_eq(context.parameter_scratch.length(), state.parameters)
  assert_eq(context.parameter_slots.length(), state.parameter_slots)
  assert_eq(context.groups.length(), state.groups)
  assert_eq(context.rest_commas.length(), state.rest_commas)
  assert_eq(context.cover_errors.length(), state.cover_errors)
  if state.groups > 0 {
    let actual = context.groups.last().unwrap()
    assert_eq(actual.id.raw(), state.last_group_id)
    assert_eq(actual.span, state.last_group_span)
  }
}

///|
test "failed arrow candidates restore all parser frames tables and lexer output" {
  let bytes = b"async({x:a=1},[b,,...rest],c=function(inner=2){'use strict';return /a/z;},d=`x${(p,q)}`) + z"
  let context = {
    ..statement_context(bytes, source_type=Script),
    preserve_parens: false,
  }
  context.functions = 3
  context.new_target = true
  context.await_context = true
  context.yield_context = true
  context.in_parameters = true
  context.loops = 4
  context.switches = 2
  context.labels.push({
    span: { start: 1, end: 2, },
    escaped: false,
    iteration: true,
  })
  context.legacy_directives.push({ start: 0, end: 1, })
  context.parameter_scratch.push(context.current)
  context.parameter_slots.push({ hash: 7UL, index: 0, })
  let sentinel = context.scratch[0]
  context.groups.push({ id: sentinel, span: { start: 0, end: 1, }, })
  context.rest_commas.push(sentinel)
  context.cover_errors.push({
    owner: @ast.NULL_NODE,
    site: sentinel,
    code: DuplicateProto,
  })
  context.diagnostics.push(
    @diagnostics.Diagnostic(UnexpectedToken, { start: 0, end: 0, }, parameters=[
      Text("retained payload"),
    ]),
  )
  ignore(context.scanner.peek())
  let state = context.save_state()
  let position = context.scanner.position()
  let goal = context.scanner.current_goal()
  let tokens = context.scanner.tokens().to_owned()
  let comments = context.scanner.comments().to_owned()
  let diagnostic_count = context.scanner.diagnostics().length()
  let work = context.steps
  assert_true(context.try_arrow(true) is NotArrow)
  same_parser_state(context, state)
  assert_eq(context.scanner.position(), position)
  assert_eq(context.scanner.current_goal(), goal)
  assert_eq(context.scanner.tokens(), tokens[:])
  assert_eq(context.scanner.comments(), comments[:])
  assert_eq(context.scanner.diagnostics().length(), diagnostic_count)
  assert_eq(
    context.diagnostics[0].parameters()[0],
    @diagnostics.Parameter::Text("retained payload"),
  )
  assert_eq(context.parameter_slots[0].hash, 7UL)
  assert_eq(context.parameter_slots[0].index, 0)
  assert_true(context.steps > work)
  assert_true(context.checkpoint_nonce > 0UL)
  assert_true(context.active_checkpoints.unwrap().is_empty())
  assert_true(context.rejected_arrows is Some(_))
  let next = context.builder.error_node({ start: 0, end: 0, })
  assert_eq(next.raw(), 1U)
  let tree = context.builder.finish(
    context.builder.program(context.builder.list([next]), {
      start: 0,
      end: bytes.length(),
    }),
  )
  tree.validate()
}

///|
test "parser rewind consumes nested handles without rolling back work or nonces" {
  let context = statement_context(b"(a,b) + c", source_type=Script)
  let state = context.save_state()
  let outer = context.checkpoint()
  context.advance()
  let inner = context.checkpoint()
  context.advance()
  context.strict = true
  context.new_target = true
  context.scratch.push(context.builder.identifier({ start: 1, end: 2, }))
  let work = context.steps
  let nonce = context.checkpoint_nonce
  context.rewind(outer)
  same_parser_state(context, state)
  assert_eq(context.steps, work)
  assert_eq(context.checkpoint_nonce, nonce)
  let replacement = context.checkpoint()
  try context.commit(inner) catch {
    ParserCheckpointError::Expired => ()
    _ => fail("wrong discarded parser checkpoint error")
  } noraise {
    _ => fail("reused discarded parser checkpoint")
  }
  try context.rewind(outer) catch {
    ParserCheckpointError::Expired => ()
    _ => fail("wrong parser ABA checkpoint error")
  } noraise {
    _ => fail("parser checkpoint ABA reuse")
  }
  context.commit(replacement)
  assert_true(context.active_checkpoints.unwrap().is_empty())
}

///|
test "composite checkpoint preflights every owner before any partial restoration" {
  let context = statement_context(b"(a)", source_type=Script)
  let other = statement_context(b"(a)", source_type=Script)
  let foreign = other.checkpoint()
  let checkpoint = context.checkpoint()
  context.advance()
  try context.rewind(foreign) catch {
    ParserCheckpointError::ForeignContext => ()
    _ => fail("wrong composite owner error")
  } noraise {
    _ => fail("accepted foreign composite owner")
  }
  assert_eq(context.current.kind, Identifier)
  context.builder.rewind(checkpoint.ast)
  let position = context.scanner.position()
  try context.rewind(checkpoint) catch {
    @ast.CheckpointError::Expired => ()
    _ => fail("wrong stale AST participant error")
  } noraise {
    _ => fail("accepted partially expired composite checkpoint")
  }
  assert_eq(context.scanner.position(), position)
  assert_eq(context.current.kind, Identifier)
  context.scanner.preflight_checkpoint(checkpoint.lexer, latest=true)
  context.scanner.rewind(checkpoint.lexer)
  other.rewind(foreign)

  let context = statement_context(b"(a)", source_type=Script)
  let outer = context.checkpoint()
  let inner = context.checkpoint()
  try context.commit(outer) catch {
    ParserCheckpointError::NotLatest => ()
    _ => fail("wrong composite latest rule")
  } noraise {
    _ => fail("committed non-latest composite checkpoint")
  }
  context.scanner.preflight_checkpoint(inner.lexer, latest=true)
  context.builder.preflight_checkpoint(inner.ast, latest=true)
  context.scanner.rewind(inner.lexer)
  try context.commit(inner) catch {
    @lexer.CheckpointError::Expired => ()
    _ => fail("wrong expired lexical participant error")
  } noraise {
    _ => fail("partially committed a composite checkpoint")
  }
  context.builder.preflight_checkpoint(inner.ast, latest=true)
  context.builder.rewind(inner.ast)
  context.rewind(outer)
}

///|
test "arrow rejection keys separate source grammar permissions and lexical goals" {
  let context = statement_context(b"(a=1) + b", source_type=Script)
  let baseline = context.arrow_key(true)
  context.reject_arrow(baseline)
  assert_true(context.arrow_rejected(baseline))
  assert_false(context.arrow_rejected(context.arrow_key(false)))
  context.strict = true
  assert_false(context.arrow_rejected(context.arrow_key(true)))
  context.strict = false
  context.await_context = true
  assert_false(context.arrow_rejected(context.arrow_key(true)))
  context.await_context = false
  context.yield_context = true
  assert_false(context.arrow_rejected(context.arrow_key(true)))
  context.yield_context = false
  context.in_parameters = true
  assert_false(context.arrow_rejected(context.arrow_key(true)))
  context.in_parameters = false
  context.functions = 1
  assert_false(context.arrow_rejected(context.arrow_key(true)))
  context.functions = 0
  context.new_target = true
  assert_false(context.arrow_rejected(context.arrow_key(true)))
  context.new_target = false
  context.class_initializer = Field
  assert_false(context.arrow_rejected(context.arrow_key(true)))
  context.class_initializer = None
  for lang in [Lang::Jsx, TypeScript, Tsx] {
    let changed : Context = { ..context, lang, }
    assert_false(changed.arrow_rejected(changed.arrow_key(true)))
  }
  for source_type in [SourceType::Module, CommonJs] {
    let changed : Context = { ..context, source_type, }
    assert_false(changed.arrow_rejected(changed.arrow_key(true)))
  }
  let changed : Context = { ..context, resource_management: Tc39V1, }
  assert_false(changed.arrow_rejected(changed.arrow_key(true)))
  for
    goal in [
      @lexer.LexicalGoal::RegExp,
      TemplateTail,
      RegExpOrTemplateTail,
      JsxTag,
      JsxText,
      JsxAttribute,
    ] {
    let checkpoint = context.scanner.checkpoint()
    ignore(context.scanner.peek(goal~))
    assert_false(context.arrow_rejected(context.arrow_key(true)))
    context.scanner.rewind(checkpoint)
  }
  assert_true(context.arrow_rejected(baseline))
  let checkpoint = context.checkpoint()
  context.advance()
  let inner_key = context.arrow_key(true)
  context.reject_arrow(inner_key)
  context.rewind(checkpoint)
  assert_true(context.arrow_rejected(inner_key))
}

///|
test "checkpoint exhaustion and speculative budget stops retain owning valid state" {
  let context = statement_context(
    b"async({x:a=1},b=2) + value",
    source_type=Script,
  )
  let state = context.save_state()
  context.steps = context.max_steps - 8
  try context.try_arrow(true) catch {
    ParseStop::WorkLimit => ()
    _ => fail("wrong speculative work budget stop")
  } noraise {
    _ => fail("ignored speculative work budget")
  }
  same_parser_state(context, state)
  assert_true(context.steps >= context.max_steps - 8)
  context.checkpoint_nonce = 0xffffffffffffffffUL
  context.steps = 0
  try context.checkpoint() catch {
    ParseStop::WorkLimit => ()
    _ => fail("wrong parser nonce exhaustion error")
  } noraise {
    _ => fail("wrapped parser checkpoint nonce")
  }
  assert_eq(context.checkpoint_nonce, 0xffffffffffffffffUL)
  let context = statement_context(b"a", source_type=Script)
  let source = context.scanner.source()
  let context = { ..context, builder: @ast.Builder(source, max_checkpoints=0), }
  try context.checkpoint() catch {
    ParseStop::WorkLimit => ()
    _ => fail("wrong disabled AST transaction error")
  } noraise {
    _ => fail("began disabled AST participant")
  }
  let lexer = context.scanner.checkpoint()
  context.scanner.commit(lexer)
}
