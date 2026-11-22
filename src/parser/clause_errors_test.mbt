///|
test "switch rejects duplicate defaults and retains later clauses after missing bodies" {
  let duplicate = @parser.parse(
    input(b"switch(x){default:;case 0:;default:;}"),
    lang=JavaScript,
  )
  assert_eq(duplicate.diagnostics().length(), 1)
  assert_eq(duplicate.diagnostics()[0].code, DuplicateDefault)
  duplicate.tree.validate()
  let missing = @parser.parse(
    input(b"switch(x){case 0:if(a)case 1:break;}"),
    lang=JavaScript,
  )
  assert_eq(missing.diagnostics().length(), 1)
  assert_eq(missing.diagnostics()[0].code, ExpectedToken)
  guard missing.tree.data(missing.tree.child_at(missing.tree.root(), 0))
    is SwitchStatement(_, cases) else {
    fail("expected switch")
  }
  assert_eq(cases.length(), 2)
  missing.tree.validate()
}

///|
test "try requires a clause and rejects reversed or repeated catch finally and bad bindings" {
  for
    bytes in [
      b"try{}", b"try{}catch{}catch{}", b"try{}finally{}catch(e){}", b"try{}finally{}finally{}",
      b"try{}catch(){}", b"try{}catch(e,f){}", b"try{}catch(eval){}", b"try{}catch(arguments){}",
      b"try{}catch(\\u0065val){}", b"try{}catch([eval]){}",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(result.has_errors(), msg="\{Repr(bytes)}")
    assert_false(
      result.diagnostics().any(diagnostic => diagnostic.code == InvalidAst),
    )
    result.tree.validate()
  }
  for bytes in [b"try catch(e){}", b"try{}catch(e)finally{}", b"try{}finally"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(result.has_errors())
    assert_false(
      result.diagnostics().any(diagnostic => diagnostic.code == InvalidAst),
    )
    result.tree.validate()
  }
  for bytes in [b"try{}catch(eval){}", b"try{}catch(let){}"] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(result.has_errors())
  }
}

///|
test "with checks strict goal and single positions reject lexical or async declarations" {
  for source_type in [@parser.SourceType::Module, Script, CommonJs] {
    let result = @parser.parse(
      input(b"with(obj)debugger;"),
      lang=JavaScript,
      source_type~,
    )
    assert_eq(result.has_errors(), source_type == Module)
    if source_type == Module {
      assert_eq(result.diagnostics()[0].code, StrictWith)
    }
    result.tree.validate()
  }
  for bytes in [b"with(x)let y=0;", b"L:const x=0;", b"L:async function f(){}"] {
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
test "deep labels and nested clauses respect work depth node and owning result boundaries" {
  let bytes = @utf8.encode("L:".repeat(128) + ";")
  let result = @parser.parse(
    input(bytes),
    lang=JavaScript,
    max_depth=16,
    max_work=100000,
  )
  assert_true(
    result
    .diagnostics()
    .any(diagnostic => diagnostic.code == WorkBudgetExceeded),
  )
  assert_eq(result.tree.node_count(), 1)
  result.tree.validate()
  for
    bytes in [
      b"L:while(x)continue L;", b"switch(x){case 0:break;}", b"try{}catch(e){}finally{}",
    ] {
    let original = input(bytes)
    let kept = @parser.parse(original, lang=JavaScript)
    assert_false(kept.has_errors())
    let stopped = @parser.parse(
      original.revise(bytes).unwrap(),
      lang=JavaScript,
      max_nodes=2,
    )
    assert_true(
      stopped
      .diagnostics()
      .any(diagnostic => diagnostic.code == NodeBudgetExceeded),
    )
    assert_eq(stopped.tree.node_count(), 1)
    kept.tree.validate()
    assert_eq(kept.source().bytes(), bytes[:])
  }
  for bytes in [b"L:\\u{110000}:;", b"L:while(x)break \\u{110000};"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(result.has_errors())
    assert_false(
      result.diagnostics().any(diagnostic => diagnostic.code == InvalidAst),
    )
    result.tree.validate()
  }
}

///|
test "empty switch uses three nodes six advances and charged arrow lookahead" {
  let source = input(b"switch(x){}")
  let result = @parser.parse(
    source,
    lang=JavaScript,
    max_nodes=3,
    max_work=source.length() + 7,
  )
  assert_false(result.has_errors())
  assert_eq(result.tree.node_count(), 3)
  assert_eq(result.tree.extras_count(), 1)
  for
    (nodes, work, expected) in [
      (2, source.length() + 7, @diagnostics.Code::NodeBudgetExceeded),
      (3, source.length() + 6, WorkBudgetExceeded),
    ] {
    let stopped = @parser.parse(
      source,
      lang=JavaScript,
      max_nodes=nodes,
      max_work=work,
    )
    assert_eq(stopped.diagnostics().length(), 1)
    assert_eq(stopped.diagnostics()[0].code, expected)
    assert_eq(stopped.tree.node_count(), 1)
    stopped.tree.validate()
  }
}
