///|
test "ordinary function flavors allocate duplicate slots only when locally required" {
  let mut checks = 0
  for flavor in ["function", "async function", "function*", "async function*"] {
    for expression in [false, true] {
      for source_type in [SourceType::Script, Module, CommonJs] {
        for mode in ["simple", "default", "directive"] {
          for size in [2, 64] {
            let text = StringBuilder()
            if expression {
              text.write_string("const result=")
            }
            text.write_string(flavor + " f(p0")
            if mode == "default" {
              text.write_string("=1")
            }
            for index in 1..<(size - 1) {
              text.write_string(",p\{index}")
            }
            text.write_string(",\\u0070\\u0030){")
            if mode == "directive" {
              text.write_string("'use strict';")
            }
            text.write_string("}")
            if expression {
              text.write_string(";")
            }
            let bytes = @utf8.encode(text.to_string())
            let context : Context = {
              ..statement_context(bytes, source_type~),
              max_scratch: 1_000_000,
              max_steps: 100000,
            }
            let state = context.save_state()
            let slot_capacity = context.parameter_slots.capacity()
            let statement = context.statement()
            let unique = source_type == Module || mode != "simple"
            assert_eq(context.diagnostics.length(), if unique { 1 } else { 0 })
            if unique {
              assert_eq(context.diagnostics[0].code, DuplicateParameter)
              assert_eq(
                context.scanner.source().slice(context.diagnostics[0].span),
                Some(b"\\u0070\\u0030"[:]),
              )
              assert_true(context.parameter_slots.capacity() >= size * 2)
            } else {
              assert_eq(context.parameter_slots.capacity(), slot_capacity)
            }
            same_parser_state(context, {
              ..state,
              current: context.current,
              diagnostics: context.diagnostics.length(),
            })
            assert_eq(context.current.kind, Eof)
            assert_true(context.steps > 0)
            context.builder
            .finish(
              context.builder.program(
                context.builder.statement_list([statement.id]),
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
  assert_eq(checks, 144)
  println(
    "local-parameter-storage checks=144 goals=3 flavors=4 canonical-spans=112",
  )
}
