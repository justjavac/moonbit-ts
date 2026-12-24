///|
fn ParseOptions::parse(
  options : ParseOptions,
  source : @ts.SourceText,
  retain : Bool,
  max_work~ : Int32 = 10_000_000,
) -> @ts.ParseResult {
  @ts.parse(
    source,
    lang=JavaScript,
    source_type=options.goal,
    resource_management=options.resource_management,
    source_phase=options.source_phase,
    deferred_imports=options.deferred_imports,
    import_assertions=options.import_assertions,
    comments=if retain { Collect } else { Skip },
    tokens=retain,
    preserve_parens=options.preserve_parens,
    max_work~,
  )
}

///|
fn check_result(
  result : @ts.ParseResult,
  source : @ts.SourceText,
  options : ParseOptions,
  retain : Bool,
) -> Unit raise {
  let actual = result.source()
  assert_eq(actual.bytes(), source.bytes())
  assert_eq(actual.file_id(), source.file_id())
  assert_eq(actual.generation(), source.generation())
  assert_eq(result.lang, JavaScript)
  assert_eq(result.source_type, options.goal)
  assert_eq(result.resource_management, options.resource_management)
  assert_eq(result.source_phase, options.source_phase)
  assert_eq(result.deferred_imports, options.deferred_imports)
  assert_eq(result.import_assertions, options.import_assertions)
  let tree = result.tree
  tree.validate()
  assert_eq(tree.source_type(), options.goal)
  assert_eq(tree.lang(), JavaScript)
  let root = tree.root()
  assert_eq(tree.kind(root), Program)
  assert_eq(tree.span(root), { start: 0, end: source.length(), })
  assert_eq((tree.flags(root) & @ast.RECOVERED) != 0U, result.has_errors())
  let mut stops = 0
  for issue in result.diagnostics() {
    assert_false(issue.code == InvalidAst)
    assert_true(actual.slice(issue.span) is Some(_))
    if issue.code
      is (NodeBudgetExceeded | ScratchBudgetExceeded | WorkBudgetExceeded) {
      stops += 1
    }
  }
  let stopped = stops > 0
  if stopped {
    // A stop discards the unpublished tree and preserves earlier diagnostics.
    assert_eq(stops, 1)
    assert_eq(tree.node_count(), 1)
    assert_eq(tree.child_count(root), 0)
    assert_eq(tree.extras_count(), 0)
  }
  if !retain {
    assert_true(result.tokens().is_empty())
    assert_true(result.comments().is_empty())
  } else {
    let tokens = result.tokens()
    let mut last = 0
    for index, token in tokens {
      assert_true(actual.slice(token.span) is Some(_))
      assert_true(token.span.start >= last)
      if token.kind == Eof {
        assert_eq(index + 1, tokens.length())
        assert_eq(token.span, { start: source.length(), end: source.length(), })
      }
      last = token.span.end
    }
    // With collection enabled a stop may return the committed prefix.
    if !stopped {
      assert_eq(tokens.last().unwrap().kind, Eof)
    }
    last = 0
    for comment in result.comments() {
      assert_true(actual.slice(comment.span) is Some(_))
      assert_true(comment.span.start >= last)
      last = comment.span.end
    }
  }
  if result.has_errors() {
    try @ts.print(tree) catch {
      InvalidPayload => ()
      error => fail("printer rejected a recovered root with \{Repr(error)}")
    } noraise {
      _ => fail("printer accepted a recovered root")
    }
  }
}

///|
fn assert_same_parse(a : @ts.ParseResult, b : @ts.ParseResult) -> Unit raise {
  assert_eq(a.tree.root(), b.tree.root())
  assert_eq(a.tree.node_count(), b.tree.node_count())
  assert_eq(a.tree.extras_count(), b.tree.extras_count())
  for index in 0..<a.tree.node_count() {
    let id = @ts.NodeId::from_index(index).unwrap()
    assert_eq(a.tree.data(id), b.tree.data(id))
    assert_eq(a.tree.span(id), b.tree.span(id))
    assert_eq(a.tree.flags(id), b.tree.flags(id))
    let children = a.tree.child_count(id)
    assert_eq(children, b.tree.child_count(id))
    for child in 0..<children {
      assert_eq(a.tree.child_at(id, child), b.tree.child_at(id, child))
    }
  }
  let diagnostics = a.diagnostics()
  assert_eq(diagnostics.length(), b.diagnostics().length())
  for index, issue in diagnostics {
    let other = b.diagnostics()[index]
    assert_eq(issue.code, other.code)
    assert_eq(issue.span, other.span)
    assert_eq(issue.severity, other.severity)
    assert_eq(issue.parameters(), other.parameters())
  }
}

///|
fn check_grammar(
  result : @ts.ParseResult,
  expected : @ts.NodeKind,
) -> Unit raise {
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  let root = tree.root()
  assert_eq(tree.child_count(root), 2)
  assert_eq(tree.kind(tree.child_at(root, 0)), expected)
  check_tail(result)
}

///|
fn check_tail(result : @ts.ParseResult) -> Unit raise {
  let tree = result.tree
  let root = tree.root()
  let tail = tree.child_at(root, tree.child_count(root) - 1)
  assert_eq(tree.kind(tail), VariableStatement)
  assert_eq(result.source().slice(tree.span(tail)), Some(b"let after=17;"[:]))
}

///|
fn check_revision(
  old : @ts.ParseResult,
  source : @ts.SourceText,
  options : ParseOptions,
) -> Unit raise {
  let root = old.tree.root()
  let reference = @ts.NodeRef(source, root)
  let revised = source.revise(b"let revised=1;").unwrap()
  let next = options.parse(revised, false)
  assert_false(next.has_errors())
  assert_eq(next.tree.resolve(reference), None)
  assert_eq(old.tree.resolve(reference), Some(root))
  assert_eq(old.source().bytes(), source.bytes())
}
