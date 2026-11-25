///|
test "diagnostic ordering is invariant under input permutations and retains every parameter" {
  let span : @source.Span = { start: 7, end: 8, }
  let parameters : Array[Array[@diagnostics.Parameter]] = [
    [],
    [Number(-5)],
    [Number(0)],
    [Number(0), Number(1)],
    [Number(2)],
    [Text("")],
    [Text("a")],
    [Text("z")],
    [Text("aa")],
  ]
  let expected = parameters.map(values => {
    @diagnostics.Diagnostic(ExpectedToken, span, parameters=values[:])
  })
  for rotation in 0..<expected.length() {
    for reversed in [false, true] {
      let actual : Array[@diagnostics.Diagnostic] = []
      for index in 0..<expected.length() {
        let offset = if reversed {
          expected.length() - 1 - index
        } else {
          index
        }
        actual.push(expected[(rotation + offset) % expected.length()])
      }
      actual.sort_by(diagnostic_order)
      for index in 0..<actual.length() {
        assert_eq(actual[index].code, ExpectedToken)
        assert_eq(actual[index].span, span)
        assert_eq(actual[index].parameters(), parameters[index][:])
      }
    }
  }
  let error = @diagnostics.Diagnostic(ExpectedToken, span, parameters=[
    Text("longer"),
  ])
  let warning = @diagnostics.Diagnostic(ExpectedToken, span, severity=Warning, parameters=[
    Number(-10),
  ])
  assert_true(diagnostic_order(error, warning) < 0)
  assert_true(diagnostic_order(warning, error) > 0)
  assert_eq(diagnostic_order(error, error), 0)
  let earlier = @diagnostics.Diagnostic(UnexpectedToken, { start: 6, end: 7, })
  let shorter = @diagnostics.Diagnostic(ExpectedExpression, {
    start: 7,
    end: 7,
  })
  assert_true(diagnostic_order(earlier, shorter) < 0)
  assert_true(diagnostic_order(shorter, error) < 0)
  println(
    "diagnostic-order permutations=18 structured-records=162 severity-span-checks=5",
  )
}
