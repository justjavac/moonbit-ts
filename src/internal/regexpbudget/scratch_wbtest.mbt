///|
test "regexp scratch configuration survives immutable work depth and capture updates" {
  for value in [-1, 0x10000000, 0x7fffffff] {
    expect_stop(
      () => Budget::new(100, 3, 3, max_scratch=value),
      BudgetStop::InvalidLimits,
    )
  }
  let initial = Budget::new(100, 3, 3, max_scratch=17)
  let next = initial.charge(1).enter().capture().leave()
  assert_eq(initial.max_scratch, 17)
  assert_eq(initial.used, 0)
  assert_eq(next.max_scratch, 17)
  assert_eq(next.depth, 0)
  assert_eq(next.captures, 1)
  assert_eq(next.used, 4)
  assert_eq(Budget::new(1, 1, 1, max_scratch=0).max_scratch, 0)
  assert_eq(Budget::new(1, 1, 1).max_scratch, 0x0fffffff)
  println("budget-regexp immutable-scratch-limit=1 invalid-limit-boundaries=3")
}
