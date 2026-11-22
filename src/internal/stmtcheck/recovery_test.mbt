///|
test "fixed statement failures preserve anchors and option-independent diagnostics" {
  assert_eq(@stmtcheck.fixed_recovery(), 768)
}

///|
test "generated statement budgets retain immutable earlier snapshots" {
  assert_eq(@stmtcheck.budgets(), 3174)
}

///|
test "raw mutations over generated statement grammar keep bounded valid storage" {
  assert_eq(@stmtcheck.mutations(), 6048)
}
