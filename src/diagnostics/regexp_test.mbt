///|
test "regexp diagnostics preserve structural integer reasons and format them on demand" {
  assert_eq(@diagnostics.SCHEMA_VERSION, 27U)
  assert_eq(@diagnostics.Code::InvalidRegExpFlags.id(), 1014U)
  assert_eq(@diagnostics.Code::InvalidRegExpPattern.id(), 1072U)
  let parameters : Array[@diagnostics.Parameter] = [Number(17)]
  let issue = @diagnostics.Diagnostic(
    InvalidRegExpPattern,
    { start: 8, end: 19, },
    parameters~,
  )
  parameters[0] = Number(23)
  assert_eq(issue.parameters()[0], Number(17))
  assert_eq(
    issue.message(),
    "A named regular expression backreference has no capture.",
  )
  let order = @diagnostics.Diagnostic(
    InvalidRegExpPattern,
    { start: 1, end: 7, },
    parameters=[Number(10)],
  )
  assert_eq(
    order.message(),
    "A regular expression quantifier minimum exceeds its maximum.",
  )
  let strings = @diagnostics.Diagnostic(
    InvalidRegExpPattern,
    { start: 1, end: 12, },
    parameters=[Number(23)],
  )
  assert_eq(strings.message(), "A negated Unicode set cannot contain strings.")
  let unknown = @diagnostics.Diagnostic(
    InvalidRegExpPattern,
    { start: 0, end: 0, },
    parameters=[Number(99)],
  )
  assert_eq(unknown.message(), "Invalid regular expression pattern.")
}
