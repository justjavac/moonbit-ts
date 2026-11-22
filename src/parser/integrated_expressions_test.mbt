///|
test "conditional sequence assignment template array and object productions compose with stable roles" {
  let bytes = b"f(a?b:c,x=(y,z),tag`h${a,b?c:d}t`,{[u in v]:[w,,...x]});"
  for preserve_parens in [false, true] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      preserve_parens~,
      tokens=true,
    )
    assert_false(result.has_errors())
    let tree = result.tree
    guard tree.data(primary(result)) is CallExpression(callee, arguments, false) else {
      fail("expected call")
    }
    assert_eq(tree.raw_text(callee), b"f"[:])
    assert_eq(arguments.length(), 4)
    assert_eq(low_shape(tree, tree.list_at(arguments, 0)), "cond(a,b,c)")
    assert_eq(
      low_shape(tree, tree.list_at(arguments, 1)),
      "assign(=,x,seq(y,z))",
    )
    guard tree.data(tree.list_at(arguments, 2))
      is TaggedTemplateExpression(tag, literal) else {
      fail("expected tagged template")
    }
    assert_eq(tree.raw_text(tag), b"tag"[:])
    guard tree.data(literal) is TemplateLiteral(quasis, substitutions) else {
      fail("expected template literal")
    }
    assert_eq(quasis.length(), 2)
    assert_eq(substitutions.length(), 1)
    assert_eq(
      low_shape(tree, tree.list_at(substitutions, 0)),
      "seq(a,cond(b,c,d))",
    )
    guard tree.data(tree.list_at(arguments, 3)) is ObjectExpression(properties) else {
      fail("expected object")
    }
    assert_eq(properties.length(), 1)
    guard tree.data(tree.list_at(properties, 0))
      is ObjectProperty(key, value, Init, false, false, true) else {
      fail("expected computed init property")
    }
    assert_eq(low_shape(tree, key), "bin(in,u,v)")
    guard tree.data(value) is ArrayExpression(elements) else {
      fail("expected array")
    }
    assert_eq(elements.length(), 3)
    assert_eq(tree.raw_text(tree.list_at(elements, 0)), b"w"[:])
    assert_eq(tree.kind(tree.list_at(elements, 1)), ArrayHole)
    guard tree.data(tree.list_at(elements, 2)) is SpreadElement(spread) else {
      fail("expected spread")
    }
    assert_eq(tree.raw_text(spread), b"x"[:])
    tree.validate()
  }
}

///|
test "constructor logical nullish conditional and update boundaries compose without lost facts" {
  let bytes = b"new (a||b)(x??y).p?.(z)[q?u:/r/];++obj[x?y:z];"
  for preserve_parens in [false, true] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      preserve_parens~,
      tokens=true,
    )
    assert_false(result.has_errors())
    let tree = result.tree
    assert_eq(tree.child_count(tree.root()), 2)
    let first = tree.child_at(tree.child_at(tree.root(), 0), 0)
    guard tree.data(first) is ChainExpression(chain) else {
      fail("expected one continuous chain")
    }
    guard tree.data(chain) is MemberExpression(call, key, true, false) else {
      fail("expected computed continuation")
    }
    assert_eq(low_shape(tree, key), "cond(q,u,/r/)")
    guard tree.data(call) is CallExpression(property, args, true) else {
      fail("expected optional call")
    }
    assert_eq(args.length(), 1)
    assert_eq(tree.raw_text(tree.list_at(args, 0)), b"z"[:])
    guard tree.data(property)
      is MemberExpression(constructed, name, false, false) else {
      fail("expected constructor property")
    }
    assert_eq(tree.identifier_role(name), Name)
    guard tree.data(constructed)
      is NewExpression(callee, constructor_args, true) else {
      fail("expected constructor")
    }
    assert_eq(low_shape(tree, callee), "log(||,a,b)")
    assert_eq(low_shape(tree, tree.list_at(constructor_args, 0)), "log(??,x,y)")
    let second = tree.child_at(tree.child_at(tree.root(), 1), 0)
    guard tree.data(second) is UpdateExpression(target, Increment, true) else {
      fail("expected prefix update")
    }
    guard tree.data(target) is MemberExpression(_, selector, true, false) else {
      fail("expected simple computed target")
    }
    assert_eq(low_shape(tree, selector), "cond(x,y,z)")
    tree.validate()
  }
}
