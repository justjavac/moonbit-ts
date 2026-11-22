///|
test "Tc39 resource declarations share native fields and explicit scope owners" {
  let scoped : Array[Bytes] = [
    b"{using x=src;}", b"{using x=src,y=f(x);}", b"function f(){using x=src;return x;}",
    b"function* f(){using x=src;yield x;}", b"const f=()=>{using x=src;return x;};",
    b"switch(x){case 0:using v=src;break;default:using w=src;}", b"{using await=1,yield=2;}",
    b"{using of=src;}", b"{using using=src;}", b"for(using x=src;test;){break;}",
    b"for(using of=src;test;){break;}", b"for(using x of xs){}", b"for(using \\u006ff of xs){}",
    b"async function f(){await using x=src;return x;}", b"const f=async()=>{await using x=src;for await(using y of xs){return y;}};",
    b"async function* f(){await using x=src;yield x;}",
  ]
  let mut policies = 0
  for bytes in scoped {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
      resource_management=Tc39V1,
    )
    assert_false(
      result.has_errors(),
      msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
    )
    policies += verify_expression_modes(
      bytes,
      source_type=Script,
      resource_management=Tc39V1,
    )
  }
  for source_type in [@parser.SourceType::Module, CommonJs] {
    for bytes in [b"using x=src;", b"using x=src,y=f(x);", b"using of=src;"] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        source_type~,
        resource_management=Tc39V1,
      )
      assert_false(
        result.has_errors(),
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      policies += verify_expression_modes(
        bytes,
        source_type~,
        resource_management=Tc39V1,
      )
    }
  }
  for
    bytes in [
      b"await using x=src;", b"for(await using x of xs){}", b"for await(using x of xs){}",
      b"for await(await using x of xs){}", b"for(await using of of xs){}",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Module,
      resource_management=Tc39V1,
    )
    assert_false(
      result.has_errors(),
      msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
    )
    policies += verify_expression_modes(
      bytes,
      source_type=Module,
      resource_management=Tc39V1,
    )
  }
  assert_eq(policies, 216)
}

///|
test "resource async hint and for await iteration remain independent direct fields" {
  for
    (bytes, kind, iteration) in [
      (b"for(using x of xs){}", @ast.VariableKind::Using, false),
      (b"for(await using x of xs){}", AwaitUsing, false),
      (b"for await(using x of xs){}", Using, true),
      (b"for await(await using x of xs){}", AwaitUsing, true),
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      resource_management=Tc39V1,
    )
    assert_false(result.has_errors())
    let tree = result.tree
    let loop_node = tree.child_at(tree.root(), 0)
    guard tree.data(loop_node) is ForOfStatement(left, right, body, actual) else {
      fail("expected for-of fields")
    }
    assert_eq(actual, iteration)
    assert_eq((tree.flags(loop_node) & @ast.FOR_AWAIT) != 0U, iteration)
    guard tree.data(left) is VariableStatement(actual_kind, declarations) else {
      fail("expected resource declaration")
    }
    assert_eq(actual_kind, kind)
    assert_eq(declarations.length(), 1)
    let declaration = tree.list_at(declarations, 0)
    guard tree.data(declaration) is VariableDeclarator(binding, None) else {
      fail("iteration resources have no initializer")
    }
    assert_eq(tree.raw_text(binding), b"x")
    assert_eq(tree.identifier_role(binding), Binding)
    assert_eq(tree.raw_text(right), b"xs")
    assert_eq(tree.identifier_role(right), Reference)
    assert_eq(tree.kind(body), Block)
    assert_eq(tree.child_at(loop_node, 0), left)
    assert_eq(tree.child_at(loop_node, 1), right)
    assert_eq(tree.child_at(loop_node, 2), body)
    tree.validate()
  }
}

///|
test "resource lookahead preserves ordinary using and refined await expression islands" {
  let sources : Array[Bytes] = [
    b"using;using=1;using.x;using(x);({using:1,using(){return using;}});", b"using\nx=1;",
    b"using /*\n*/ x=1;", b"using[a]=src;", b"\\u0075sing=src;", b"for(using of xs){}",
    b"for((using) of xs){}", b"for((let)[0] in xs){}", b"for((let)[0].x in xs){}",
    b"for((let).x[0] in xs){}", b"await using;await using(x);await using.x;", b"await using\nx=1;",
    b"await\nusing;", b"{using/*ok*/x=src;}await/*ok*/using/*ok*/y=src;", b"await \\u0075sing;",
  ]
  let mut policies = 0
  for bytes in sources {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Module,
      resource_management=Tc39V1,
    )
    // Sloppy let references retain their own source goal.
    let source_type : @parser.SourceType = if bytes.has_prefix(b"for((let") {
      Script
    } else {
      Module
    }
    let actual = if source_type == Script {
      @parser.parse(
        input(bytes),
        lang=JavaScript,
        source_type~,
        resource_management=Tc39V1,
      )
    } else {
      result
    }
    assert_false(
      actual.has_errors(),
      msg="\{Repr(bytes)} \{Repr(actual.diagnostics())}",
    )
    policies += verify_expression_modes(
      bytes,
      source_type~,
      resource_management=Tc39V1,
    )
  }
  assert_eq(policies, 120)
}

///|
test "resource declarations enforce local names initializer NoIn and Await boundaries" {
  let invalid : Array[(Bytes, @parser.SourceType, @diagnostics.Code)] = [
    (b"using x=src;", Script, InvalidResourceScope),
    (b"{using x;}", Script, MissingInitializer),
    (b"{using let=src;}", Script, InvalidBindingIdentifier),
    (b"{using \\u006cet=src;}", Script, InvalidBindingIdentifier),
    (b"{using x=src,\\u0078=src;}", Script, DuplicateBinding),
    (b"{using x=src,[y]=src;}", Script, InvalidBindingIdentifier),
    (b"using await=src;", Module, InvalidBindingIdentifier),
    (b"function* f(){using yield=src;}", Script, InvalidBindingIdentifier),
    (b"function f(){await using x=src;}", Script, ExpectedToken),
    (
      b"async function f(){function g(){await using x=src;}}",
      Script,
      ExpectedToken,
    ),
    (
      b"async function f(){const g=()=>{await using x=src;};}",
      Script,
      ExpectedToken,
    ),
    (b"if(x)using y=src;", Script, UnexpectedToken),
    (b"label:using y=src;", Script, UnexpectedToken),
    (b"while(x)using y=src;", Script, UnexpectedToken),
    (b"for(using x in xs){}", Script, InvalidForHead),
    (b"for(using x=src of xs){}", Script, InvalidForHead),
    (b"for(using x,y of xs){}", Script, InvalidForHead),
    (b"for(using x;;){}", Script, MissingInitializer),
    (b"for(await using x in xs){}", Module, InvalidForHead),
    (b"for(using of of xs){}", Script, ExpectedToken),
    (b"for await(using of of xs){}", Module, ExpectedToken),
    (b"for(using x=key in src;;){}", Script, InvalidForHead),
  ]
  let mut policies = 0
  for (bytes, source_type, code) in invalid {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type~,
      resource_management=Tc39V1,
    )
    assert_true(
      result.diagnostics().any(d => d.code == code),
      msg="\{Repr(bytes)} expected=\{Repr(code)} actual=\{Repr(result.diagnostics())}",
    )
    policies += verify_expression_modes(
      bytes,
      source_type~,
      resource_management=Tc39V1,
    )
  }
  for
    bytes in [
      b"{\\u0075sing x=src;}", b"await\\u0075sing x=src;", b"await\nusing x=src;",
      b"for(using\nx of xs){}",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      resource_management=Tc39V1,
    )
    assert_true(result.has_errors(), msg="\{Repr(bytes)}")
    policies += verify_expression_modes(bytes, resource_management=Tc39V1)
  }
  assert_eq(policies, 208)
}

///|
test "ordinary lexical and catch pattern BoundNames use canonical duplicate obligations" {
  for
    bytes in [
      b"let {a,b:a}=src;", b"const [a,a]=src;", b"let a=0,\\u0061=1;", b"for(let [a,a] of xs){}",
      b"for(const {a,b:a} in src){}", b"try{}catch([a,a]){}", b"try{}catch({a,b:\\u0061}){}",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_true(
      result.diagnostics().any(d => d.code == DuplicateBinding),
      msg="\{Repr(bytes)}",
    )
    ignore(verify_expression_modes(bytes, source_type=Script))
  }
  for
    bytes in [
      b"var [a,a]=src;", b"for(var {a,b:a} in src){}", b"try{}catch({let}){}", b"let {a:a=other,b:b}=src;",
      b"try{}catch({[a]:b=()=>a}){}",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(
      result.has_errors(),
      msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
    )
    ignore(verify_expression_modes(bytes, source_type=Script))
  }
}
