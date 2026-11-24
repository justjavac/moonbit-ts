///|
fn expect_stop(
  action : () -> Budget raise BudgetStop,
  expected : BudgetStop,
) -> Unit raise {
  try action() catch {
    actual => assert_eq(actual, expected)
  } noraise {
    _ => fail("expected an exact regexp budget stop")
  }
}

///|
test "regexp work budget uses subtraction and preserves consumed work after failures" {
  let initial = Budget::new(2147483647, 3, 3)
  let charged = initial.charge(2147483646)
  assert_eq(charged.used, 2147483646)
  expect_stop(() => charged.charge(2), BudgetStop::WorkLimit)
  assert_eq(charged.used, 2147483646)
  let exhausted = charged.charge(1)
  assert_eq(exhausted.used, 2147483647)
  assert_eq(exhausted.charge(0).used, 2147483647)
  expect_stop(() => exhausted.charge(1), BudgetStop::WorkLimit)
  expect_stop(() => exhausted.charge(-1), BudgetStop::InvalidCharge)
  assert_eq(initial.used, 0)
  println(
    "regexp-budget int32-overflow-rejections=2 prior-work-preserved=2 negative-charges=1",
  )
}

///|
test "regexp depth and capture limits are resource stops distinct from invalid charges" {
  for (work, depth, captures) in [(-1, 1, 1), (1, -1, 1), (1, 1, -1)] {
    expect_stop(
      () => Budget::new(work, depth, captures),
      BudgetStop::InvalidLimits,
    )
  }
  let initial = Budget::new(6, 2, 1)
  let nested = initial.enter().enter()
  assert_eq(nested.depth, 2)
  assert_eq(nested.used, 2)
  expect_stop(() => nested.enter(), BudgetStop::DepthLimit)
  let captured = nested.capture()
  assert_eq(captured.captures, 1)
  assert_eq(captured.used, 3)
  expect_stop(() => captured.capture(), BudgetStop::CaptureLimit)
  let returned = captured.leave().leave()
  assert_eq(returned.depth, 0)
  assert_eq(returned.used, 5)
  assert_eq(returned.captures, 1)
  expect_stop(() => returned.leave(), BudgetStop::InvalidLeave)
  let zero = Budget::new(0, 0, 0)
  expect_stop(() => zero.enter(), BudgetStop::DepthLimit)
  expect_stop(() => zero.capture(), BudgetStop::CaptureLimit)
  assert_eq(zero.charge(0).used, 0)
  println(
    "regexp-budget negative-limit-rejections=3 depth-stops=2 capture-stops=2 charged-push-pop=4",
  )
}
