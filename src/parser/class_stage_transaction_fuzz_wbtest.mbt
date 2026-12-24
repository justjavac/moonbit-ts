///|
test "whole class stage raw mutations rewind private tables frames covers and scanner ownership" {
  let sources : Array[Bytes] = [
    b"for(let C=class extends Base{#x;#y;constructor(a=()=>super.x){super(a());}static{this.y=new.target;}m(){return super.x;}};;){}",
    b"async function f(a=class{static/*\n*/async #m(){return await v;}get #x(){return 1;}set #x(v){}}){class C{[await key]=v;x=()=>new.target;}await using x=v;}",
    b"function* f(){class C extends (yield base){#x;#\\u0078;static{const q=`${v}`;arguments;return;}}yield v;}",
  ]
  let replacements : Array[Byte] = [b'\xff', b')', b'=', b'\n']
  let mut checks = 0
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
            for resource_management in [ResourceManagement::Disabled, Tc39V1] {
              errdefer println(
                "class stage fuzz input=\{Repr(original)} offset=\{offset} replacement=\{replacement}",
              )
              let context : Context = {
                ..statement_context(bytes, source_type~, max_depth=32),
                preserve_parens,
                resource_management,
                max_scratch: 1_000_000,
                max_steps: 16000,
              }
              let prefix = context.scratch[0]
              let state = context.save_state()
              let tokens = context.scanner.tokens().to_owned()
              let comments = context.scanner.comments().to_owned()
              let diagnostics = context.scanner.diagnostics().length()
              assert_eq(context.class_private_slots.length(), 0)
              let checkpoint = context.checkpoint()
              ignore(context.statement_list(in_block=false, 0, directives=true)) catch {
                ParseStop::WorkLimit | @ast.AstError::CapacityLimit =>
                  stops += 1
                error =>
                  fail("unexpected class stage parse error \{Repr(error)}")
              }
              let work = context.steps
              let nonce = context.checkpoint_nonce
              assert_eq(context.class_private_slots.length(), 0)
              context.rewind(checkpoint)
              same_parser_state(context, state)
              assert_eq(context.steps, work)
              assert_eq(context.checkpoint_nonce, nonce)
              assert_eq(context.class_private_slots.length(), 0)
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
              checks += 1
            }
          }
        }
      }
    }
  }
  assert_eq(checks, total * 48)
  assert_eq(stops, 0)
  println(
    "class-stage-transaction-fuzz sources=3 bytes=\{total} contexts=\{checks} budget-stops=\{stops}",
  )
}
