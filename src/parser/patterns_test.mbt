///|
test "nested binding properties distinguish targets keys defaults and elisions" {
  let text = b"let {x:[a=fallback,,...rest],[key]:value,short=init,...others}=input;"
  let result = @parser.parse(
    input(text),
    lang=JavaScript,
    source_type=Script,
    tokens=true,
  )
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  tree.validate()
  guard tree.data(tree.child_at(tree.root(), 0))
    is VariableStatement(Let, declarations) else {
    fail("variable")
  }
  guard tree.data(tree.list_at(declarations, 0))
    is VariableDeclarator(binding, Some(initializer)) else {
    fail("declarator")
  }
  assert_eq(tree.raw_text(initializer), b"input")
  assert_eq(tree.identifier_role(initializer), @ast.IdentifierRole::Reference)
  guard tree.data(binding) is ObjectPattern(properties) else {
    fail("object pattern")
  }
  assert_eq(properties.length(), 4)
  guard tree.data(tree.list_at(properties, 0))
    is PatternProperty(key, array, false, false) else {
    fail("named property")
  }
  assert_eq(tree.raw_text(key), b"x")
  assert_eq(tree.identifier_role(key), @ast.IdentifierRole::Name)
  guard tree.data(array) is ArrayPattern(elements) else {
    fail("array pattern")
  }
  assert_eq(elements.length(), 3)
  guard tree.data(tree.list_at(elements, 0)) is AssignmentPattern(name, value) else {
    fail("default")
  }
  assert_eq(tree.raw_text(name), b"a")
  assert_eq(tree.identifier_role(name), @ast.IdentifierRole::Binding)
  assert_eq(tree.raw_text(value), b"fallback")
  assert_eq(tree.identifier_role(value), @ast.IdentifierRole::Reference)
  assert_eq(tree.kind(tree.list_at(elements, 1)), @ast.NodeKind::ArrayHole)
  guard tree.data(tree.list_at(elements, 2)) is RestElement(rest) else {
    fail("rest")
  }
  assert_eq(tree.raw_text(rest), b"rest")
  assert_eq(tree.identifier_role(rest), @ast.IdentifierRole::Binding)
  guard tree.data(tree.list_at(properties, 1))
    is PatternProperty(computed, computed_value, false, true) else {
    fail("computed")
  }
  assert_eq(tree.identifier_role(computed), @ast.IdentifierRole::Reference)
  assert_eq(tree.raw_text(computed), b"key")
  assert_eq(tree.identifier_role(computed_value), @ast.IdentifierRole::Binding)
  guard tree.data(tree.list_at(properties, 2))
    is PatternProperty(short, default_value, true, false) else {
    fail("short")
  }
  guard tree.data(default_value)
    is AssignmentPattern(short_binding, default_rhs) else {
    fail("short default")
  }
  assert_eq(tree.identifier_role(short), @ast.IdentifierRole::Name)
  assert_eq(tree.identifier_role(short_binding), @ast.IdentifierRole::Binding)
  assert_eq(tree.identifier_role(default_rhs), @ast.IdentifierRole::Reference)
  guard tree.data(tree.list_at(properties, 3)) is RestElement(others) else {
    fail("object rest")
  }
  assert_eq(tree.identifier_role(others), @ast.IdentifierRole::Binding)
}

///|
test "assignment patterns keep reference targets and +In expression islands" {
  let result = @parser.parse(
    input(b"for([{[key]:obj.x=left in right},...rest]=source;;);"),
    lang=JavaScript,
    source_type=Script,
  )
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  tree.validate()
  guard tree.data(tree.child_at(tree.root(), 0))
    is ForStatement(Some(initializer), None, None, _) else {
    fail("for")
  }
  guard tree.data(initializer) is AssignmentExpression(array, rhs, Assign) else {
    fail("assignment")
  }
  guard tree.data(array) is ArrayPattern(elements) else { fail("array") }
  guard tree.data(tree.list_at(elements, 0)) is ObjectPattern(properties) else {
    fail("object")
  }
  guard tree.data(tree.list_at(properties, 0))
    is PatternProperty(key, default_value, false, true) else {
    fail("computed")
  }
  assert_eq(tree.identifier_role(key), @ast.IdentifierRole::Reference)
  guard tree.data(default_value)
    is AssignmentPattern(member_target, default_rhs) else {
    fail("default")
  }
  assert_eq(tree.kind(member_target), @ast.NodeKind::MemberExpression)
  assert_true(tree.data(default_rhs) is BinaryExpression(_, _, In))
  assert_eq(tree.identifier_role(rhs), @ast.IdentifierRole::Reference)
  guard tree.data(tree.list_at(elements, 1)) is RestElement(rest) else {
    fail("rest")
  }
  assert_eq(tree.identifier_role(rest), @ast.IdentifierRole::Reference)
}

///|
test "ordinary object cover errors do not contaminate true pattern defaults" {
  for
    bytes in [
      b"({a=1}=source);", b"var {a=1}=source;", b"({__proto__:a,'__proto__':b}=source);",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
    result.tree.validate()
  }
  for
    (bytes, code) in [
      (b"({a=1});", @diagnostics.Code::InvalidObjectProperty),
      (b"[a={b=1}]=source;", InvalidObjectProperty),
      (b"({__proto__:a,'__proto__':b});", DuplicateProto),
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_true(result.diagnostics().any(d => d.code == code))
    assert_false(result.diagnostics().any(d => d.code == InvalidAst))
    result.tree.validate()
  }
}

///|
test "pattern spelling coordinates remain raw UTF8 across paren and table policies" {
  let text = @utf8.encode("const [中=\\u0061,...剩余]=数据;")
  for preserve in [false, true] {
    for tokens in [false, true] {
      let result = @parser.parse(
        input(text),
        lang=JavaScript,
        source_type=Module,
        preserve_parens=preserve,
        tokens~,
      )
      assert_false(result.has_errors())
      let tree = result.tree
      tree.validate()
      guard tree.data(tree.child_at(tree.root(), 0))
        is VariableStatement(_, declarations) else {
        fail("var")
      }
      guard tree.data(tree.list_at(declarations, 0))
        is VariableDeclarator(pattern, Some(rhs)) else {
        fail("decl")
      }
      guard tree.data(pattern) is ArrayPattern(elements) else { fail("array") }
      guard tree.data(tree.list_at(elements, 0))
        is AssignmentPattern(name, default_rhs) else {
        fail("default")
      }
      assert_eq(tree.span(name), { start: 7, end: 10, })
      assert_eq(tree.raw_text(name), @utf8.encode("中")[:])
      assert_eq(tree.raw_text(default_rhs), b"\\u0061")
      assert_eq(
        tree.identifier_role(default_rhs),
        @ast.IdentifierRole::Reference,
      )
      assert_eq(tree.raw_text(rhs), @utf8.encode("数据")[:])
      guard tree.data(tree.list_at(elements, 1)) is RestElement(rest) else {
        fail("rest")
      }
      assert_eq(tree.raw_text(rest), @utf8.encode("剩余")[:])
      assert_eq(tree.identifier_role(rest), @ast.IdentifierRole::Binding)
    }
  }
}
