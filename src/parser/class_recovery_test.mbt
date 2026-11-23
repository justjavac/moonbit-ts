///|
test "class recovery and newly supported methods retain source extents and following debugger in every policy" {
  let sources : Array[(Bytes, Bool)] = [
    (b"class eval{}debugger;", true),
    (b"class yield{}debugger;", true),
    (b"class{}debugger;", true),
    (b"class C extends ;debugger;", true),
    (b"class C extends B debugger;", true),
    (b"class C{m(){}}debugger;", false),
    (b"class C{m(){if(x){return y;}}}debugger;", false),
    (b"class C{static{foo();}}debugger;", false),
    (b"class C{m(){return `a${{y:1}.y}b`;}}debugger;", false),
    (b"class C{[foo({x:1})](){}}debugger;", false),
    (b"class C extends (a+b){*m(){}}debugger;", false),
    (b"class C extends function(a,a){}{}debugger;", true),
    (b"class C extends ('\\1'){}debugger;", true),
  ]
  let mut checked = 0
  for (bytes, diagnosed) in sources {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      checked += verify_expression_modes(bytes, source_type~)
      for tokens in [false, true] {
        for preserve_parens in [false, true] {
          let result = @parser.parse(
            input(bytes),
            lang=JavaScript,
            source_type~,
            tokens~,
            preserve_parens~,
          )
          assert_eq(result.has_errors(), diagnosed, msg="\{Repr(bytes)}")
          assert_false(result.diagnostics().any(d => d.code == InvalidAst))
          result.tree.validate()
          let root = result.tree.root()
          let anchor = result.tree.child_at(
            root,
            result.tree.child_count(root) - 1,
          )
          assert_eq(
            result.tree.kind(anchor),
            DebuggerStatement,
            msg="\{Repr(bytes)}",
          )
          assert_eq(
            result.source().slice(result.tree.span(anchor)).unwrap(),
            b"debugger;",
          )
          for diagnostic in result.diagnostics() {
            assert_true(result.source().slice(diagnostic.span) is Some(_))
          }
          for index in 0..<result.tree.node_count() {
            let id = @ast.NodeId::from_index(index).unwrap()
            if result.tree.data(id) is ClassBody(members) &&
              members.length() > 0 {
              for item_index in 0..<members.length() {
                let child = result.tree.list_at(members, item_index)
                let span = result.tree.span(child)
                if result.tree.kind(child) == ErrorNode {
                  assert_true((result.tree.flags(id) & @ast.RECOVERED) != 0U)
                } else {
                  assert_eq(
                    result.tree.kind(child),
                    if result
                      .source()
                      .slice(span)
                      .unwrap()
                      .has_prefix(b"static{") {
                      StaticBlock
                    } else {
                      MethodDefinition
                    },
                  )
                  assert_eq(result.tree.flags(child), 0U)
                }
                assert_true(span.start < span.end)
                assert_true(span.end <= result.tree.span(id).end)
              }
            }
          }
        }
      }
    }
  }
  assert_eq(checked, sources.length() * 3 * 8)
  println(
    "class-header-recovery sources=\{sources.length()} policies=\{checked} anchors=\{sources.length() * 3 * 4}",
  )
}

///|
test "class depth node and work budgets return owning empty trees while older snapshots remain intact" {
  let original = input(b"class Old extends Base{}")
  let old = @parser.parse(original, lang=JavaScript, tokens=true)
  assert_false(old.has_errors())
  let declared = old.tree.child_at(old.tree.root(), 0)
  let data = old.tree.data(declared)
  let name = old.tree.child_at(declared, 0)
  let saved_tokens = old.tokens().to_owned()
  let nested = StringBuilder()
  nested.write_string("const C=")
  for _ in 0..<256 {
    nested.write_string("class extends ")
  }
  nested.write_string("class{}")
  for _ in 0..<256 {
    nested.write_string("{}")
  }
  nested.write_string(";")
  let deep = @utf8.encode(nested.to_string())
  let mut checked = 0
  for
    (bytes, max_nodes, max_work, max_depth, code) in [
      (
        b"class A extends B{}",
        1,
        10000,
        64,
        @diagnostics.Code::NodeBudgetExceeded,
      ),
      (b"class A extends B{}", 1000, 20, 64, WorkBudgetExceeded),
      (deep, 10000, 1000000, 16, WorkBudgetExceeded),
      (deep, 10000, 1000000, 256, WorkBudgetExceeded),
    ] {
    for tokens in [false, true] {
      for preserve_parens in [false, true] {
        let revised = original.revise(bytes).unwrap()
        let result = @parser.parse(
          revised,
          lang=JavaScript,
          max_nodes~,
          max_work~,
          max_depth~,
          tokens~,
          preserve_parens~,
        )
        assert_true(result.diagnostics().any(d => d.code == code))
        assert_eq(result.tree.node_count(), 1)
        assert_eq(result.tree.child_count(result.tree.root()), 0)
        assert_eq(result.source().bytes(), bytes[:])
        assert_eq(result.source().generation(), revised.generation())
        result.tree.validate()
        assert_eq(old.tree.data(declared), data)
        assert_eq(old.tree.raw_text(name), b"Old")
        assert_eq(old.source().bytes(), original.bytes())
        assert_eq(old.tokens(), saved_tokens[:])
        old.tree.validate()
        checked += 1
      }
    }
  }
  assert_eq(checked, 16)
  println("class-header-budgets owning-checks=\{checked} nested-classes=256")
}
