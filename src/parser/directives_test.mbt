///|
test "raw use strict activates strict literals bindings with and targets in Script" {
  let result = @parser.parse(
    input(b"'use strict';with(obj);var eval;077;'\\1';eval=1;delete x;"),
    lang=JavaScript,
    source_type=Script,
  )
  assert_true(result.has_errors())
  result.tree.validate()
}

///|
test "strict directives apply retroactively to preceding strings and function headers" {
  for
    bytes in [
      b"'\\1';'use strict';", b"function f(eval){'use strict';}", b"function f(a,a){'use strict';}",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_true(result.has_errors())
    result.tree.validate()
  }
}

///|
test "sloppy Annex B accepts ordinary functions in if and label positions" {
  let result = @parser.parse(
    input(b"if(x)function f(){}else function g(){}L:function h(){}"),
    lang=JavaScript,
    source_type=Script,
  )
  assert_false(result.has_errors())
  result.tree.validate()
}
