///|
test "phased imports meta and legacy assertion raw mutations restore all native transaction participants" {
  let sources : Array[Bytes] = [
    b"import source from from 'm';import.defer('n',opts);import 'j' assert {type:'json'};debugger;",
    b"function f(a=()=>import.source(import.meta)){return import.defer(new.target);}import defer * as ns from 'm' with {};",
  ]
  let replacements : Array[Byte] = [b'\xff', b'}', b'=', b'\n']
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
        for source_type in [SourceType::Module, Script, CommonJs] {
          for source_phase in [SourcePhaseImports::Tc39V1, YukuV1] {
            for preserve_parens in [false, true] {
              errdefer println(
                "module transaction offset=\{offset} byte=\{replacement} original=\{Repr(original)}",
              )
              let context : Context = {
                ..statement_context(bytes, source_type~, max_depth=32),
                source_phase,
                deferred_imports: Tc39V1,
                import_assertions: Legacy2021,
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
                ParseStop::WorkLimit | @ast.AstError::CapacityLimit =>
                  stops += 1
                error =>
                  fail(
                    "mutated module parser failed structurally \{Repr(error)}",
                  )
              }
              let work = context.steps
              let nonce = context.checkpoint_nonce
              context.rewind(checkpoint)
              same_parser_state(context, state)
              assert_eq(context.scanner.tokens(), tokens[:])
              assert_eq(context.scanner.comments(), comments[:])
              assert_eq(
                context.scanner.diagnostics().length(),
                lexical_diagnostics,
              )
              assert_eq(context.steps, work)
              assert_eq(context.checkpoint_nonce, nonce)
              assert_eq(context.source_phase, source_phase)
              assert_eq(context.deferred_imports, Tc39V1)
              assert_eq(context.import_assertions, Legacy2021)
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
  }
  assert_eq(contexts, bytes_total * 48)
  assert_eq(stops, 0)
  println(
    "module-transaction-fuzz sources=2 bytes=\{bytes_total} contexts=\{contexts} stops=\{stops}",
  )
}
