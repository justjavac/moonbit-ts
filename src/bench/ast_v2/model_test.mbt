///|
test "fixed v2 stress graph retains the original 41 kinds and repeatable fields" {
  let tree = @ast_v2.build(2, 0, 0)
  tree.validate()
  let seen : Map[UInt32, Unit] = Map([])
  for index in 0..<tree.node_count() {
    let id = @ast.NodeId::from_index(index).unwrap()
    seen[tree.kind(id).id()] = ()
  }
  assert_eq(seen.length(), 41)
  for id in 1..<=41 {
    assert_true(seen.contains(id.reinterpret_as_uint()))
  }
  assert_eq(
    @ast_v2.fingerprint(tree),
    @ast_v2.fingerprint(
      @ast_v2.build(2, tree.node_count(), tree.extras_count()),
    ),
  )
}
