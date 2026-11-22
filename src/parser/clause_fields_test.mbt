///|
test "switch fields retain discriminant nullable defaults and source-order statement lists" {
  let result = @parser.parse(
    input(b"switch(x){case a,b:let y=1;break;default:;case 2:debugger;}"),
    lang=JavaScript,
    preserve_parens=false,
  )
  assert_false(result.has_errors())
  let tree = result.tree
  guard tree.data(tree.child_at(tree.root(), 0))
    is SwitchStatement(discriminant, cases) else {
    fail("expected switch")
  }
  assert_eq(tree.raw_text(discriminant), b"x"[:])
  assert_eq(cases.length(), 3)
  guard tree.data(tree.list_at(cases, 0))
    is SwitchCase(Some(condition), consequent) else {
    fail("expected first case")
  }
  assert_eq(tree.kind(condition), SequenceExpression)
  assert_eq(consequent.length(), 2)
  assert_eq(tree.kind(tree.list_at(consequent, 0)), VariableStatement)
  assert_eq(tree.data(tree.list_at(consequent, 1)), BreakStatement(None))
  assert_true(tree.data(tree.list_at(cases, 1)) is SwitchCase(None, _))
  assert_true(tree.data(tree.list_at(cases, 2)) is SwitchCase(Some(_), _))
  tree.validate()
}

///|
test "try catch finally fields retain optional parameters and block order" {
  for
    bytes in [
      b"try{x;}catch(e){throw e;}finally{debugger;}", b"try{}catch{}", b"try{}finally{}",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_false(result.has_errors())
    let tree = result.tree
    guard tree.data(tree.child_at(tree.root(), 0))
      is TryStatement(block, handler, finalizer) else {
      fail("expected try")
    }
    assert_eq(tree.kind(block), Block)
    assert_true(handler is Some(_) || finalizer is Some(_))
    if handler is Some(handler) {
      guard tree.data(handler) is CatchClause(parameter, body) else {
        fail("expected catch")
      }
      assert_eq(tree.kind(body), Block)
      if parameter is Some(parameter) {
        assert_eq(tree.identifier_role(parameter), Binding)
        assert_eq(tree.raw_text(parameter), b"e"[:])
        assert_true(tree.data(tree.child_at(body, 0)) is ThrowStatement(_))
      }
    }
    if finalizer is Some(finalizer) {
      assert_eq(tree.kind(finalizer), Block)
    }
    tree.validate()
  }
}

///|
test "label and jump identifiers retain Name roles and canonical spelling is not normalized" {
  for
    bytes in [
      b"a:while(x)break \\u0061;", b"\\u0061:while(x)continue a;", b"\\u{10400}:while(x)break \\u{10400};",
      b"\xe4\xb8\xad:while(x)continue \\u4e2d;", b"\xc3\xa9:e\xcc\x81:;", b"eval:arguments:;",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
    assert_false(result.has_errors(), msg="\{Repr(bytes)}")
    for index in 0..<result.tree.node_count() {
      let id = @ast.NodeId::from_index(index).unwrap()
      match result.tree.data(id) {
        LabeledStatement(label, _)
        | BreakStatement(Some(label))
        | ContinueStatement(Some(label)) =>
          assert_eq(result.tree.identifier_role(label), Name)
        _ => ()
      }
    }
    result.tree.validate()
  }
  for bytes in [b"a:\\u0061:;", b"\xe4\xb8\xad:\\u4e2d:;"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(
      result.diagnostics().any(diagnostic => diagnostic.code == DuplicateLabel),
    )
    result.tree.validate()
  }
}

///|
test "sloppy let await yield labels are distinct from strict reserved names" {
  for name in ["let", "await", "yield"] {
    let bytes = @utf8.encode("\{name}:while(x)continue \{name};")
    for source_type in [@parser.SourceType::Script, CommonJs, Module] {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_eq(result.has_errors(), source_type == Module)
      result.tree.validate()
    }
  }
}
