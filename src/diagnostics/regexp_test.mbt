///|
test "regexp diagnostics preserve structural integer reasons and format them on demand" {
  assert_eq(@diagnostics.SCHEMA_VERSION, 29U)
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

///|
test "each regexp reason renders its specific diagnostic message" {
  let messages = [
    "Invalid UTF-8 in a regular expression pattern.", "Unexpected character in a regular expression pattern.",
    "Invalid regular expression group.", "Unterminated regular expression group.",
    "Unterminated regular expression character class.", "Unterminated regular expression escape.",
    "Invalid regular expression escape.", "Invalid regular expression backreference.",
    "Invalid regular expression quantifier.", "A regular expression quantifier minimum exceeds its maximum.",
    "A regular expression quantifier has no repeatable term.", "Invalid regular expression character range.",
    "Regular expression validation exceeded its work budget.", "Regular expression validation exceeded its depth budget.",
    "Regular expression validation exceeded its capture budget.", "Invalid regular expression capture name.",
    "A named regular expression backreference has no capture.", "Regular expression captures with this name can participate together.",
    "Invalid regular expression modifier flags.", "Invalid Unicode property in a regular expression.",
    "Invalid Unicode set in a regular expression.", "Invalid Unicode class string in a regular expression.",
    "A negated Unicode set cannot contain strings.",
  ]
  let span : @source.Span = { start: 5, end: 7, }
  for index, expected in messages {
    let issue = @diagnostics.Diagnostic(InvalidRegExpPattern, span, parameters=[
      Number(index + 1),
    ])
    assert_eq(issue.message(), expected, msg="reason \{index + 1}")
  }
  assert_eq(
    @diagnostics.Diagnostic(InvalidRegExpPattern, span).message(),
    "Invalid regular expression pattern.",
  )
}
