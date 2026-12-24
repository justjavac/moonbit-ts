///|
test "scratch exhaustion adds a stable resource code and owns its limit parameter" {
  assert_eq(@diagnostics.SCHEMA_VERSION, 29U)
  assert_eq(@diagnostics.Code::NodeBudgetExceeded.id(), 2001U)
  assert_eq(@diagnostics.Code::WorkBudgetExceeded.id(), 2002U)
  assert_eq(@diagnostics.Code::ScratchBudgetExceeded.id(), 2003U)
  assert_eq(@diagnostics.Code::OutputBudgetExceeded.id(), 2004U)
  assert_eq(@diagnostics.Code::InvalidRegExpPattern.id(), 1072U)
  let parameters : Array[@diagnostics.Parameter] = [Number(16)]
  let issue = @diagnostics.Diagnostic(
    ScratchBudgetExceeded,
    { start: 7, end: 7, },
    parameters~,
  )
  parameters[0] = Number(0)
  assert_eq(issue.parameters(), [@diagnostics.Parameter::Number(16)][:])
  assert_eq(issue.message(), "Parser temporary storage budget exceeded.")
  json_inspect(issue, content={
    "code": 2003,
    "severity": "error",
    "span": { "start": 7, "end": 7 },
    "parameters": [["Number", 16]],
  })
}
