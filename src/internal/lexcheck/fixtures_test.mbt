///|
test "independent fixed token traces preserve spans flags requested values errors and EOF" {
  let cases = @lexcheck.fixed_fixtures()
  assert_true(cases.length() >= 35)
  let failures : Array[String] = []
  for fixture in cases {
    for peek in [false, true] {
      if @lexcheck.verify_fixture(fixture, peek~) is Some(failure) {
        failures.push("\{failure.check}: \{failure.detail}")
      }
    }
  }
  assert_eq(failures.length(), 0, msg=failures.join("\n"))
}
