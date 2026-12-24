///|
test "mutated function covers and resource branches rewind every participant and keep older prefix" {
  let sources : Array[Bytes] = [
    b"async({x:a=()=>({y:1})},b=function*(){yield /x/g;}) + tail;", b"async([a,,...r],b=async()=>{await using v=src;return v;}) + tail;",
    b"const o={async m(a=super.x){await using v=src;for await(let [x] of xs){return()=>super.x;}}};",
  ]
  let replacements : Array[Byte] = [b'\xff', b')', b'=', b'\n']
  let mut contexts = 0
  let mut stops = 0
  let mut bytes_total = 0
  for original in sources {
    bytes_total += original.length()
    for offset in 0..<original.length() {
      for replacement in replacements {
        let mutable_bytes = original.to_array()
        mutable_bytes[offset] = replacement
        let bytes = Bytes::from_array(mutable_bytes)
        for source_type in [SourceType::Script, Module, CommonJs] {
          for preserve_parens in [false, true] {
            errdefer println(
              "function transaction fuzz offset=\{offset} replacement=\{replacement} goal=\{Repr(source_type)} parens=\{preserve_parens} source=\{Repr(original)}",
            )
            let context : Context = {
              ..statement_context(bytes, source_type~, max_depth=32),
              resource_management: Tc39V1,
              preserve_parens,
              max_scratch: 1_000_000,
              max_steps: 8000,
            }
            let prefix = context.scratch[0]
            let state = context.save_state()
            let token_table = context.scanner.tokens().to_owned()
            let comments = context.scanner.comments().to_owned()
            let lexer_diagnostics = context.scanner.diagnostics().length()
            let checkpoint = context.checkpoint()
            ignore(context.statement_list(in_block=false, 0, directives=true)) catch {
              ParseStop::WorkLimit => stops += 1
              @ast.AstError::CapacityLimit => stops += 1
              error => fail("unexpected direct parse failure: \{Repr(error)}")
            }
            let charged = context.steps
            let nonce = context.checkpoint_nonce
            context.rewind(checkpoint)
            same_parser_state(context, state)
            assert_eq(context.steps, charged)
            assert_eq(context.checkpoint_nonce, nonce)
            assert_eq(context.scanner.tokens(), token_table[:])
            assert_eq(context.scanner.comments(), comments[:])
            assert_eq(context.scanner.diagnostics().length(), lexer_diagnostics)
            assert_true(context.active_checkpoints.unwrap().is_empty())
            assert_eq(context.builder.data(prefix), @ast.NodeData::ErrorNode)
            assert_eq(context.builder.span(prefix), { start: 0, end: 0, })
            let next = context.builder.error_node({ start: 0, end: 0, })
            assert_eq(next.raw(), 1U)
            context.builder
            .finish(
              context.builder.program(
                context.builder.statement_list([prefix, next]),
                { start: 0, end: bytes.length(), },
              ),
            )
            .validate()
            contexts += 1
          }
        }
      }
    }
  }
  assert_eq(contexts, bytes_total * 4 * 3 * 2)
  println(
    "function-transaction-fuzz sources=3 bytes=\{bytes_total} contexts=\{contexts} budget-stops=\{stops}",
  )
}
