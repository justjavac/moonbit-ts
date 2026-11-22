///|
test "function errors recover following anchors while earlier owning snapshots remain valid" {
  let source = input(b"const f=function(a=new.target){return a;};")
  let older = @parser.parse(source, lang=JavaScript, source_type=Script)
  assert_false(older.has_errors())
  let before = mode_signature(older.tree)
  let invalid : Array[Bytes] = [
    b"function f(...rest,){}debugger;", b"const f=function(a=){};debugger;", b"function f([obj.x]){}debugger;",
    b"function f(a=1){'use strict';}debugger;", b"function f(a a){}debugger;", b"function f(,){}debugger;",
    b"const f=function(){break;};debugger;", b"function f(a){return new.;}debugger;",
  ]
  let mut checks = 0
  for bytes in invalid {
    for preserve_parens in [false, true] {
      for tokens in [false, true] {
        let result = @parser.parse(
          source.revise(bytes).unwrap(),
          lang=JavaScript,
          source_type=Script,
          preserve_parens~,
          tokens~,
        )
        assert_true(result.has_errors(), msg="\{Repr(bytes)}")
        assert_false(
          result.diagnostics().any(d => d.code == InvalidAst),
          msg="\{Repr(result.diagnostics())}",
        )
        result.tree.validate()
        let mut anchor = false
        for index in 0..<result.tree.node_count() {
          if result.tree.kind(@ast.NodeId::from_index(index).unwrap()) ==
            DebuggerStatement {
            anchor = true
          }
        }
        assert_true(anchor, msg="\{Repr(bytes)}")
        assert_eq(mode_signature(older.tree), before)
        assert_eq(older.source().bytes(), source.bytes())
        checks += 1
      }
    }
  }
  assert_eq(checks, 32)
}

///|
test "function headers bodies and binding scans obey node work and depth limits" {
  let source = input(
    b"function f(a=function([b=new.target],{x:c},...rest){return c;}){return a;}",
  )
  for tokens in [false, true] {
    for
      (max_nodes, max_work, max_depth, code) in [
        (1, 100000, 128, @diagnostics.Code::NodeBudgetExceeded),
        (1000, source.length() + 12, 128, WorkBudgetExceeded),
        (1000, 100000, 2, WorkBudgetExceeded),
      ] {
      let result = @parser.parse(
        source,
        lang=JavaScript,
        source_type=Script,
        tokens~,
        max_nodes~,
        max_work~,
        max_depth~,
      )
      assert_true(result.diagnostics().any(d => d.code == code))
      assert_false(result.diagnostics().any(d => d.code == InvalidAst))
      assert_eq(result.tree.node_count(), 1)
      assert_eq(result.source().bytes(), source.bytes())
      result.tree.validate()
    }
  }
}

///|
test "large formal lists validate duplicates and deeply nested defaults stop safely" {
  let text = StringBuilder()
  text.write_string("function f(p0=0")
  for index in 1..<512 {
    text.write_string(",p\{index}")
  }
  text.write_string(",p0){}")
  let source = input(@utf8.encode(text.to_string()))
  let result = @parser.parse(
    source,
    lang=JavaScript,
    source_type=Script,
    max_work=200000,
  )
  assert_eq(result.diagnostics().length(), 1)
  assert_eq(result.diagnostics()[0].code, DuplicateParameter)
  result.tree.validate()
  let nested = StringBuilder()
  for _ in 0..<256 {
    nested.write_string("function f(a=")
  }
  nested.write_string("0")
  for _ in 0..<256 {
    nested.write_string("){return a;}")
  }
  let stopped = @parser.parse(
    input(@utf8.encode(nested.to_string())),
    lang=JavaScript,
    source_type=Script,
    max_depth=24,
  )
  assert_true(stopped.diagnostics().any(d => d.code == WorkBudgetExceeded))
  assert_false(stopped.diagnostics().any(d => d.code == InvalidAst))
  assert_eq(stopped.tree.node_count(), 1)
  stopped.tree.validate()
}
