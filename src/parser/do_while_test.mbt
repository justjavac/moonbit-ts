///|
test "do accepts a while statement as its body before its own trailing while" {
  let result = @parser.parse(input(b"do while(a)b;while(c);"), lang=JavaScript)
  assert_false(result.has_errors())
  let tree = result.tree
  assert_eq(tree.child_count(tree.root()), 1)
  guard tree.data(tree.child_at(tree.root(), 0))
    is DoWhileStatement(body, condition) else {
    fail("expected do while")
  }
  assert_true(tree.data(body) is WhileStatement(_, _))
  assert_eq(tree.raw_text(condition), b"c"[:])
  tree.validate()
}
