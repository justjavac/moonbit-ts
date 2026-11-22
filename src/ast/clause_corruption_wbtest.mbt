///|
fn clause_graph() -> (Tree, NodeId, NodeId, NodeId, NodeId, NodeId) raise {
  let source = @source.SourceText(
    b"x;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let span : @source.Span = { start: 0, end: 2, }
  let builder = Builder(source)
  let name = builder.identifier({ start: 0, end: 1, }, role=Name)
  let empty = builder.empty_statement({ start: 1, end: 2, })
  let block = builder.block(builder.statement_list([empty]), span)
  let handler = builder.catch_clause(None, block, span)
  let clause = builder.switch_case(
    Some(name),
    builder.statement_list([empty]),
    span,
  )
  let selection = builder.switch_statement(name, builder.list([clause]), span)
  let tried = builder.try_statement(block, Some(handler), None, span)
  let debugger = builder.debugger_statement(span)
  let root = builder.program(
    builder.statement_list([selection, tried, debugger]),
    span,
  )
  (builder.finish(root), clause, selection, tried, handler, debugger)
}

///|
test "switch projections reject high-bit and out-of-bounds hot list ranges" {
  for raw in [0x80000000U, 0xffffffffU, 99U] {
    let (tree, clause, selection, _, _, _) = clause_graph()
    for id in [clause, selection] {
      let index = id.raw().reinterpret_as_int()
      let saved = tree.hot[index]
      tree.hot[index] = { ..saved, p1: raw, }
      try tree.data(id) catch {
        InvalidRange => ()
        _ => fail("unexpected clause range error")
      } noraise {
        _ => fail("invalid clause range was projected")
      }
      tree.hot[index] = saved
    }
  }
}

///|
test "clause validation rejects wrong case block catch kinds and unmarked incomplete try" {
  for mutation in 0..<4 {
    let (tree, clause, selection, tried, handler, _) = clause_graph()
    let target = if mutation == 0 {
      selection
    } else if mutation == 1 {
      handler
    } else {
      tried
    }
    let index = target.raw().reinterpret_as_int()
    let saved = tree.hot[index]
    if mutation == 0 {
      tree.extras[saved.p1.reinterpret_as_int()] = handler.raw()
    } else {
      tree.hot[index] = match mutation {
        1 => { ..saved, p1: clause.raw(), }
        2 => { ..saved, p1: clause.raw(), }
        _ => { ..saved, p1: NULL_NODE, p2: NULL_NODE, }
      }
    }
    try tree.validate() catch {
      InvalidPayload => ()
      _ => fail("unexpected kind validation error")
    } noraise {
      _ => fail("invalid clause structure was accepted")
    }
  }
}

///|
test "debugger reserved hot words and case self edges are rejected" {
  for word in 0..<3 {
    let (tree, _, _, _, _, debugger) = clause_graph()
    let index = debugger.raw().reinterpret_as_int()
    let saved = tree.hot[index]
    tree.hot[index] = match word {
      0 => { ..saved, p0: 1U, }
      1 => { ..saved, p1: 1U, }
      _ => { ..saved, p2: 1U, }
    }
    try tree.validate() catch {
      InvalidPayload => ()
      _ => fail("unexpected reserved word error")
    } noraise {
      _ => fail("reserved debugger word was accepted")
    }
  }
  let (tree, clause, _, _, _, _) = clause_graph()
  let index = clause.raw().reinterpret_as_int()
  tree.hot[index] = { ..tree.hot[index], p0: clause.raw(), }
  try tree.validate() catch {
    InvalidNode(id) => assert_eq(id, clause)
    _ => fail("unexpected case edge error")
  } noraise {
    _ => fail("case self edge was accepted")
  }
}
