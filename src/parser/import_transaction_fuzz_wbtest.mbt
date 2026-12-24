///|
test "raw import mutations and speculative nested bodies rewind every parser AST and scanner participant" {
  let originals : Array[Bytes] = [
    b"import d,{a as b,'x-y' as c} from 'm' with {type:'json',mode:'strict'};debugger;",
    b"import 'm' with {type:'x','t\\u0079pe':'y'};const f=async()=>import('n');",
    b"function f(a=()=>{import {a as} from 'm';}){return a;}import 'x' with {};",
  ]
  let replacements : Array[Byte] = [b'\xff', b'}', b'=', b'\n']
  let mut contexts = 0
  let mut stops = 0
  let mut bytes_total = 0
  for original in originals {
    bytes_total += original.length()
    for offset in 0..<original.length() {
      for replacement in replacements {
        let changed = original.to_array()
        changed[offset] = replacement
        let bytes = Bytes::from_array(changed)
        for source_type in [SourceType::Script, Module, CommonJs] {
          for preserve_parens in [false, true] {
            errdefer println(
              "import transaction mutation offset=\{offset} byte=\{replacement} original=\{Repr(original)}",
            )
            let context : Context = {
              ..statement_context(bytes, source_type~, max_depth=32),
              preserve_parens,
              max_scratch: 1_000_000,
              max_steps: 10000,
            }
            let state = context.save_state()
            let tokens = context.scanner.tokens().to_owned()
            let comments = context.scanner.comments().to_owned()
            let lexical_diagnostics = context.scanner.diagnostics().length()
            let checkpoint = context.checkpoint()
            ignore(
              context.statement_list(
                in_block=false,
                0,
                modules=source_type == Module,
              ),
            ) catch {
              ParseStop::WorkLimit | @ast.AstError::CapacityLimit => stops += 1
              error => fail("unexpected mutated import failure \{Repr(error)}")
            }
            let work = context.steps
            let nonce = context.checkpoint_nonce
            context.rewind(checkpoint)
            same_parser_state(context, state)
            assert_eq(context.steps, work)
            assert_eq(context.checkpoint_nonce, nonce)
            assert_eq(context.scanner.tokens(), tokens[:])
            assert_eq(context.scanner.comments(), comments[:])
            assert_eq(
              context.scanner.diagnostics().length(),
              lexical_diagnostics,
            )
            let next = context.builder.error_node({ start: 0, end: 0, })
            assert_eq(next.raw(), 1U)
            context.builder
            .finish(
              context.builder.program(
                context.builder.list([]),
                { start: 0, end: bytes.length(), },
                source_type~,
              ),
            )
            .validate()
            contexts += 1
          }
        }
      }
    }
  }
  assert_eq(contexts, bytes_total * 24)
  println(
    "static-import-transaction-fuzz sources=3 bytes=\{bytes_total} contexts=\{contexts} budget-stops=\{stops}",
  )
}
