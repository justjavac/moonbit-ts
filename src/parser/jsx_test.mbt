///|
test "JSX lexical goals preserve text, entities, attributes and JavaScript slots" {
  let text = input(
    b"const v = <><ui.Box enabled label='a &amp; b' {...props}>literal &lt;\r\n  {foo?.name ?? 'none'}{/* keep */}</ui.Box><svg:path xmlns:xlink='uri'/></>; const after = 1 < 2;",
  )
  let result = @parser.parse(text, lang=Jsx, tokens=true)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  tree.validate()
  let statement = tree.child_at(tree.root(), 0)
  let element = tree.child_at(tree.child_at(statement, 0), 1)
  guard tree.data(element) is JsxElement(open, children, Some(close)) &&
    tree.data(open) is JsxOpening(None, attrs) &&
    tree.data(close) is JsxClosing(None) else {
    fail("expected a JSX fragment")
  }
  assert_eq(children.length(), 2)
  assert_eq(attrs.length(), 0)
  let first = tree.list_at(children, 0)
  guard tree.data(first) is JsxElement(open, children, Some(_)) &&
    tree.data(open) is JsxOpening(Some(name), attributes) &&
    tree.data(name) is JsxQualifiedName(_, _) else {
    fail("expected a named JSX element")
  }
  assert_eq(attributes.length(), 3)
  assert_eq(children.length(), 3)
  assert_eq(tree.raw_text(tree.list_at(children, 0)), b"literal &lt;\r\n  ")
  let quoted_attr = tree.list_at(attributes, 1)
  assert_eq(tree.raw_text(tree.child_at(quoted_attr, 1)), b"'a &amp; b'")
  assert_eq(tree.child_count(tree.list_at(children, 2)), 0)
  assert_eq(result.comments().length(), 1)
  assert_eq(
    tree.kind(tree.child_at(tree.root(), 1)),
    @ast.NodeKind::VariableStatement,
  )
}

///|
test "JSX attributes, nested JavaScript and JSX use their own lexers" {
  for
    text in [
      b"const v = <Dialog head={<><strong>Title</strong></>} foot={null}/>;", b"const v = <foo.Bar note=\"first\r\nsecond &amp; \\n\">{`text ${name}`}{child ? <A/> : <B/>}</foo . Bar>;",
      b"const f = value => <Card value={value}/>; const x = (<Card/>).type;", b"const v = <span>{/x/.test('x')}{...items}</span>;",
      b"const v = <span>{x</x>/.test(x)}{a, b}</span>;",
    ] {
    let parsed = @parser.parse(input(text), lang=Jsx)
    assert_false(
      parsed.has_errors(),
      msg="\{Repr(text)}: \{Repr(parsed.diagnostics())}",
    )
    parsed.tree.validate()
  }
  let js = @parser.parse(input(b"const value = <Node/>;"), lang=JavaScript)
  assert_true(js.has_errors())
}

///|
test "mismatched JSX tags preserve the ancestor close and the next statement" {
  for
    text in [
      b"const v = <main><p>text</main>;\nconst tail = 1;", b"const v = <item name=word />;\nconst tail = 1;",
      b"const v = </item>;\nconst tail = 1;", b"const v = <item>{value</item>;\nconst tail = 1;",
    ] {
    let parsed = @parser.parse(input(text), lang=Jsx)
    let tree = parsed.tree
    tree.validate()
    assert_true(parsed.has_errors())
    assert_false(parsed.diagnostics().any(issue => issue.code == InvalidAst))
    assert_eq(tree.child_count(tree.root()), 2, msg="\{Repr(text)}")
    assert_eq(
      tree.kind(tree.child_at(tree.root(), 1)),
      @ast.NodeKind::VariableStatement,
    )
  }
  let depth = @parser.parse(
    input(b"const v = <><><><><span/></></></></>;"),
    lang=Jsx,
    max_depth=5,
  )
  assert_true(depth.has_errors())
  depth.tree.validate()
}

///|
test "TSX classifies generic arrows and switches between type and tag goals" {
  let source = input(
    b"const render = <T,>(x: T) => <UI.Row<Box<T>> title='x' value={x!}/>; const tag = <T extends={true}>as Type</T>;",
  )
  let parsed = @parser.parse(source, lang=Tsx, tokens=true)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let decl = tree.child_at(tree.child_at(tree.root(), 0), 0)
  let arrow = tree.child_at(decl, 1)
  guard tree.data(arrow) is ArrowFunctionExpression(types, _, _, element, true) &&
    tree.data(element) is JsxElement(open, _, None) &&
    tree.data(open) is JsxOpening(Some(name), attrs) &&
    tree.jsx_type_arguments(open) is Some(arguments) else {
    fail("expected a generic arrow returning a typed JSX element")
  }
  assert_eq(types.length(), 1)
  assert_eq(arguments.length(), 1)
  assert_eq(tree.child_at(open, 0), name)
  let argument = tree.list_at(arguments, 0)
  assert_eq(tree.child_at(open, 1), argument)
  assert_eq(source.slice(tree.span(argument)).unwrap(), b"Box<T>")
  assert_eq(tree.child_at(open, 2), tree.list_at(attrs, 0))
  let end = tree.span(argument).end
  assert_true(
    parsed
    .tokens()
    .any(t => t.kind == GreaterThan && t.span == { start: end, end: end + 1, }),
  )
  assert_false(parsed.tokens().any(t => t.kind == ShiftRight))
}

///|
test "TSX ambiguous prefixes and malformed children give bounded owning results" {
  for
    text in [
      b"const x = <T>hi</T>;", b"const f = <T = string>(x: T) => x;", b"const f = async <T extends string>(x: T) => <T>{x}</T>;",
      b"const x = <T>{v < /x>/.test(v)}{v < upper ? <A/> : <B/>}</T>;",
    ] {
    let result = @parser.parse(input(text), lang=Tsx)
    assert_false(
      result.has_errors(),
      msg="\{Repr(text)}: \{Repr(result.diagnostics())}",
    )
    result.tree.validate()
  }
  let broken = input(b"const x = <Item<T>>{value as T</Item>;\nconst tail = 1;")
  let parsed = @parser.parse(broken, lang=Tsx, tokens=true)
  assert_true(parsed.has_errors())
  parsed.tree.validate()
  assert_false(parsed.diagnostics().any(issue => issue.code == InvalidAst))
  assert_eq(parsed.tree.child_count(parsed.tree.root()), 2)
  assert_eq(broken.slice(parsed.diagnostics()[0].span).unwrap(), b"</")
  for max_depth in [0, 1, 2] {
    let limited = @parser.parse(broken, lang=Tsx, max_depth~)
    limited.tree.validate()
    assert_true(
      limited.diagnostics().any(d => d.code == WorkBudgetExceeded),
      msg="depth \{max_depth}: \{Repr(limited.diagnostics())}",
    )
  }
}

///|
test "discarded TSX arrow candidates restore JSX tokens and comments" {
  let source = input(
    b"const view = <T extends property={/* keep */ value}><T extends title='sample'/></T>;",
  )
  for tokens in [false, true] {
    let tsx = @parser.parse(source, lang=Tsx, tokens~)
    let jsx = @parser.parse(source, lang=Jsx, tokens~)
    assert_false(tsx.has_errors(), msg="\{Repr(tsx.diagnostics())}")
    assert_false(jsx.has_errors(), msg="\{Repr(jsx.diagnostics())}")
    tsx.tree.validate()
    assert_eq(tsx.tokens(), jsx.tokens())
    assert_eq(tsx.comments(), jsx.comments())
    assert_eq(tsx.tree.node_count(), jsx.tree.node_count())
    assert_eq(tsx.tree.extras_count(), jsx.tree.extras_count())
  }
}
