///|
fn switch_case(
  condition : Fragment?,
  statements : ArrayView[Fragment],
  gap : String,
) -> Fragment {
  let text = StringBuilder()
  let condition_prefix = "case" + gap
  let test_node = match condition {
    Some(value) => {
      text.write_string(condition_prefix + value.text + ":")
      relocate(value.node, byte_length(condition_prefix))
    }
    None => {
      text.write_string("default:")
      Json::null()
    }
  }
  let body : Array[Json] = []
  for statement in statements {
    text.write_string(gap)
    body.push(relocate(statement.node, byte_length(text.to_string())))
    text.write_string(statement.text)
  }
  fragment("SwitchCase", text.to_string(), [
    ("test", test_node),
    ("consequent", Json::array(body)),
  ])
}

///|
fn switch_statement(
  condition : Fragment,
  cases : ArrayView[Fragment],
  gap : String,
) -> Fragment {
  let prefix = "switch" + gap + "("
  let text = StringBuilder()
  text.write_string(prefix + condition.text + ")" + gap + "{")
  let body : Array[Json] = []
  for clause in cases {
    text.write_string(gap)
    body.push(relocate(clause.node, byte_length(text.to_string())))
    text.write_string(clause.text)
  }
  text.write_string(gap + "}")
  fragment("SwitchStatement", text.to_string(), [
    ("discriminant", relocate(condition.node, byte_length(prefix))),
    ("cases", Json::array(body)),
  ])
}

///|
fn catch_clause(
  parameter : Fragment?,
  body : Fragment,
  gap : String,
) -> Fragment {
  let parameter_prefix = "catch" + gap + "("
  let body_prefix = match parameter {
    Some(value) => parameter_prefix + value.text + ")" + gap
    None => "catch" + gap
  }
  fragment("CatchClause", body_prefix + body.text, [
    (
      "param",
      match parameter {
        Some(value) => relocate(value.node, byte_length(parameter_prefix))
        None => Json::null()
      },
    ),
    ("body", relocate(body.node, byte_length(body_prefix))),
  ])
}

///|
fn try_statement(
  body : Fragment,
  handler : Fragment?,
  finalizer : Fragment?,
  gap : String,
) -> Fragment {
  let prefix = "try" + gap
  let text = StringBuilder()
  text.write_string(prefix + body.text)
  let handler_node = match handler {
    Some(value) => {
      text.write_string(gap)
      let node = relocate(value.node, byte_length(text.to_string()))
      text.write_string(value.text)
      node
    }
    None => Json::null()
  }
  let finalizer_node = match finalizer {
    Some(value) => {
      text.write_string(gap + "finally" + gap)
      let node = relocate(value.node, byte_length(text.to_string()))
      text.write_string(value.text)
      node
    }
    None => Json::null()
  }
  fragment("TryStatement", text.to_string(), [
    ("block", relocate(body.node, byte_length(prefix))),
    ("handler", handler_node),
    ("finalizer", finalizer_node),
  ])
}
