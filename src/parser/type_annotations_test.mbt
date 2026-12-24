///|
test "native TS parses all basic type keywords in each source goal" {
  let source = input(
    b"let a:any,b:unknown,c:never,d:void,e:undefined,f:null,g:boolean,h:number,i:bigint,j:string,k:symbol,l:object,m:this;",
  )
  let keywords : Array[@ast.TypeKeyword] = [
    Any,
    Unknown,
    Never,
    Void,
    Undefined,
    Null,
    Boolean,
    Number,
    BigInt,
    String,
    Symbol,
    Object,
    This,
  ]
  for goal in [@parser.SourceType::Module, Script, CommonJs] {
    let result = @parser.parse(
      source,
      lang=TypeScript,
      source_type=goal,
      tokens=true,
    )
    assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
    result.tree.validate()
    let statement = result.tree.child_at(result.tree.root(), 0)
    assert_eq(result.tree.child_count(statement), keywords.length())
    for i, keyword in keywords {
      let declarator = result.tree.child_at(statement, i)
      guard result.tree.data(declarator)
        is TypedVariableDeclarator(_, annotation, None) else {
        fail("missing typed variable declarator")
      }
      assert_eq(result.tree.data(annotation), KeywordType(keyword))
      assert_eq(result.tree.raw_text(annotation), keyword.spelling())
      assert_eq(result.tree.child_count(declarator), 2)
    }
  }
}

///|
test "TS qualified annotations keep UTF-8 spans, name roles and initializer order" {
  let source = input(
    @utf8.encode("// 😀\nconst n: number.Ω.default = input;"),
  )
  let result = @parser.parse(source, lang=TypeScript)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  tree.validate()
  let statement = tree.child_at(tree.root(), 0)
  let declaration = tree.child_at(statement, 0)
  guard tree.data(declaration)
    is TypedVariableDeclarator(binding, annotation, Some(value)) &&
    tree.data(annotation) is TypeReference(name, arguments) &&
    tree.data(name) is QualifiedTypeName(prefix, final_name) &&
    tree.data(prefix) is QualifiedTypeName(root_name, greek) else {
    fail("missing qualified reference topology")
  }
  assert_eq(arguments.length(), 0)
  assert_eq(tree.span(annotation), { start: 17, end: 34, })
  assert_eq(tree.span(greek), { start: 24, end: 26, })
  assert_eq(tree.raw_text(root_name), b"number")
  assert_eq(tree.raw_text(greek), @utf8.encode("Ω"))
  assert_eq(tree.raw_text(final_name), b"default")
  assert_eq(tree.identifier_role(root_name), Reference)
  assert_eq(tree.identifier_role(final_name), Name)
  assert_eq(tree.identifier_role(binding), Binding)
  assert_eq(tree.child_at(declaration, 2), value)
}

///|
test "missing TS annotations and qualified names recover before the next declaration" {
  let cases : Array[(Bytes, @source.Span)] = [
    (b"let value: = item;\nlet next: number;", { start: 11, end: 12, }),
    (b"let value: pkg.\nlet next: number;", { start: 15, end: 15, }),
  ]
  for (bytes, diagnostic_span) in cases {
    let result = @parser.parse(input(bytes), lang=TypeScript)
    let tree = result.tree
    tree.validate()
    assert_eq(result.diagnostics().length(), 1)
    assert_eq(result.diagnostics()[0].code, ExpectedToken)
    assert_eq(result.diagnostics()[0].span, diagnostic_span)
    assert_eq(tree.child_count(tree.root()), 2)
    let first = tree.child_at(tree.child_at(tree.root(), 0), 0)
    assert_true((tree.flags(first) & @ast.RECOVERED) != 0U)
    let next = tree.child_at(tree.child_at(tree.root(), 1), 0)
    guard tree.data(next) is TypedVariableDeclarator(binding, annotation, None) else {
      fail("the next annotation was consumed during recovery")
    }
    assert_eq(tree.raw_text(binding), b"next")
    assert_eq(tree.data(annotation), KeywordType(Number))
  }
}

///|
test "TS annotation work is bounded and JavaScript still rejects a type colon" {
  let source = input(b"let x: A.B.C.D;")
  let js = @parser.parse(source, lang=JavaScript)
  assert_true(js.has_errors())
  for index in 0..<js.tree.node_count() {
    let id = @ast.NodeId::from_index(index).unwrap()
    assert_true(js.tree.kind(id).id() <= 81U)
  }
  let ts = @parser.parse(source, lang=TypeScript, max_nodes=5)
  assert_eq(ts.tree.lang(), TypeScript)
  assert_eq(ts.tree.node_count(), 1)
  assert_true(ts.diagnostics().any(item => item.code == NodeBudgetExceeded))
  ts.tree.validate()
}
