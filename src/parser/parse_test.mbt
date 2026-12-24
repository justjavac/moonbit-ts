///|
fn input(bytes : BytesView) -> @source.SourceText {
  @source.SourceText(bytes, file_id=@source.FileId::from_index(1).unwrap())
}

///|
test "parse creates a real postorder AST with owning source and byte spans" {
  let backing = b"junkconst x = (1+2);tail"
  let result = @parser.parse(input(backing[4:20]), lang=JavaScript, tokens=true)
  assert_false(result.has_errors())
  let tree = result.tree
  tree.validate()
  assert_eq(tree.node_count(), 8)
  assert_eq(tree.span(tree.root()), { start: 0, end: 16, })
  let variables = tree.child_at(tree.root(), 0)
  let declaration = tree.child_at(variables, 0)
  let name = tree.child_at(declaration, 0)
  assert_eq(tree.raw_text(name).to_owned(), b"x")
  assert_eq(tree.span(name), { start: 6, end: 7, })
  let parens = tree.child_at(declaration, 1)
  assert_eq(tree.kind(parens), ParenthesizedExpression)
  assert_eq(tree.span(parens), { start: 10, end: 15, })
  assert_eq(result.tokens().length(), 10)
}

///|
test "operator precedence and assignment associativity are preserved" {
  let result = @parser.parse(input(b"x=y=1+2*3;"), lang=JavaScript)
  assert_false(result.has_errors())
  let tree = result.tree
  let statement = tree.child_at(tree.root(), 0)
  let assignment = tree.child_at(statement, 0)
  assert_eq(tree.kind(assignment), AssignmentExpression)
  let right = tree.child_at(assignment, 1)
  assert_eq(tree.kind(right), AssignmentExpression)
  let sum = tree.child_at(right, 1)
  assert_true(tree.data(sum) is BinaryExpression(_, _, Add))
  let product = tree.child_at(sum, 1)
  assert_true(tree.data(product) is BinaryExpression(_, _, Multiply))
}

///|
test "functions and calls share child lists and return obeys newline ASI" {
  let result = @parser.parse(
    input(b"function f(a,b){return\n a+b;}f(1,2);"),
    lang=JavaScript,
  )
  assert_false(result.has_errors())
  let tree = result.tree
  tree.validate()
  let function = tree.child_at(tree.root(), 0)
  assert_eq(tree.kind(function), FunctionDeclaration)
  let body = tree.child_at(function, tree.child_count(function) - 1)
  assert_eq(tree.child_count(body), 2)
  let returned = tree.child_at(body, 0)
  assert_eq(tree.child_count(returned), 0)
  let statement = tree.child_at(tree.root(), 1)
  let call = tree.child_at(statement, 0)
  assert_eq(tree.child_count(call), 3)
}

///|
test "syntax recovery advances and returns bounded valid storage" {
  let cases : Array[Bytes] = [
    b"const = ;", b"const x = (", b"1 + ;", b"}", b"let x = 1e;", b"if(x){x=}", b"const x=0xfg",
    b"const x;", b"function ( {",
  ]
  for bytes in cases {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(result.has_errors())
    result.tree.validate()
    assert_false(
      result.diagnostics().any(diagnostic => diagnostic.code == InvalidAst),
    )
    for diagnostic in result.diagnostics() {
      assert_true(result.source().slice(diagnostic.span) is Some(_))
    }
  }
}

///|
test "resource budgets and unsupported languages return structural failures" {
  let source = input(b"const x=1;")
  let limited = @parser.parse(source, lang=JavaScript, max_nodes=2)
  assert_true(limited.has_errors())
  assert_eq(limited.tree.node_count(), 1)
  assert_true(
    limited
    .diagnostics()
    .any(diagnostic => diagnostic.code == NodeBudgetExceeded),
  )
  let work = @parser.parse(source, lang=JavaScript, max_work=source.length())
  assert_true(
    work.diagnostics().any(diagnostic => diagnostic.code == WorkBudgetExceeded),
  )
  let unsupported = @parser.parse(source, lang=Tsx, declaration_file=true)
  assert_eq(unsupported.diagnostics()[0].code, UnsupportedLanguage)
  limited.tree.validate()
  work.tree.validate()
  unsupported.tree.validate()
}

///|
test "all one-byte inputs terminate without hidden AST failures" {
  for code in 0..<256 {
    let bytes : Bytes = [code.to_byte()]
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      max_work=100,
      max_nodes=100,
      max_depth=8,
    )
    result.tree.validate()
    assert_false(
      result.diagnostics().any(diagnostic => diagnostic.code == InvalidAst),
    )
  }
}

///|
test "optional token, comment and paren collections have explicit defaults" {
  let source = input(b"/*c*/const x=(1);")
  let normal = @parser.parse(source, lang=JavaScript)
  assert_eq(normal.tokens().length(), 0)
  assert_eq(normal.comments().length(), 1)
  let stripped = @parser.parse(
    source,
    lang=JavaScript,
    comments=Skip,
    preserve_parens=false,
  )
  assert_false(stripped.has_errors())
  assert_eq(stripped.comments().length(), 0)
  assert_eq(normal.tree.node_count(), stripped.tree.node_count() + 1)
}
