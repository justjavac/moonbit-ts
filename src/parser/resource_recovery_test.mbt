///|
test "head and resource failures preserve debugger anchors and older owning snapshots" {
  let original = input(
    b"async function f(){await using x=src;for await(using v of xs){return v;}}",
  )
  let older = @parser.parse(
    original,
    lang=JavaScript,
    resource_management=Tc39V1,
    tokens=true,
  )
  assert_false(older.has_errors())
  let old_tree = mode_signature(older.tree)
  let old_tokens = older.tokens().to_owned()
  let sources : Array[Bytes] = [
    b"{using x=src,\\u0078=src;}debugger;", b"{using x;}debugger;", b"{using a=;}debugger;",
    b"for(let [a];;);debugger;", b"for(var [a]=src in xs);debugger;", b"for(using x in xs);debugger;",
    b"for(using of of xs);debugger;", b"async function f(){for await(x in xs){}}debugger;",
    b"async function f(){function g(){for await(x of xs){}}}debugger;", b"const o={m(){await using x=src;}};debugger;",
    b"try{}catch({x,y:x}){}debugger;", b"if(x)using y=src;debugger;", b"try{}catch(x=1){}debugger;",
  ]
  let mut anchors = 0
  for bytes in sources {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          let result = @parser.parse(
            original.revise(bytes).unwrap(),
            lang=JavaScript,
            source_type~,
            resource_management=Tc39V1,
            preserve_parens~,
            tokens~,
          )
          assert_true(result.has_errors(), msg="\{Repr(bytes)}")
          assert_false(
            result.diagnostics().any(d => d.code == InvalidAst),
            msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
          )
          result.tree.validate()
          let mut found = false
          for index in 0..<result.tree.node_count() {
            let id = @ast.NodeId::from_index(index).unwrap()
            if result.tree.kind(id) == DebuggerStatement {
              found = true
            }
          }
          assert_true(found, msg="\{Repr(bytes)} \{Repr(result.diagnostics())}")
          assert_eq(mode_signature(older.tree), old_tree)
          assert_eq(older.tokens(), old_tokens[:])
          assert_eq(older.source().bytes(), original.bytes())
          anchors += 1
        }
      }
    }
  }
  assert_eq(anchors, 156)
  println(
    "heads-resources-recovery sources=\{sources.length()} anchors=\{anchors}",
  )
}

///|
test "resource declarations stop at native node work name and recursion budgets" {
  let original = input(
    b"async function f(){await using x=src;for await(using y of xs){return y;}}",
  )
  for tokens in [false, true] {
    for
      (max_nodes, max_work, max_depth, code) in [
        (1, 100000, 128, @diagnostics.Code::NodeBudgetExceeded),
        (1000, original.length() + 12, 128, WorkBudgetExceeded),
        (1000, 100000, 3, WorkBudgetExceeded),
      ] {
      let result = @parser.parse(
        original,
        lang=JavaScript,
        resource_management=Tc39V1,
        tokens~,
        max_nodes~,
        max_work~,
        max_depth~,
      )
      assert_true(result.diagnostics().any(d => d.code == code))
      assert_false(result.diagnostics().any(d => d.code == InvalidAst))
      assert_eq(result.resource_management, Tc39V1)
      assert_eq(result.tree.node_count(), 1)
      result.tree.validate()
    }
  }
  let nested = "{".repeat(256) + "using x=src;" + "}".repeat(256)
  for max_depth in [24, 4096, 0x7fffffff] {
    for preserve_parens in [false, true] {
      let result = @parser.parse(
        original.revise(@utf8.encode(nested)).unwrap(),
        lang=JavaScript,
        resource_management=Tc39V1,
        max_depth~,
        preserve_parens~,
      )
      assert_true(result.diagnostics().any(d => d.code == WorkBudgetExceeded))
      assert_false(result.diagnostics().any(d => d.code == InvalidAst))
      assert_eq(result.tree.node_count(), 1)
      result.tree.validate()
    }
  }
  let dense = StringBuilder()
  dense.write_string("{using p0=src")
  for index in 1..<512 {
    dense.write_string(",p\{index}=src")
  }
  dense.write_string(",\\u00700=src;}")
  let result = @parser.parse(
    input(@utf8.encode(dense.to_string())),
    lang=JavaScript,
    source_type=Script,
    resource_management=Tc39V1,
    max_work=200000,
  )
  assert_eq(
    result.diagnostics().length(),
    1,
    msg="\{Repr(result.diagnostics())}",
  )
  assert_eq(result.diagnostics()[0].code, DuplicateBinding)
  assert_eq(
    result.source().slice(result.diagnostics()[0].span),
    Some(b"\\u00700"[:]),
  )
  result.tree.validate()
}
