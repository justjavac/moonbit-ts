///|
test "method raw mutations rewind member function frames computed covers and all lexer AST participants" {
  let sources : Array[Bytes] = [
    b"class C extends B{constructor(a=()=>super()){super(a);}m({x}){return ()=>super.x;}}",
    b"class C{async *[key](x=()=>new.target){yield await x;}get #x(){return 1;}set #x(v){}}",
    b"class C{x=class{[name](v){return arguments;}};m(a=async()=>await x){return a;}}",
  ]
  let replacements : Array[Byte] = [b'\xff', b')', b'=', b'\n']
  let mut contexts = 0
  let mut stops = 0
  let mut total = 0
  for original in sources {
    total += original.length()
    for offset in 0..<original.length() {
      for replacement in replacements {
        let changed = original.to_array()
        changed[offset] = replacement
        let bytes = Bytes::from_array(changed)
        for source_type in [SourceType::Script, Module, CommonJs] {
          for preserve_parens in [false, true] {
            errdefer println(
              "class method fuzz source=\{Repr(original)} offset=\{offset} byte=\{replacement}",
            )
            let context : Context = {
              ..statement_context(bytes, source_type~, max_depth=32),
              preserve_parens,
              max_scratch: 1_000_000,
              max_steps: 8000,
            }
            let prefix = context.scratch[0]
            let state = context.save_state()
            let tokens = context.scanner.tokens().to_owned()
            let comments = context.scanner.comments().to_owned()
            let diagnostics = context.scanner.diagnostics().length()
            let checkpoint = context.checkpoint()
            ignore(context.statement_list(in_block=false, 0, directives=true)) catch {
              ParseStop::WorkLimit => stops += 1
              @ast.AstError::CapacityLimit => stops += 1
              error =>
                fail("unexpected method mutation parse error \{Repr(error)}")
            }
            let work = context.steps
            let nonce = context.checkpoint_nonce
            context.rewind(checkpoint)
            same_parser_state(context, state)
            assert_eq(context.steps, work)
            assert_eq(context.checkpoint_nonce, nonce)
            assert_eq(context.scanner.tokens(), tokens[:])
            assert_eq(context.scanner.comments(), comments[:])
            assert_eq(context.scanner.diagnostics().length(), diagnostics)
            assert_true(context.active_checkpoints.unwrap().is_empty())
            assert_eq(context.builder.data(prefix), @ast.NodeData::ErrorNode)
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
  assert_eq(contexts, total * 24)
  assert_eq(stops, 0)
  println(
    "class-method-transaction-fuzz sources=3 bytes=\{total} contexts=\{contexts} budget-stops=\{stops}",
  )
}
