///|
test "TS generic function stores parameter, constraint, default and return type edges" {
  let parsed = @parser.parse(
    input(
      b"function id<T extends pkg.Model = pkg.Model, U=number>(value:T, extra?:U, ...rest:T[]):T { return value; }",
    ),
    lang=TypeScript,
  )
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let function = tree.child_at(tree.root(), 0)
  guard tree.data(function)
    is FunctionDeclaration(
      Some(name),
      types,
      parameters,
      Some(return_type),
      body,
    ) else {
    fail("missing generic function fields")
  }
  assert_eq(tree.raw_text(name), b"id")
  assert_eq(types.length(), 2)
  assert_eq(parameters.length(), 3)
  let generic = tree.list_at(types, 0)
  guard tree.data(generic)
    is TypeParameter(name, Some(constraint), Some(default_type)) else {
    fail("missing type parameter fields")
  }
  assert_eq(tree.raw_text(name), b"T")
  assert_eq(tree.source().slice(tree.span(constraint)).unwrap(), b"pkg.Model")
  assert_eq(tree.source().slice(tree.span(default_type)).unwrap(), b"pkg.Model")
  let optional = tree.list_at(parameters, 1)
  let rest = tree.list_at(parameters, 2)
  assert_true((tree.flags(optional) & @ast.PARAMETER_OPTIONAL) != 0U)
  assert_true((tree.flags(rest) & @ast.PARAMETER_REST) != 0U)
  assert_eq(tree.kind(tree.child_at(rest, 1)), ArrayType)
  assert_eq(tree.child_at(function, 1), generic)
  assert_eq(tree.child_at(function, 6), return_type)
  assert_eq(tree.child_at(function, 7), body)
}

///|
test "TS typed arrows commit while groups, conditionals and relational expressions rewind" {
  let source = input(
    b"const typed = async <T,>(x:T):T => x; const plain = (x:number):number => x; const grouped = flag ? (item) : other; const compare = async(item) < limit;",
  )
  for tokens in [false, true] {
    let parsed = @parser.parse(source, lang=TypeScript, tokens~)
    assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
    let tree = parsed.tree
    tree.validate()
    let initializer = i => {
      tree.child_at(tree.child_at(tree.child_at(tree.root(), i), 0), 1)
    }
    assert_eq(tree.child_count(tree.root()), 4)
    let arrow = initializer(0)
    guard tree.data(arrow)
      is ArrowFunctionExpression(types, parameters, Some(return_type), _, true) else {
      fail("missing generic arrow fields")
    }
    assert_true((tree.flags(arrow) & @ast.ASYNC) != 0U)
    assert_eq(types.length(), 1)
    assert_eq(tree.kind(tree.list_at(parameters, 0)), TypedParameter)
    assert_eq(tree.kind(return_type), TypeReference)
    assert_true(
      tree.data(initializer(1))
      is ArrowFunctionExpression(_, _, Some(_), _, true),
    )
    assert_eq(tree.kind(initializer(2)), ConditionalExpression)
    assert_true(tree.data(initializer(3)) is BinaryExpression(_, _, LessThan))
  }
}

///|
test "TS missing generic constraint retains the binding and next statement" {
  let parsed = @parser.parse(
    input(b"function invalid<T extends>(arg:T) {}\nlet next: number;"),
    lang=TypeScript,
  )
  let tree = parsed.tree
  tree.validate()
  assert_eq(parsed.diagnostics().length(), 1)
  assert_eq(parsed.diagnostics()[0].span, { start: 26, end: 27, })
  assert_eq(tree.child_count(tree.root()), 2)
  let function = tree.child_at(tree.root(), 0)
  guard tree.data(function) is FunctionDeclaration(_, types, params, _, _) &&
    tree.data(tree.list_at(types, 0))
    is TypeParameter(_, Some(constraint), None) else {
    fail("missing recovered type parameter")
  }
  assert_eq(tree.kind(constraint), ErrorNode)
  assert_eq(tree.kind(tree.list_at(params, 0)), TypedParameter)
}
