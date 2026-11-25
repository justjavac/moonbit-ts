///|
/// Fully order retained diagnostics without formatting or allocating sort keys.
fn diagnostic_order(
  left : @diagnostics.Diagnostic,
  right : @diagnostics.Diagnostic,
) -> Int32 {
  let start = left.span.start.compare(right.span.start)
  if start != 0 {
    return start
  }
  let end = left.span.end.compare(right.span.end)
  if end != 0 {
    return end
  }
  let code = left.code.id().compare(right.code.id())
  if code != 0 {
    return code
  }
  if left.severity != right.severity {
    return if left.severity == Error { -1 } else { 1 }
  }
  let left_parameters = left.parameters()
  let right_parameters = right.parameters()
  for index in 0..<left_parameters.length().min(right_parameters.length()) {
    let order = match (left_parameters[index], right_parameters[index]) {
      (Number(a), Number(b)) => a.compare(b)
      (Text(a), Text(b)) => a.compare(b)
      (Number(_), Text(_)) => -1
      (Text(_), Number(_)) => 1
    }
    if order != 0 {
      return order
    }
  }
  left_parameters.length().compare(right_parameters.length())
}
