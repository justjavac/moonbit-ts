///|
test "object method AST retains HomeObject super byte spans and UTF16 coordinates" {
  let bytes = @utf8.encode(
    "/*😀*/\r\nconst o={async *函(𐐀=1,...余){yield await super.值;}};",
  )
  for preserve_parens in [false, true] {
    let result = @parser.parse(input(bytes), lang=JavaScript, preserve_parens~)
    assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
    let tree = result.tree
    let declaration = tree.child_at(tree.child_at(tree.root(), 0), 0)
    let object_node = tree.child_at(declaration, 1)
    assert_eq(tree.span(object_node), { start: 18, end: 69, })
    let property = tree.child_at(object_node, 0)
    guard tree.data(property)
      is ObjectProperty(key, value, Init, true, false, false) else {
      fail("async generator method property")
    }
    assert_eq(tree.span(property), { start: 19, end: 68, })
    assert_eq(tree.span(key), { start: 26, end: 29, })
    assert_eq(tree.identifier_role(key), Name)
    assert_eq(tree.raw_text(key), @utf8.encode("函"))
    assert_eq(tree.child_at(property, 0), key)
    assert_eq(tree.child_at(property, 1), value)
    guard tree.data(value)
      is FunctionExpression(None, types, parameters, None, body) else {
      fail("anonymous method function")
    }
    assert_eq(tree.span(value), { start: 29, end: 68, })
    assert_eq(tree.flags(value), @ast.ASYNC | @ast.GENERATOR)
    assert_eq(types.length(), 0)
    assert_eq(parameters.length(), 2)
    assert_eq(tree.child_count(value), 3)
    assert_eq(tree.child_at(value, 2), body)
    assert_eq(tree.span(body), { start: 44, end: 68, })
    let rest = tree.list_at(parameters, 1)
    assert_eq(tree.span(rest), { start: 37, end: 43, })
    let yielded = tree.child_at(tree.child_at(body, 0), 0)
    guard tree.data(yielded) is YieldExpression(Some(awaited), false) else {
      fail("yield argument")
    }
    assert_eq(tree.span(yielded), { start: 45, end: 66, })
    guard tree.data(awaited) is AwaitExpression(access) else {
      fail("await operand")
    }
    assert_eq(tree.span(awaited), { start: 51, end: 66, })
    guard tree.data(access) is MemberExpression(base, name, false, false) else {
      fail("super member")
    }
    assert_eq(tree.span(access), { start: 57, end: 66, })
    assert_eq(tree.data(base), SuperExpression)
    assert_eq(tree.span(base), { start: 57, end: 62, })
    assert_eq(tree.child_count(base), 0)
    assert_eq(tree.span(name), { start: 63, end: 66, })
    assert_eq(tree.identifier_role(name), Name)
    assert_eq(tree.raw_text(name), @utf8.encode("值"))
    let map = @source.LineMap(result.source())
    assert_eq(map.position(26).line, 1)
    assert_eq(map.position(26).column, 16)
    assert_eq(map.position(30).column, 18)
    assert_eq(map.position(34).column, 20)
    assert_eq(map.position(57).column, 41)
    tree.validate()
  }
}

///|
test "object property forms distinguish accessors ordinary prefix names and function values" {
  let bytes = b"({m(){},get x(){},set x(v){},async a(){},*g(){},async *ag(){},async(){},get(){},set(){},[k](){},data:function(){},__proto__(){},__proto__:null});"
  let result = @parser.parse(
    input(bytes),
    lang=JavaScript,
    preserve_parens=false,
  )
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  let object_node = primary(result)
  guard tree.data(object_node) is ObjectExpression(properties) else {
    fail("object expression")
  }
  assert_eq(properties.length(), 13)
  let expected : Array[(@ast.PropertyKind, Bool, Bool, UInt32, Int32)] = [
    (Init, true, false, 0U, 0),
    (Get, false, false, 0U, 0),
    (Set, false, false, 0U, 1),
    (Init, true, false, @ast.ASYNC, 0),
    (Init, true, false, @ast.GENERATOR, 0),
    (Init, true, false, @ast.ASYNC | @ast.GENERATOR, 0),
    (Init, true, false, 0U, 0),
    (Init, true, false, 0U, 0),
    (Init, true, false, 0U, 0),
    (Init, true, true, 0U, 0),
    (Init, false, false, 0U, 0),
    (Init, true, false, 0U, 0),
  ]
  for index, (kind, is_method, computed, flags, count) in expected {
    let property = tree.list_at(properties, index)
    guard tree.data(property)
      is ObjectProperty(
        key,
        value,
        actual_kind,
        actual_method,
        false,
        actual_computed,
      ) else {
      fail("property fields")
    }
    assert_eq(actual_kind, kind)
    assert_eq(actual_method, is_method)
    assert_eq(actual_computed, computed)
    assert_eq(tree.flags(value), flags)
    assert_eq(
      tree.identifier_role(key),
      if computed {
        Reference
      } else {
        Name
      },
    )
    guard tree.data(value)
      is FunctionExpression(None, types, parameters, None, body) else {
      fail("function fields")
    }
    assert_eq(types.length(), 0)
    assert_eq(parameters.length(), count)
    assert_eq(tree.kind(body), Block)
    if is_method || kind != Init {
      let start = tree.span(value).start
      assert_eq(
        result.source().slice({ start, end: start + 1, }),
        Some(b"("[:]),
      )
    }
  }
  tree.validate()
}

///|
test "method diagnostics preserve independent accessor super and header identities" {
  let cases : Array[(Bytes, @diagnostics.Code, Bytes)] = [
    (b"({get x(a){}});", InvalidAccessorParameters, b"(a)"),
    (b"({set x(){}});", InvalidAccessorParameters, b"()"),
    (b"({set x(...a){}});", InvalidAccessorParameters, b"(...a)"),
    (b"({set x(a,b){}});", InvalidAccessorParameters, b"(a,b)"),
    (b"super.x;", InvalidSuperProperty, b"super"),
    (b"super();", InvalidSuperCall, b"super"),
    (b"({m(){super();}});", InvalidSuperCall, b"super"),
    (b"({m(){super;}});", InvalidSuperExpression, b"super"),
    (b"({m(){super?.x;}});", InvalidSuperExpression, b"super"),
    (b"({m(){super.#x;}});", InvalidPrivateName, b"#x"),
    (b"({m(){new super();}});", InvalidNewCallee, b"new super"),
    (b"({m(a,\\u0061){}});", DuplicateParameter, b"\\u0061"),
    (b"({async m(a=await value){}});", AwaitInParameters, b"await value"),
    (b"({*m(a=yield value){}});", YieldInParameters, b"yield value"),
    (b"({m(a=1){'use strict';}});", StrictNonSimpleParameters, b"'use strict'"),
    (b"({\\u0061sync m(){}});", UnexpectedToken, b"\\u0061sync"),
    (b"({g\\u0065t x(){}});", UnexpectedToken, b"g\\u0065t"),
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
}
