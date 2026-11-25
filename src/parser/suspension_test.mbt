///|
test "async generator AST preserves byte fields flags nullable yield and UTF16 coordinates" {
  let bytes = @utf8.encode(
    "/*😀*/\r\nasync function* 函(𐐀=1,...余){yield await 𐐀;yield* 余;yield;}",
  )
  for preserve_parens in [false, true] {
    let result = @parser.parse(input(bytes), lang=JavaScript, preserve_parens~)
    assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
    let tree = result.tree
    let function = tree.child_at(tree.root(), 0)
    guard tree.data(function)
      is FunctionDeclaration(Some(name), types, parameters, None, body) else {
      fail("async generator declaration")
    }
    assert_eq(tree.flags(function), @ast.ASYNC | @ast.GENERATOR)
    assert_eq(tree.span(function), { start: 10, end: 80, })
    assert_eq(tree.span(name), { start: 26, end: 29, })
    assert_eq(tree.raw_text(name), @utf8.encode("函"))
    assert_eq(tree.identifier_role(name), Binding)
    assert_eq(types.length(), 0)
    assert_eq(parameters.length(), 2)
    assert_eq(tree.child_count(function), 4)
    assert_eq(tree.child_at(function, 3), body)
    assert_eq(tree.span(body), { start: 44, end: 80, })
    let rest = tree.list_at(parameters, 1)
    assert_eq(tree.span(rest), { start: 37, end: 43, })
    guard tree.data(tree.child_at(body, 0)) is ExpressionStatement(first) else {
      fail("first statement")
    }
    guard tree.data(first) is YieldExpression(Some(awaited), false) else {
      fail("plain yield argument")
    }
    assert_eq(tree.span(first), { start: 45, end: 61, })
    guard tree.data(awaited) is AwaitExpression(value) else {
      fail("await operand")
    }
    assert_eq(tree.span(awaited), { start: 51, end: 61, })
    assert_eq(tree.span(value), { start: 57, end: 61, })
    assert_eq(tree.raw_text(value), @utf8.encode("𐐀"))
    assert_eq(tree.identifier_role(value), Reference)
    assert_eq(tree.child_count(first), 1)
    assert_eq(tree.child_at(first, 0), awaited)
    assert_eq(tree.child_count(awaited), 1)
    assert_eq(tree.child_at(awaited, 0), value)
    guard tree.data(tree.child_at(body, 1)) is ExpressionStatement(second) else {
      fail("second statement")
    }
    guard tree.data(second) is YieldExpression(Some(delegated), true) else {
      fail("delegated yield")
    }
    assert_eq(tree.span(second), { start: 62, end: 72, })
    assert_eq(tree.span(delegated), { start: 69, end: 72, })
    guard tree.data(tree.child_at(body, 2)) is ExpressionStatement(third) else {
      fail("third statement")
    }
    assert_eq(tree.data(third), YieldExpression(None, false))
    assert_eq(tree.span(third), { start: 73, end: 78, })
    assert_eq(tree.child_count(third), 0)
    let map = @source.LineMap(result.source())
    assert_eq(map.position(26).line, 1)
    assert_eq(map.position(26).column, 16)
    assert_eq(map.position(57).column, 41)
    assert_eq(map.position(61).column, 43)
    tree.validate()
  }
}

///|
test "suspension diagnostics retain actual keyword expression duplicate and power byte spans" {
  let cases : Array[(Bytes, @diagnostics.Code, Bytes)] = [
    (b"async function f(a=await value){}", AwaitInParameters, b"await value"),
    (b"function* f(a=yield value){}", YieldInParameters, b"yield value"),
    (
      b"async function f(){const g=(a=await value)=>a;}",
      AwaitInParameters,
      b"await value",
    ),
    (
      b"function* f(){const g=({[yield value]:x})=>x;}",
      YieldInParameters,
      b"yield value",
    ),
    (b"async function f(a=1,\\u0061){}", DuplicateParameter, b"\\u0061"),
    (b"async function f(){await value**2;}", InvalidExponentiation, b"**"),
    (
      b"async function f(){\\u0061wait value;}",
      InvalidEscapedOperator,
      b"\\u0061wait",
    ),
    (
      b"function* f(){\\u0079ield value;}",
      InvalidEscapedOperator,
      b"\\u0079ield",
    ),
  ]
  for (bytes, code, spelling) in cases {
    for preserve_parens in [false, true] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        source_type=Script,
        preserve_parens~,
      )
      let diagnostics = result.diagnostics().filter(d => d.code == code)
      assert_eq(
        diagnostics.length(),
        1,
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      assert_eq(result.source().slice(diagnostics[0].span), Some(spelling[:]))
      result.tree.validate()
    }
  }
  let bytes = @utf8.encode("async function 函(𐐀=1,\\u{10400}){}")
  let result = @parser.parse(input(bytes), lang=JavaScript, source_type=Script)
  assert_eq(result.diagnostics().length(), 1)
  assert_eq(result.diagnostics()[0].code, DuplicateParameter)
  assert_eq(
    result.source().slice(result.diagnostics()[0].span),
    Some(b"\\u{10400}"[:]),
  )
  result.tree.validate()
}
