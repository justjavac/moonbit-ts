///|
test "function expression fields preserve names parameters expression islands and body" {
  let result = @parser.parse(
    input(
      b"const f=function inner(a,[b=seed,,...tail],{[key]:value,short=init},...rest){return new.target;};",
    ),
    lang=JavaScript,
  )
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  tree.validate()
  guard tree.data(tree.child_at(tree.root(), 0))
    is VariableStatement(Const, declarations) else {
    fail("declaration")
  }
  guard tree.data(tree.list_at(declarations, 0))
    is VariableDeclarator(_, Some(function)) else {
    fail("initializer")
  }
  guard tree.data(function)
    is FunctionExpression(Some(name), types, parameters, None, body) else {
    fail("function expression")
  }
  assert_eq(types.length(), 0)
  assert_eq(parameters.length(), 4)
  assert_eq(tree.raw_text(name), b"inner")
  assert_eq(tree.identifier_role(name), @ast.IdentifierRole::Binding)
  assert_eq(tree.child_count(function), 6)
  assert_eq(tree.child_at(function, 0), name)
  assert_eq(tree.child_at(function, 5), body)
  let first = tree.list_at(parameters, 0)
  assert_eq(tree.raw_text(first), b"a")
  assert_eq(tree.identifier_role(first), @ast.IdentifierRole::Binding)
  guard tree.data(tree.list_at(parameters, 1)) is ArrayPattern(elements) else {
    fail("array parameter")
  }
  assert_eq(elements.length(), 3)
  guard tree.data(tree.list_at(elements, 0))
    is AssignmentPattern(binding, initializer) else {
    fail("default")
  }
  assert_eq(tree.raw_text(binding), b"b")
  assert_eq(tree.identifier_role(binding), @ast.IdentifierRole::Binding)
  assert_eq(tree.raw_text(initializer), b"seed")
  assert_eq(tree.identifier_role(initializer), @ast.IdentifierRole::Reference)
  assert_eq(tree.kind(tree.list_at(elements, 1)), @ast.NodeKind::ArrayHole)
  guard tree.data(tree.list_at(elements, 2)) is RestElement(tail) else {
    fail("array rest")
  }
  assert_eq(tree.raw_text(tail), b"tail")
  assert_eq(tree.identifier_role(tail), @ast.IdentifierRole::Binding)
  guard tree.data(tree.list_at(parameters, 2)) is ObjectPattern(properties) else {
    fail("object parameter")
  }
  guard tree.data(tree.list_at(properties, 0))
    is PatternProperty(key, value, false, true) else {
    fail("computed field")
  }
  assert_eq(tree.raw_text(key), b"key")
  assert_eq(tree.identifier_role(key), @ast.IdentifierRole::Reference)
  assert_eq(tree.raw_text(value), b"value")
  assert_eq(tree.identifier_role(value), @ast.IdentifierRole::Binding)
  guard tree.data(tree.list_at(properties, 1))
    is PatternProperty(short_key, default_value, true, false) else {
    fail("shorthand field")
  }
  assert_eq(tree.identifier_role(short_key), @ast.IdentifierRole::Name)
  guard tree.data(default_value) is AssignmentPattern(short, init) else {
    fail("shorthand default")
  }
  assert_eq(tree.identifier_role(short), @ast.IdentifierRole::Binding)
  assert_eq(tree.identifier_role(init), @ast.IdentifierRole::Reference)
  guard tree.data(tree.list_at(parameters, 3)) is RestElement(rest) else {
    fail("formal rest")
  }
  assert_eq(tree.raw_text(rest), b"rest")
  assert_eq(tree.identifier_role(rest), @ast.IdentifierRole::Binding)
  guard tree.data(tree.child_at(body, 0)) is ReturnStatement(Some(meta)) else {
    fail("return")
  }
  assert_true(tree.data(meta) is MetaProperty(_, _))
}

///|
test "anonymous expressions omit only the name child and parameter new target is allowed" {
  let result = @parser.parse(
    input(
      b"const f=function(a=new.target){return a;};(function inner(){return new.target;})();",
    ),
    lang=JavaScript,
  )
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  guard tree.data(tree.child_at(tree.root(), 0))
    is VariableStatement(_, declarations) else {
    fail("variable")
  }
  guard tree.data(tree.list_at(declarations, 0))
    is VariableDeclarator(_, Some(function)) else {
    fail("initializer")
  }
  guard tree.data(function)
    is FunctionExpression(None, types, parameters, None, body) else {
    fail("anonymous")
  }
  assert_eq(types.length(), 0)
  assert_eq(parameters.length(), 1)
  assert_eq(tree.child_count(function), 2)
  assert_eq(tree.child_at(function, 0), tree.list_at(parameters, 0))
  assert_eq(tree.child_at(function, 1), body)
  guard tree.data(tree.list_at(parameters, 0)) is AssignmentPattern(name, meta) else {
    fail("default")
  }
  assert_eq(tree.identifier_role(name), @ast.IdentifierRole::Binding)
  assert_true(tree.data(meta) is MetaProperty(_, _))
  tree.validate()
}

///|
test "function Unicode header spans and UTF16 coordinates remain source byte based" {
  let bytes = @utf8.encode(
    "/*😀*/\r\nconst f=function 函(𐐀=1,...余){return 𐐀;};",
  )
  for preserve in [false, true] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      preserve_parens=preserve,
    )
    assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
    let tree = result.tree
    guard tree.data(tree.child_at(tree.root(), 0))
      is VariableStatement(_, declarations) else {
      fail("variable")
    }
    guard tree.data(tree.list_at(declarations, 0))
      is VariableDeclarator(_, Some(function)) else {
      fail("initializer")
    }
    guard tree.data(function)
      is FunctionExpression(Some(name), _, parameters, _, body) else {
      fail("function")
    }
    assert_eq(tree.span(function), { start: 18, end: 59, })
    assert_eq(tree.span(name), { start: 27, end: 30, })
    guard tree.data(tree.list_at(parameters, 0)) is AssignmentPattern(target, _) else {
      fail("default")
    }
    assert_eq(tree.span(target), { start: 31, end: 35, })
    let rest = tree.list_at(parameters, 1)
    assert_eq(tree.span(rest), { start: 38, end: 44, })
    guard tree.data(rest) is RestElement(rest_name) else { fail("rest") }
    assert_eq(tree.span(rest_name), { start: 41, end: 44, })
    guard tree.data(tree.child_at(body, 0)) is ReturnStatement(Some(reference)) else {
      fail("return")
    }
    assert_eq(tree.span(reference), { start: 53, end: 57, })
    let map = @source.LineMap(result.source())
    assert_eq(map.position(27), {
      byte_offset: 27,
      utf16_offset: 25,
      line: 1,
      column: 17,
    })
    assert_eq(map.position(31), {
      byte_offset: 31,
      utf16_offset: 27,
      line: 1,
      column: 19,
    })
    assert_eq(map.position(41), {
      byte_offset: 41,
      utf16_offset: 35,
      line: 1,
      column: 27,
    })
    assert_eq(map.position(53), {
      byte_offset: 53,
      utf16_offset: 45,
      line: 1,
      column: 37,
    })
    assert_eq(tree.identifier_role(reference), @ast.IdentifierRole::Reference)
    assert_eq(result.comments().length(), 1)
    tree.validate()
  }
}
