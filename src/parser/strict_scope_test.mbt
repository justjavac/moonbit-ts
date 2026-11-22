///|
test "only exact unescaped directive strings activate Script strict code" {
  let cases : Array[(Bytes, Bool)] = [
    (b"'use strict';with(obj);", false),
    (b"\"use strict\";with(obj);", false),
    (b"'a';'use strict';with(obj);", false),
    (b"'use\\x20strict';with(obj);", true),
    (b"'\\u0075se strict';with(obj);", true),
    (b"('use strict');with(obj);", true),
    (b";'use strict';with(obj);", true),
    (b"0;'use strict';with(obj);", true),
    (b"'use strict'+x;with(obj);", true),
    (b"'use strict'(x);with(obj);", true),
    (b"{'use strict';with(obj);}", true),
    (b"'a';('b');'use strict';with(obj);", true),
    (b"'use\\x20strict';'use strict';with(obj);", false),
  ]
  for (bytes, valid) in cases {
    for preserve_parens in [false, true] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        source_type=Script,
        preserve_parens~,
      )
      assert_eq(result.has_errors(), !valid, msg="\{Repr(bytes)}")
      if !valid {
        assert_true(
          result.diagnostics().any(diagnostic => diagnostic.code == StrictWith),
        )
      }
      result.tree.validate()
    }
  }
}

///|
test "directive syntax bits preserve actual prologue membership in both paren modes" {
  let bytes = b"'a';('use strict');'use strict';"
  for preserve_parens in [false, true] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
      preserve_parens~,
    )
    assert_false(result.has_errors())
    let tree = result.tree
    assert_eq(tree.flags(tree.child_at(tree.root(), 0)), @ast.DIRECTIVE)
    assert_eq(tree.flags(tree.child_at(tree.root(), 1)), 0U)
    assert_eq(tree.flags(tree.child_at(tree.root(), 2)), 0U)
    let strict = @parser.parse(
      input(b"'use strict';"),
      lang=JavaScript,
      source_type=Script,
    )
    assert_eq(
      strict.tree.flags(strict.tree.child_at(strict.tree.root(), 0)),
      @ast.DIRECTIVE | @ast.USE_STRICT_DIRECTIVE,
    )
  }
}

///|
test "strict activation validates every preceding legacy directive with token tables disabled" {
  for tokens in [false, true] {
    let result = @parser.parse(
      input(b"'\\1';'\\8';'use strict';"),
      lang=JavaScript,
      source_type=Script,
      tokens~,
    )
    assert_eq(result.diagnostics().length(), 2)
    assert_true(
      result
      .diagnostics()
      .all(diagnostic => diagnostic.code == InvalidStringEscape),
    )
    assert_eq(result.diagnostics()[0].span, { start: 0, end: 4, })
    assert_eq(result.diagnostics()[1].span, { start: 5, end: 9, })
    result.tree.validate()
    let stopped = @parser.parse(
      input(b"077;'use strict';"),
      lang=JavaScript,
      source_type=Script,
      tokens~,
    )
    assert_false(stopped.has_errors())
  }
}

///|
test "strict function headers compare canonical names and isolate outer Script code" {
  let cases : Array[(Bytes, Bool)] = [
    (b"function f(a,a){}", true),
    (b"function f(a,a){'use\\x20strict';}", true),
    (b"function f(a,a){'use strict';}", false),
    (b"function f(a,\\u0061){'use strict';}", false),
    (b"function f(eval){'use strict';}", false),
    (b"function eval(){'use strict';}", false),
    (b"function f(arguments){'use strict';}", false),
    (b"function f(yield){'use strict';}", false),
    (b"function f(){'use strict';}with(obj);", true),
    (b"'use strict';function f(){with(obj);}", false),
    (b"function f(a){function g(a,a){}'use strict';with(obj);}", true),
  ]
  for (bytes, valid) in cases {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_eq(result.has_errors(), !valid, msg="\{Repr(bytes)}")
    result.tree.validate()
  }
  let module_result = @parser.parse(
    input(b"function f(a,a){}"),
    lang=JavaScript,
  )
  assert_true(
    module_result
    .diagnostics()
    .any(diagnostic => diagnostic.code == DuplicateParameter),
  )
}

///|
test "Script strict source checks targets bindings delete labels and Annex B for heads" {
  for
    tail in [
      "var eval;", "var arguments;", "var yield;", "eval=1;", "arguments++;", "delete x;",
      "yield:;", "for(var x=0 in obj);", "if(x)function f(){}", "L:function f(){}",
    ] {
    let bytes = @utf8.encode("'use strict';" + tail)
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_true(result.has_errors(), msg=tail)
    assert_false(
      result.diagnostics().any(diagnostic => diagnostic.code == InvalidAst),
    )
    result.tree.validate()
  }
  for
    bytes in [
      b"while(x)function f(){}", b"for(;;)function f(){}", b"with(x)function f(){}",
      b"if(x)const y=0;",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_true(result.has_errors())
  }
}
