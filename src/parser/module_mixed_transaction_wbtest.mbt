///|
test "whole mixed module byte mutations rewind all native participants and charged state" {
  let sources : Array[Bytes] = [
    b"/*lead*/import data from 'm';export {data as alias};export * as ns from 'n';function f(a=()=>import(new.target)){return import.meta;}class C{field=import(new.target);static{import('s');}}debugger;",
    b"export default function(){return ()=>import.meta;}import source phase from 'm';import defer * as ns from 'n';import 'j' assert {};class C extends Base{field=import.source(new.target);method(){return ()=>import.defer(super.value);}}async(import.source('m'));",
  ]
  let replacements : Array[Byte] = [b'\xff', b'}', b',', b'\n']
  let mut attempts = 0
  let mut total_bytes = 0
  let mut stops = 0
  for original in sources {
    total_bytes += original.length()
    for offset in 0..<original.length() {
      for replacement in replacements {
        let changed = original.to_array()
        changed[offset] = replacement
        let bytes = Bytes::from_array(changed)
        for source_type in [SourceType::Module, Script, CommonJs] {
          for source_phase in [SourcePhaseImports::Disabled, Tc39V1, YukuV1] {
            for preserve_parens in [false, true] {
              let context : Context = {
                ..statement_context(bytes, source_type~, max_depth=32),
                source_phase,
                deferred_imports: Tc39V1,
                import_assertions: Legacy2021,
                preserve_parens,
                max_scratch: 1_000_000,
                max_steps: 10000,
              }
              errdefer println(
                "mixed transaction offset=\{offset} replacement=\{replacement} source=\{Repr(original)}",
              )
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
                ParseStop::WorkLimit | @ast.AstError::CapacityLimit =>
                  stops += 1
                error =>
                  fail("mixed transaction structural failure: \{Repr(error)}")
              }
              let work = context.steps
              let nonce = context.checkpoint_nonce
              context.rewind(checkpoint)
              same_parser_state(context, state)
              assert_eq(context.scanner.tokens(), tokens[:])
              assert_eq(context.scanner.comments(), comments[:])
              assert_eq(context.scanner.diagnostics().length(), lexical)
              assert_eq(context.steps, work)
              assert_eq(context.checkpoint_nonce, nonce)
              assert_eq(context.source_phase, source_phase)
              assert_eq(context.deferred_imports, Tc39V1)
              assert_eq(context.import_assertions, Legacy2021)
              assert_eq(
                context.builder.error_node({ start: 0, end: 0, }).raw(),
                1U,
              )
              let root = context.builder.program(
                context.builder.list([]),
                { start: 0, end: bytes.length(), },
                source_type~,
              )
              context.builder.finish(root).validate()
              attempts += 1
            }
          }
        }
      }
    }
  }
  assert_eq(attempts, total_bytes * 72)
  assert_eq(stops, 0)
  println(
    "mixed-module-transaction-fuzz complete-sources=2 bytes=\{total_bytes} contexts=\{attempts} budget-stops=0",
  )
}

///|
test "complete mixed Program checkpoint restores module arrow caches and nested frame scratch" {
  let sources : Array[Bytes] = [
    b"export * as ns from 'm';import {a as b} from 'n';async(import('m'));function f(a=()=>import(new.target)){return import.meta;}class C{static{import('s');}field=import(new.target);}",
    b"import source phase from 'm';export {phase as result};import.defer('d',{with:{type:'json'}});class C extends Base{field=import.source(new.target);method(){return ()=>import.defer(super.value);}}",
    b"import {broken from 'm';export {broken as x};import.source('m',opts);class C{static{import(await x);}}let anchor=1;",
  ]
  let mut rewinds = 0
  for bytes in sources {
    for source_type in [SourceType::Module, Script, CommonJs] {
      for source_phase in [SourcePhaseImports::Disabled, Tc39V1, YukuV1] {
        for preserve_parens in [false, true] {
          let context : Context = {
            ..statement_context(bytes, source_type~),
            source_phase,
            deferred_imports: Tc39V1,
            import_assertions: Legacy2021,
            preserve_parens,
          }
          let state = context.save_state()
          let tokens = context.scanner.tokens().to_owned()
          let comments = context.scanner.comments().to_owned()
          let marker = context.checkpoint()
          let parsed = context.statement_list(
            in_block=false,
            0,
            modules=source_type == Module,
          )
          assert_true(parsed.body.length() > 0)
          assert_eq(context.depth, 0)
          let work = context.steps
          let nonce = context.checkpoint_nonce
          context.rewind(marker)
          same_parser_state(context, state)
          assert_eq(context.scanner.tokens(), tokens[:])
          assert_eq(context.scanner.comments(), comments[:])
          assert_eq(context.steps, work)
          assert_eq(context.checkpoint_nonce, nonce)
          assert_eq(context.source_phase, source_phase)
          assert_eq(context.deferred_imports, Tc39V1)
          assert_eq(context.import_assertions, Legacy2021)
          rewinds += 1
        }
      }
    }
  }
  assert_eq(rewinds, 54)
  println(
    "mixed-module-composite-checkpoints complete-sources=3 goals=3 source-profiles=3 rewinds=54",
  )
}
