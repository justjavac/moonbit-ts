///|
test "directive scopes restore shared legacy spans and parameter tokens across functions" {
  for
    bytes in [
      b"function f(a){'use strict';function g(b){return b;}return a;}", b"function f(a,a){'use strict';}",
      b"function f(eval){'use strict';}", b"function f(){'\\1';'use strict';}with(x);",
    ] {
    let context = statement_context(bytes, source_type=Script)
    let scratch = context.scratch[:].to_owned()
    let quasis = context.quasi_scratch[:].to_owned()
    ignore(context.statement())
    assert_false(context.strict)
    assert_eq(context.parameter_scratch.length(), 0)
    assert_eq(context.legacy_directives.length(), 0)
    assert_eq(context.scratch, scratch)
    assert_eq(context.quasi_scratch, quasis)
    assert_eq(context.labels.length(), 0)
    assert_eq(context.loops, 0)
    assert_eq(context.switches, 0)
    assert_eq(context.label_base, 0)
    assert_eq(context.functions, 0)
    assert_eq(context.depth, 0)
  }
}

///|
test "root prologue publishes strict once and discards retroactive directive scratch" {
  let context = statement_context(
    b"'\\1';'use strict';var x=1;",
    source_type=Script,
  )
  ignore(context.statement_list(in_block=false, 0, directives=true))
  assert_true(context.strict)
  assert_eq(context.diagnostics.length(), 1)
  assert_eq(context.diagnostics[0].code, InvalidStringEscape)
  assert_eq(context.legacy_directives.length(), 0)
  assert_eq(context.parameter_scratch.length(), 0)
  assert_eq(context.scratch.length(), 1)
}
