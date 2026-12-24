///|
test "raw export mutations rewind parser AST frames source goals and scanner participants" {
  let originals : Array[Bytes] = [
    b"export {a as 'x'} from 'm' with {type:'json',mode:'strict'};debugger;", b"export default async function* f(a=1){yield await x;}export default class C{#x=1;static{debugger;}}",
    b"function f(a=()=>{export {a as} from 'm';}){return a;}export * as ns from 'x' with {};",
  ]
  let replacements : Array[Byte] = [b'\xff', b'}', b'=', b'\n']
  let mut contexts = 0
  let mut stops = 0
  let mut total = 0
  for original in originals {
    total += original.length()
    for offset in 0..<original.length() {
      for replacement in replacements {
        let changed = original.to_array()
        changed[offset] = replacement
        let bytes = Bytes::from_array(changed)
        for source_type in [SourceType::Script, Module, CommonJs] {
          for preserve_parens in [false, true] {
            errdefer println(
              "export mutation offset=\{offset} byte=\{replacement} original=\{Repr(original)}",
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
            let lexical = context.scanner.diagnostics().length()
            let checkpoint = context.checkpoint()
            ignore(
              context.statement_list(
                in_block=false,
                0,
                modules=source_type == Module,
              ),
            ) catch {
              ParseStop::WorkLimit | @ast.AstError::CapacityLimit => stops += 1
              error => fail("unexpected mutated export failure \{Repr(error)}")
            }
            let work = context.steps
            let nonce = context.checkpoint_nonce
            context.rewind(checkpoint)
            same_parser_state(context, state)
            assert_eq(context.steps, work)
            assert_eq(context.checkpoint_nonce, nonce)
            assert_eq(context.scanner.tokens(), tokens[:])
            assert_eq(context.scanner.comments(), comments[:])
            assert_eq(context.scanner.diagnostics().length(), lexical)
            assert_eq(
              context.builder.error_node({ start: 0, end: 0, }).raw(),
              1U,
            )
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
  assert_eq(contexts, total * 24)
  println(
    "static-export-transaction-fuzz sources=3 bytes=\{total} contexts=\{contexts} budget-stops=\{stops}",
  )
}
