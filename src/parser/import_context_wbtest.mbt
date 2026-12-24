///|
test "import clauses and attributes restore shared scratch slots frames lexer tables and new extras on rewind" {
  let sources : Array[Bytes] = [
    b"/*lead*/import d,{a as b,'x-y' as c} from 'm' with {type:'json',mode:'strict'};let anchor=1;",
    b"import 'm' with {type:'x','t\\u0079pe':'y'};class C{static{import 'n';}}debugger;",
    b"function f(a=()=>{import {a as} from 'm';}){return a;}import 'x' with {};",
  ]
  let mut checks = 0
  for bytes in sources {
    for source_type in [SourceType::Script, Module, CommonJs] {
      let context = statement_context(bytes, source_type~)
      context.parameter_scratch.push({
        kind: Identifier,
        flags: 0U,
        span: { start: 0, end: 0, },
      })
      context.parameter_slots.push({ hash: 17UL, index: 0, })
      let state = context.save_state()
      let tokens = context.scanner.tokens().to_owned()
      let comments = context.scanner.comments().to_owned()
      let checkpoint = context.checkpoint()
      let items = context.statement_list(
        in_block=false,
        0,
        modules=source_type == Module,
      )
      assert_true(items.body.length() > 0)
      assert_eq(context.parameter_scratch.length(), state.parameters)
      assert_eq(context.parameter_slots.length(), state.parameter_slots)
      assert_eq(context.parameter_slots[0].hash, 17UL)
      assert_eq(context.parameter_slots[0].index, 0)
      assert_eq(context.depth, 0)
      let work = context.steps
      let nonce = context.checkpoint_nonce
      context.rewind(checkpoint)
      same_parser_state(context, state)
      assert_eq(context.steps, work)
      assert_eq(context.checkpoint_nonce, nonce)
      assert_eq(context.scanner.tokens(), tokens[:])
      assert_eq(context.scanner.comments(), comments[:])
      let next = context.builder.error_node({ start: 0, end: 0, })
      assert_eq(next.raw(), 1U)
      checks += 1
    }
  }
  assert_eq(checks, 9)
  println("static-import-transaction sources=3 rewinds=9 shared-prefixes=9")
}

///|
test "canonical attribute lookup collisions compare actual units and charge duplicate work monotonically" {
  let bytes = b"type other '\\u0074ype' '\\uD800' '\\u{D800}'"
  let context = statement_context(bytes)
  let type_token = context.current
  context.advance()
  let other = context.current
  context.advance()
  let quoted_type = context.current
  context.advance()
  let surrogate = context.current
  context.advance()
  let other_surrogate = context.current
  assert_true(context.module_key_equal(type_token, quoted_type))
  assert_false(context.module_key_equal(type_token, other))
  assert_true(context.module_key_equal(surrogate, other_surrogate))
  let first = context.module_key(type_token)
  let second = context.module_key(quoted_type)
  assert_eq(context.module_key_hash(first), context.module_key_hash(second))
  let before = context.steps
  context.parameter_scratch.push(type_token)
  context.parameter_scratch.push(other)
  context.parameter_scratch.push(quoted_type)
  context.validate_import_attribute_keys(0)
  assert_eq(context.diagnostics.length(), 1)
  assert_eq(context.diagnostics[0].code, DuplicateImportAttribute)
  assert_eq(context.diagnostics[0].span, quoted_type.span)
  assert_true(context.steps > before)
  assert_eq(context.parameter_slots.length(), 0)
  println(
    "static-import-key-table canonical-equality-checks=3 hash-checks=1 duplicate-anchors=1",
  )
}

///|
test "attribute table work can stop after complete grammar without hiding behind token-count budget" {
  let text = StringBuilder()
  text.write_string("import 'm' with {")
  for index in 0..<128 {
    if index > 0 {
      text.write_string(",")
    }
    text.write_string("key\{index}:'value'")
  }
  text.write_string("};")
  let context : Context = {
    ..statement_context(@utf8.encode(text.to_string())),
    max_scratch: 1_000_000,
    max_steps: 600,
  }
  try context.import_declaration(true) catch {
    ParseStop::WorkLimit => ()
    error => fail("unexpected attribute table work stop \{Repr(error)}")
  } noraise {
    _ => fail("attribute table work escaped its explicit budget")
  }
  assert_eq(context.current.kind, Semicolon)
  assert_eq(context.parameter_scratch.length(), 128)
  assert_eq(context.parameter_slots.length(), 0)
  assert_true(context.steps <= 600)
  println(
    "static-import-key-budget parsed-attributes=128 charged-table-stops=1",
  )
}
