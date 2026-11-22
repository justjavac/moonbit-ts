///|
test "method errors retain following debugger anchors and earlier owning method snapshots" {
  let input = input(b"const o={async *m(a=1){yield await super.x;}};")
  let older = @parser.parse(
    input,
    lang=JavaScript,
    tokens=true,
    preserve_parens=false,
  )
  assert_false(older.has_errors())
  let signature = mode_signature(older.tree)
  let invalid : Array[Bytes] = [
    b"const o={get x(a){}};debugger;", b"const o={set x(){}};debugger;", b"const o={set x(...a){}};debugger;",
    b"const o={m(){super();}};debugger;", b"const o={m(){super.#x;}};debugger;",
    b"const o={m(){super;}};debugger;", b"const o={async m(a=await){}};debugger;",
    b"const o={*m(){yield*;}};debugger;", b"const o={m(a,a){}};debugger;", b"const o={async m:1};debugger;",
    b"const o={m()};debugger;", b"const o={g\\u0065t x(){}};debugger;",
  ]
  let mut anchors = 0
  for bytes in invalid {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          let result = @parser.parse(
            input.revise(bytes).unwrap(),
            lang=JavaScript,
            source_type~,
            preserve_parens~,
            tokens~,
          )
          assert_true(result.has_errors(), msg="\{Repr(bytes)}")
          assert_false(
            result.diagnostics().any(d => d.code == InvalidAst),
            msg="\{Repr(result.diagnostics())}",
          )
          result.tree.validate()
          let mut found = false
          for index in 0..<result.tree.node_count() {
            if result.tree.kind(@ast.NodeId::from_index(index).unwrap()) ==
              DebuggerStatement {
              found = true
            }
          }
          assert_true(found, msg="\{Repr(bytes)} \{Repr(result.diagnostics())}")
          assert_eq(mode_signature(older.tree), signature)
          assert_eq(older.source().bytes(), input.bytes())
          anchors += 1
        }
      }
    }
  }
  assert_eq(anchors, 144)
}

///|
test "methods and nested HomeObjects stop safely at native node work and recursion budgets" {
  let input = input(
    b"const o={async *m(a=()=>super.x){yield await super.m(a);return super.x;}};",
  )
  for tokens in [false, true] {
    for
      (max_nodes, max_work, max_depth, code) in [
        (1, 100000, 128, @diagnostics.Code::NodeBudgetExceeded),
        (1000, input.length() + 12, 128, WorkBudgetExceeded),
        (1000, 100000, 3, WorkBudgetExceeded),
      ] {
      let result = @parser.parse(
        input,
        lang=JavaScript,
        tokens~,
        max_nodes~,
        max_work~,
        max_depth~,
      )
      assert_true(result.diagnostics().any(d => d.code == code))
      assert_false(result.diagnostics().any(d => d.code == InvalidAst))
      assert_eq(result.tree.node_count(), 1)
      result.tree.validate()
    }
  }
  let text = "const o=" + "{m(){return ".repeat(256) + "x;" + "}};".repeat(256)
  for max_depth in [24, 4096, 0x7fffffff] {
    for preserve_parens in [false, true] {
      let result = @parser.parse(
        input.revise(@utf8.encode(text)).unwrap(),
        lang=JavaScript,
        max_depth~,
        preserve_parens~,
      )
      assert_true(result.diagnostics().any(d => d.code == WorkBudgetExceeded))
      assert_false(result.diagnostics().any(d => d.code == InvalidAst))
      assert_eq(result.tree.node_count(), 1)
      result.tree.validate()
    }
  }
}

///|
test "ordinary async generator methods reject dense canonical duplicate headers" {
  for name in ["m", "async m", "*m", "async *m"] {
    let text = StringBuilder()
    text.write_string("const o={\{name}(p0")
    for index in 1..<512 {
      text.write_string(",p\{index}")
    }
    text.write_string(",\\u00700){return super.x;}};")
    let result = @parser.parse(
      input(@utf8.encode(text.to_string())),
      lang=JavaScript,
      source_type=Script,
      max_work=200000,
    )
    assert_eq(
      result.diagnostics().length(),
      1,
      msg="\{Repr(result.diagnostics())}",
    )
    assert_eq(result.diagnostics()[0].code, DuplicateParameter)
    assert_eq(
      result.source().slice(result.diagnostics()[0].span),
      Some(b"\\u00700"[:]),
    )
    result.tree.validate()
  }
}
