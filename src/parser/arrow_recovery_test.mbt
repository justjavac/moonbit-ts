///|
test "arrow errors recover following anchors without changing older owning snapshots" {
  let source = input(b"const f=async(a=1)=>{return a;};")
  let older = @parser.parse(source, lang=JavaScript, source_type=Script)
  assert_false(older.has_errors())
  let before = mode_signature(older.tree)
  let invalid : Array[Bytes] = [
    b"const f=(a,a)=>a;debugger;", b"const f=(...rest,)=>rest;debugger;", b"const f=(a=)=>a;debugger;",
    b"const f=()=>;debugger;", b"const f=async(await)=>0;debugger;", b"const f=(a=1)=>{'use strict';};debugger;",
    b"const f=(a)\n=>a;debugger;", b"const f=()=>{break;};debugger;", b"const f=()=>new.target;debugger;",
    b"const f=(a+b)=>a;debugger;",
  ]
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
      }
    }
  }
}

///|
test "arrow headers and bodies obey explicit work node and depth budgets" {
  let source = input(b"const f=async(a=()=>({x:1}),{y})=>{return a;};")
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
test "large arrow lists reject canonical duplicates and hostile nesting stops safely" {
  let dense = StringBuilder()
  dense.write_string("const f=async (p0")
  for index in 1..<512 {
    dense.write_string(",p\{index}")
  }
  dense.write_string(",\\u0070\\u0030)=>p0;")
  let result = @parser.parse(
    input(@utf8.encode(dense.to_string())),
    lang=JavaScript,
    source_type=Script,
    max_work=200000,
  )
  assert_eq(result.diagnostics().length(), 1)
  assert_eq(result.diagnostics()[0].code, DuplicateParameter)
  result.tree.validate()
  let nested = StringBuilder()
  nested.write_string("const f=")
  for _ in 0..<256 {
    nested.write_string("x=>")
  }
  nested.write_string("x;")
  for max_depth in [24, 4096, 0x7fffffff] {
    let stopped = @parser.parse(
      input(@utf8.encode(nested.to_string())),
      lang=JavaScript,
      max_depth~,
    )
    assert_true(stopped.diagnostics().any(d => d.code == WorkBudgetExceeded))
    assert_false(stopped.diagnostics().any(d => d.code == InvalidAst))
    assert_eq(stopped.tree.node_count(), 1)
    stopped.tree.validate()
  }
}
