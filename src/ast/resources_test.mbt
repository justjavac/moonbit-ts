///|
test "resource declaration identities and iteration bits use existing direct payloads" {
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  for
    (kind, id, spelling) in [
      (@ast.VariableKind::Var, 1U, "var"),
      (Let, 2U, "let"),
      (Const, 3U, "const"),
      (Using, 4U, "using"),
      (AwaitUsing, 5U, "await using"),
    ] {
    assert_eq(kind.id(), id)
    assert_eq(kind.spelling(), spelling)
  }
  let input = @source.SourceText(
    b"x xs {}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  for kind in [@ast.VariableKind::Using, AwaitUsing] {
    for is_await in [false, true] {
      let builder = @ast.Builder(input)
      let binding = builder.identifier({ start: 0, end: 1, }, role=Binding)
      let declaration = builder.declarator(binding, None, { start: 0, end: 1, })
      let declarations = builder.list([declaration])
      let left = builder.variables(kind, declarations, { start: 0, end: 1, })
      let right = builder.identifier({ start: 2, end: 4, })
      let body = builder.block(builder.list([]), { start: 5, end: 7, })
      let loop_node = builder.for_of_statement(
        left,
        right,
        body,
        { start: 0, end: 7, },
        is_await~,
      )
      let root = builder.program(builder.statement_list([loop_node]), {
        start: 0,
        end: 7,
      })
      let tree = builder.finish(root)
      tree.validate()
      assert_eq(tree.data(left), VariableStatement(kind, declarations))
      assert_eq(
        tree.data(loop_node),
        ForOfStatement(left, right, body, is_await),
      )
      assert_eq(
        tree.flags(loop_node),
        if is_await {
          @ast.FOR_AWAIT
        } else {
          0U
        },
      )
      assert_eq(tree.child_count(left), 1)
      assert_eq(tree.child_at(left, 0), declaration)
      assert_eq(tree.node_count(), 7)
      assert_eq(tree.extras_count(), 2)
    }
  }
}

///|
test "typed resource declarations reject pattern and nondeclarator payloads atomically" {
  let input = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(input)
  let name = builder.identifier({ start: 0, end: 1, }, role=Binding)
  let pattern = builder.array_pattern(builder.list([name]), {
    start: 0,
    end: 1,
  })
  let declaration = builder.declarator(pattern, None, { start: 0, end: 1, })
  let declarations = builder.list([declaration])
  for kind in [@ast.VariableKind::Using, AwaitUsing] {
    expect_error(
      () => ignore(builder.variables(kind, declarations, { start: 0, end: 1, })),
      InvalidPayload,
    )
    let wrong = builder.list([name])
    expect_error(
      () => ignore(builder.variables(kind, wrong, { start: 0, end: 1, })),
      InvalidPayload,
    )
  }
  let ordinary = builder.variables(Var, declarations, { start: 0, end: 1, })
  let tree = builder.finish(
    builder.program(builder.list([ordinary]), { start: 0, end: 1, }),
  )
  tree.validate()
  assert_eq(tree.node_count(), 5)
}
