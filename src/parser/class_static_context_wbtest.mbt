///|
test "private hash collisions compare canonical names before reporting duplicates" {
  let context = statement_context(b"#x;#y;", source_type=Script)
  let x = context.builder.private_identifier({ start: 0, end: 2, })
  let y = context.builder.private_identifier({ start: 3, end: 5, })
  let hash = (0xcbf29ce484222325UL ^ 120UL) * 0x100000001b3UL
  context.class_private_slots.resize(8, { hash: 0UL, key: x, bits: 0U, })
  let offset = (hash & 7UL).to_int()
  context.class_private_slots[offset] = { hash, key: y, bits: 1U, }
  assert_false(
    context.register_class_private({ hash: 0UL, key: x, bits: 1U, }, 7),
  )
  assert_true(context.diagnostics.is_empty())
  assert_eq(context.class_private_slots[(offset + 1) & 7].key, x)
  assert_true(
    context.register_class_private({ hash: 0UL, key: x, bits: 1U, }, 7),
  )
  assert_eq(context.diagnostics.length(), 1)
  assert_eq(context.diagnostics[0].code, DuplicatePrivateName)
  context.class_private_slots.truncate(0)
}

///|
test "static blocks restore every caller frame and private table is empty at checkpoints" {
  let mut checks = 0
  for bits in 0..<128 {
    for initializer in [ClassInitializer::None, Field, Static] {
      let context = statement_context(
        b"class C{#x;#y;static{this.x=new.target;this.y=()=>super.value;this.f=async()=>await value;while(x){break;}const D=class{#x;#y;};}get #p(){return 1;}set #p(v){}}tail;",
        source_type=CommonJs,
      )
      context.strict = (bits & 1) != 0
      context.await_context = (bits & 2) != 0
      context.yield_context = (bits & 4) != 0
      context.new_target = (bits & 8) != 0
      context.super_property = (bits & 16) != 0
      context.super_call = (bits & 32) != 0
      context.in_parameters = (bits & 64) != 0
      context.class_initializer = initializer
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
      ignore(context.class_definition(declaration=true))
      assert_true(
        context.diagnostics.is_empty(),
        msg="\{Repr(context.diagnostics)}",
      )
      assert_eq(context.class_private_slots.length(), 0)
      assert_true(context.class_private_slots.capacity() >= 8)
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
      checks += 1
    }
  }
  println("class-static-frames combinations=\{checks} checkpoints=\{checks}")
}

///|
test "static work stops restore frames and private table is cleared on validation errors" {
  for limit in [0, 3, 12, 24, 48] {
    let context : Context = {
      ..statement_context(
        b"static{const f=async()=>await value;const D=class{#x;#y;};while(x){break;}}",
        source_type=CommonJs,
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
    context.class_initializer = Field
    context.parameter_scratch.push(context.current)
    context.parameter_slots.push({ hash: 11UL, index: 0, })
    let state = context.save_state()
    try context.class_static_block() catch {
      ParseStop::WorkLimit => ()
      error => fail("unexpected static work error \{Repr(error)}")
    } noraise {
      _ => fail("static block did not exhaust work")
    }
    same_class_frame(context, state.frame)
    assert_eq(context.depth, state.depth)
    assert_eq(context.scratch.length(), state.scratch)
    assert_eq(context.quasi_scratch.length(), state.quasi_scratch)
    assert_eq(context.labels.length(), state.labels)
    assert_eq(context.parameter_scratch.length(), state.parameters)
    assert_eq(context.parameter_slots.length(), state.parameter_slots)
    assert_eq(context.class_private_slots.length(), 0)
  }
  for limit in [10, 14, 15] {
    let context : Context = {
      ..statement_context(b"#x;#y;#z;", source_type=Script),
      max_scratch: 1_000_000,
      max_steps: limit,
    }
    let fields : Array[@ast.NodeId] = []
    for start in [0, 3, 6] {
      let span : @source.Span = { start, end: start + 2, }
      let key = context.builder.private_identifier(span)
      fields.push(context.builder.property_definition(key, None, span))
    }
    let members = context.builder.list(fields[:])
    try context.validate_class_private(members, 3) catch {
      ParseStop::WorkLimit => ()
      error => fail("unexpected private table work error \{Repr(error)}")
    } noraise {
      _ => fail("private table did not exhaust work")
    }
    assert_eq(context.class_private_slots.length(), 0)
    assert_true(context.class_private_slots.capacity() >= 8)
  }
}

///|
test "arrow rejection identity distinguishes field static and CommonJS return boundaries" {
  let context = statement_context(b"async(x)", source_type=CommonJs)
  context.functions = 0
  let none = context.arrow_key(true)
  context.class_initializer = Field
  let field = context.arrow_key(true)
  context.class_initializer = Static
  let block = context.arrow_key(true)
  assert_true(none != field && field != block && none != block)
  assert_eq(none.context & (1U << 12), 1U << 12)
  assert_eq(field.context & (1U << 12), 1U << 12)
  assert_eq(block.context & (1U << 12), 0U)
  assert_eq((field.context >> 17) & 3U, 1U)
  assert_eq((block.context >> 17) & 3U, 2U)
  context.reject_arrow(field)
  assert_false(context.arrow_rejected(block))
  context.functions = 1
  assert_true(context.return_allowed())
  assert_true(context.arrow_key(true) != block)
}
