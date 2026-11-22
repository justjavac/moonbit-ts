///|
/// A grammar-owned source fragment and its independent ESTree expectation.
priv struct Fragment {
  text : String
  node : Json
}

///|
fn byte_length(text : String) -> Int32 {
  @utf8.encode(text).length()
}

///|
fn relocate(value : Json, offset : Int32) -> Json {
  match value {
    Object(fields) => {
      let result : Map[String, Json] = Map([])
      for key, value in fields {
        result[key] = if key is ("start" | "end") {
          match value {
            Number(number, ..) => Json::number(number + offset.to_double())
            _ => abort("model position must be numeric")
          }
        } else {
          relocate(value, offset)
        }
      }
      Json::object(result)
    }
    Array(values) => Json::array(values.map(value => relocate(value, offset)))
    _ => value
  }
}

///|
fn fragment(
  kind : String,
  text : String,
  fields : ArrayView[(String, Json)],
) -> Fragment {
  let values : Map[String, Json] = Map([
    ("type", Json::string(kind)),
    ("start", Json::number(0.0)),
    ("end", Json::number(byte_length(text).to_double())),
  ])
  for (key, value) in fields {
    values[key] = value
  }
  { text, node: Json::object(values), }
}

///|
fn identifier(spelling : String, name~ : String = spelling) -> Fragment {
  fragment("Identifier", spelling, [("name", Json::string(name))])
}

///|
fn number(value : Int32) -> Fragment {
  let raw = value.to_string()
  fragment("Literal", raw, [
    ("value", Json::number(value.to_double())),
    ("raw", Json::string(raw)),
  ])
}

///|
fn string_literal(raw : String, value : String) -> Fragment {
  fragment("Literal", raw, [
    ("value", Json::string(value)),
    ("raw", Json::string(raw)),
  ])
}

///|
fn expression_statement(value : Fragment, semicolon~ : Bool = true) -> Fragment {
  fragment(
    "ExpressionStatement",
    value.text + (if semicolon { ";" } else { "" }),
    [("expression", value.node)],
  )
}

///|
fn empty_statement() -> Fragment {
  fragment("EmptyStatement", ";", [])
}

///|
fn debugger_statement() -> Fragment {
  fragment("DebuggerStatement", "debugger;", [])
}

///|
fn block(statements : ArrayView[Fragment], gap : String) -> Fragment {
  let text = StringBuilder()
  let body : Array[Json] = []
  text.write_string("{")
  for statement in statements {
    text.write_string(gap)
    body.push(relocate(statement.node, byte_length(text.to_string())))
    text.write_string(statement.text)
  }
  text.write_string(gap + "}")
  fragment("BlockStatement", text.to_string(), [("body", Json::array(body))])
}

///|
fn infix(
  left : Fragment,
  operator : String,
  right : Fragment,
  gap : String,
) -> Fragment {
  let prefix = left.text + gap + operator + gap
  fragment(
    if operator == "=" {
      "AssignmentExpression"
    } else {
      "BinaryExpression"
    },
    prefix + right.text,
    [
      ("left", left.node),
      ("right", relocate(right.node, byte_length(prefix))),
      ("operator", Json::string(operator)),
    ],
  )
}

///|
fn grouped(value : Fragment, preserve : Bool) -> Fragment {
  let node = relocate(value.node, 1)
  if preserve {
    fragment("ParenthesizedExpression", "(" + value.text + ")", [
      ("expression", node),
    ])
  } else {
    { text: "(" + value.text + ")", node, }
  }
}

///|
fn sequence(first : Fragment, second : Fragment, gap : String) -> Fragment {
  let prefix = first.text + "," + gap
  fragment("SequenceExpression", prefix + second.text, [
    (
      "expressions",
      Json::array([first.node, relocate(second.node, byte_length(prefix))]),
    ),
  ])
}

///|
fn conditional(
  condition : Fragment,
  yes : Fragment,
  no : Fragment,
  gap : String,
) -> Fragment {
  let prefix = condition.text + gap + "?" + gap
  let alternate_prefix = prefix + yes.text + gap + ":" + gap
  fragment("ConditionalExpression", alternate_prefix + no.text, [
    ("test", condition.node),
    ("consequent", relocate(yes.node, byte_length(prefix))),
    ("alternate", relocate(no.node, byte_length(alternate_prefix))),
  ])
}

///|
fn call(callee : Fragment, argument : Fragment) -> Fragment {
  let prefix = callee.text + "("
  fragment("CallExpression", prefix + argument.text + ")", [
    ("callee", callee.node),
    ("arguments", Json::array([relocate(argument.node, byte_length(prefix))])),
    ("optional", Json::boolean(false)),
  ])
}
