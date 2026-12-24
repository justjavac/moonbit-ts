///|
test "export clauses default frames and attributes rewind every shared participant" {
  let sources : Array[Bytes] = [
    b"/*lead*/export {a as 'x'} from 'm' with {type:'json',mode:'strict'};let anchor=1;",
    b"export default async function* f(a=1){yield await x;}export default class C{#x=1;static{debugger;}}",
    b"function f(a=()=>{export {a as} from 'm';}){return a;}export * as ns from 'm' with {};",
  ]
  let mut checks = 0
  for bytes in sources {
    for source_type in [SourceType::Module, Script, CommonJs] {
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
      let result = context.statement_list(
        in_block=false,
        0,
        modules=source_type == Module,
      )
      assert_true(result.body.length() > 0)
      assert_eq(context.parameter_scratch.length(), state.parameters)
      assert_eq(context.parameter_slots.length(), state.parameter_slots)
      assert_eq(context.parameter_slots[0].hash, 17UL)
      assert_eq(context.depth, 0)
      let work = context.steps
      let nonce = context.checkpoint_nonce
      context.rewind(checkpoint)
      same_parser_state(context, state)
      assert_eq(context.steps, work)
      assert_eq(context.checkpoint_nonce, nonce)
      assert_eq(context.scanner.tokens(), tokens[:])
      assert_eq(context.scanner.comments(), comments[:])
      assert_eq(context.builder.error_node({ start: 0, end: 0, }).raw(), 1U)
      checks += 1
    }
  }
  println(
    "static-export-transaction sources=3 rewinds=\{checks} shared-prefixes=\{checks}",
  )
}

///|
test "reexport attribute canonical table remains charged after grammar and rewinds to the shared prefix" {
  let text = StringBuilder()
  text.write_string("export * from 'm' with {")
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
  let checkpoint = context.checkpoint()
  let state = context.save_state()
  try context.export_declaration(true) catch {
    ParseStop::WorkLimit => ()
    error => fail("unexpected reexport attribute stop \{Repr(error)}")
  } noraise {
    _ => fail("reexport key table escaped work budget")
  }
  assert_eq(context.current.kind, Semicolon)
  assert_eq(context.parameter_scratch.length(), 128)
  assert_eq(context.parameter_slots.length(), 0)
  let work = context.steps
  context.rewind(checkpoint)
  same_parser_state(context, state)
  assert_eq(context.steps, work)
  assert_true(work <= 600)
  println(
    "static-export-key-budget parsed-attributes=128 charged-table-stops=1 rewinds=1",
  )
}
