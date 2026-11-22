///|
test "suspension syntax errors preserve following anchors and earlier owning snapshots" {
  let original = input(b"async function* f(a=1){yield await a;yield* values;}")
  let older = @parser.parse(
    original,
    lang=JavaScript,
    source_type=Script,
    tokens=true,
    preserve_parens=false,
  )
  assert_false(older.has_errors())
  let before = mode_signature(older.tree)
  let invalid : Array[Bytes] = [
    b"async function f(a=await){}debugger;", b"function* f(){yield*;}debugger;",
    b"async function* f(a=yield){}debugger;", b"const f=async(x=await)=>{};debugger;",
    b"function* f({[yield 1]:x}){}debugger;", b"async function f(a,a){}debugger;",
    b"if(x)function* f(){}debugger;", b"async function f(){await x**2;}debugger;",
    b"function* f(){yield\n*values;}debugger;", b"async function f(){return await}debugger;",
  ]
  let mut anchors = 0
  for bytes in invalid {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          let result = @parser.parse(
            original.revise(bytes).unwrap(),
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
          let mut anchor = false
          for index in 0..<result.tree.node_count() {
            if result.tree.kind(@ast.NodeId::from_index(index).unwrap()) ==
              DebuggerStatement {
              anchor = true
            }
          }
          assert_true(
            anchor,
            msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
          )
          assert_eq(mode_signature(older.tree), before)
          assert_eq(older.source().bytes(), original.bytes())
          anchors += 1
        }
      }
    }
  }
  assert_eq(anchors, 120)
}

///|
test "suspension headers bodies and new operators obey native node work and depth budgets" {
  let source = input(
    b"async function* f(a=async()=>await x){yield await a;return yield* values;}",
  )
  for tokens in [false, true] {
    for
      (max_nodes, max_work, max_depth, code) in [
        (1, 100000, 128, @diagnostics.Code::NodeBudgetExceeded),
        (1000, source.length() + 12, 128, WorkBudgetExceeded),
        (1000, 100000, 3, WorkBudgetExceeded),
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
  for
    text in [
      "async function f(){return " + "await ".repeat(256) + "x;}",
      "function* f(){return " + "yield ".repeat(256) + "x;}",
    ] {
    for max_depth in [24, 4096, 0x7fffffff] {
      for preserve_parens in [false, true] {
        let result = @parser.parse(
          input(@utf8.encode(text)),
          lang=JavaScript,
          source_type=Script,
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
}

///|
test "simple async and generator headers always reject large canonical duplicate lists" {
  for (prefix, star) in [("async ", ""), ("", "*"), ("async ", "*")] {
    let text = StringBuilder()
    text.write_string("\{prefix}function\{star} f(p0")
    for index in 1..<512 {
      text.write_string(",p\{index}")
    }
    text.write_string(",\\u00700){}")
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
