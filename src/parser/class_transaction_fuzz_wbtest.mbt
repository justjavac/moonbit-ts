///|
test "mutated class heritage member recovery and nested covers rewind every participant" {
  let sources : Array[Bytes] = [
    b"class A extends (async({x:()=>class{}})+tail){}", b"const C=class extends (function f(a=class{}){return a;}){};",
    b"class A{field=`x${class extends Base{}}`;m(){return ()=>new.target;}}debugger;",
  ]
  let replacements : Array[Byte] = [b'\xff', b')', b'=', b'\n']
  let mut contexts = 0
  let mut stops = 0
  let mut bytes_total = 0
  for original in sources {
    bytes_total += original.length()
    for offset in 0..<original.length() {
      for replacement in replacements {
        let changed = original.to_array()
        changed[offset] = replacement
        let bytes = Bytes::from_array(changed)
        for source_type in [SourceType::Script, Module, CommonJs] {
          for preserve_parens in [false, true] {
            errdefer println(
              "class transaction fuzz offset=\{offset} replacement=\{replacement} source=\{Repr(original)}",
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
              error => fail("unexpected class parse failure \{Repr(error)}")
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
  assert_eq(contexts, bytes_total * 4 * 3 * 2)
  println(
    "class-header-transaction-fuzz sources=3 bytes=\{bytes_total} contexts=\{contexts} budget-stops=\{stops}",
  )
}
