///|
test "invalid patterns recover later anchors and keep older snapshots immutable" {
  let source = input(b"let [a=1,...rest]=value;")
  let older = @parser.parse(source, lang=JavaScript, source_type=Script)
  assert_false(older.has_errors())
  let before = older.tree.data(older.tree.child_at(older.tree.root(), 0))
  for
    bytes in [
      b"[...a,]=x;debugger;", b"let {a:obj.x}=y;debugger;", b"[a={b=1}]=x;debugger;",
      b"let {a:,}=x;debugger;", b"let [a=];debugger;",
    ] {
    let revision = source.revise(bytes).unwrap()
    for preserve in [false, true] {
      for tokens in [false, true] {
        let result = @parser.parse(
          revision,
          lang=JavaScript,
          source_type=Script,
          preserve_parens=preserve,
          tokens~,
        )
        assert_true(result.has_errors())
        assert_false(
          result.diagnostics().any(d => d.code == InvalidAst),
          msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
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
        assert_eq(
          older.tree.data(older.tree.child_at(older.tree.root(), 0)),
          before,
        )
        assert_eq(older.source().bytes(), source.bytes())
      }
    }
  }
}

///|
test "pattern scans and conversion obey node work and depth stops" {
  let source = input(b"let {a:[b=left in right,,...rest],[key]:value}=input;")
  for tokens in [false, true] {
    for
      (max_nodes, max_work, max_depth, code) in [
        (1, 10000, 128, @diagnostics.Code::NodeBudgetExceeded),
        (1000, source.length() + 10, 128, WorkBudgetExceeded),
        (1000, 10000, 2, WorkBudgetExceeded),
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
      assert_eq(result.tree.node_count(), 1)
      result.tree.validate()
      assert_eq(result.source().bytes(), source.bytes())
    }
  }
}
