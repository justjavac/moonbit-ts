///|
test "clause and jump schema appends stable IDs and excludes clauses from statement lists" {
  let kinds : Array[@ast.NodeKind] = [
    SwitchStatement,
    SwitchCase,
    TryStatement,
    CatchClause,
    WithStatement,
    ThrowStatement,
    BreakStatement,
    ContinueStatement,
    LabeledStatement,
    DebuggerStatement,
  ]
  for index, kind in kinds {
    let id = (48 + index).reinterpret_as_uint()
    assert_eq(kind.id(), id)
    assert_eq(@ast.NodeKind::from_id(id), Some(kind))
    assert_eq(
      kind.is_statement_list_item(),
      !(kind is (SwitchCase | CatchClause)),
    )
  }
  assert_eq(@ast.NodeKind::ForOfStatement.id(), 47U)
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
}

///|
test "switch try catch with throw jumps and labels retain typed source-order children" {
  let builder = @ast.Builder(source(b"a b;"))
  let span : @source.Span = { start: 0, end: 4, }
  let a = builder.identifier({ start: 0, end: 1, }, role=Name)
  let b = builder.identifier({ start: 2, end: 3, }, role=Binding)
  let empty = builder.empty_statement({ start: 3, end: 4, })
  let broken = builder.break_statement(Some(a), span)
  let continued = builder.continue_statement(None, span)
  let thrown = builder.throw_statement(b, span)
  let debugger = builder.debugger_statement(span)
  let case = builder.switch_case(
    Some(a),
    builder.statement_list([broken, debugger]),
    span,
  )
  let default = builder.switch_case(
    None,
    builder.statement_list([continued]),
    span,
  )
  let selection = builder.switch_statement(
    b,
    builder.list([case, default]),
    span,
  )
  let block = builder.block(builder.statement_list([thrown]), span)
  let handler = builder.catch_clause(Some(b), block, span)
  let tried = builder.try_statement(block, Some(handler), Some(block), span)
  let with_node = builder.with_statement(b, selection, span)
  let labeled = builder.labeled_statement(a, with_node, span)
  let tree = builder.finish(
    builder.program(
      builder.statement_list([
        selection, tried, with_node, labeled, thrown, broken, continued, debugger,
        empty,
      ]),
      span,
    ),
  )
  assert_eq(
    tree.data(case),
    SwitchCase(
      Some(a),
      @ast.IndexRange::checked(0, 2, tree.extras_count()).unwrap(),
    ),
  )
  assert_true(tree.data(selection) is SwitchStatement(_, _))
  assert_eq(tree.data(tried), TryStatement(block, Some(handler), Some(block)))
  assert_eq(tree.data(handler), CatchClause(Some(b), block))
  assert_eq(tree.data(with_node), WithStatement(b, selection))
  assert_eq(tree.data(labeled), LabeledStatement(a, with_node))
  assert_eq(tree.data(thrown), ThrowStatement(b))
  assert_eq(tree.data(broken), BreakStatement(Some(a)))
  assert_eq(tree.data(continued), ContinueStatement(None))
  assert_eq(tree.data(debugger), DebuggerStatement)
  for
    (id, children) in [
      (case, [a, broken, debugger]),
      (default, [continued]),
      (selection, [b, case, default]),
      (handler, [b, block]),
      (tried, [block, handler, block]),
      (with_node, [b, selection]),
      (labeled, [a, with_node]),
      (thrown, [b]),
      (broken, [a]),
      (continued, []),
      (debugger, []),
    ] {
    assert_eq(tree.child_count(id), children.length())
    for index, child in children {
      assert_eq(tree.child_at(id, index), child)
    }
    expect_error(
      () => ignore(tree.child_at(id, children.length())),
      InvalidRange,
    )
  }
  assert_eq(tree.child_at(case, 0).raw(), 0U)
  tree.validate()
}

///|
test "nullable catch and try positions preserve all legal combinations and diagnosed recovery" {
  for bits in 0..<4 {
    let builder = @ast.Builder(source(b"x;"))
    let span : @source.Span = { start: 0, end: 2, }
    let name = builder.identifier({ start: 0, end: 1, }, role=Binding)
    let block = builder.block(builder.statement_list([]), span)
    let handler = builder.catch_clause(
      if (bits & 1) != 0 {
        Some(name)
      } else {
        None
      },
      block,
      span,
    )
    let tried = builder.try_statement(
      block,
      if (bits & 1) != 0 {
        Some(handler)
      } else {
        None
      },
      if (bits & 2) != 0 {
        Some(block)
      } else {
        None
      },
      span,
      flags=if bits == 0 { @ast.RECOVERED } else { 0U },
    )
    let tree = builder.finish(
      builder.program(builder.statement_list([tried]), span),
    )
    assert_eq(tree.child_count(handler), if (bits & 1) != 0 { 2 } else { 1 })
    assert_eq(
      tree.child_count(tried),
      1 +
      (if (bits & 1) != 0 { 1 } else { 0 }) +
      (if (bits & 2) != 0 { 1 } else { 0 }),
    )
    assert_eq(tree.child_at(tried, 0), block)
    tree.validate()
  }
}

///|
test "clause builders reject wrong kinds empty try and invalid labels before changing nodes" {
  let builder = @ast.Builder(source(b"x;"))
  let span : @source.Span = { start: 0, end: 2, }
  let name = builder.identifier({ start: 0, end: 1, })
  let empty = builder.empty_statement({ start: 1, end: 2, })
  let block = builder.block(builder.statement_list([]), span)
  let before = builder.list([]).start()
  expect_error(
    () => ignore(builder.switch_statement(name, builder.list([empty]), span)),
    InvalidPayload,
  )
  let after_list = builder.list([]).start()
  assert_eq(after_list, before + 1)
  expect_error(
    () => ignore(builder.switch_case(None, builder.list([name]), span)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.try_statement(block, None, None, span)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.try_statement(name, None, Some(block), span)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.try_statement(block, Some(block), None, span)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.catch_clause(None, name, span)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.break_statement(Some(empty), span)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.labeled_statement(empty, block, span)),
    InvalidPayload,
  )
  let tree = builder.finish(
    builder.program(builder.statement_list([empty]), span),
  )
  assert_eq(tree.node_count(), 4)
  tree.validate()
  expect_error(() => ignore(builder.debugger_statement(span)), FrozenBuilder)
}
