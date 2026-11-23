///|
fn condition_body(
  kind : String,
  spelling : String,
  condition : Fragment,
  body : Fragment,
  gap : String,
) -> Fragment {
  let test_prefix = spelling + gap + "("
  let body_prefix = test_prefix + condition.text + ")" + gap
  fragment(kind, body_prefix + body.text, [
    ("test", relocate(condition.node, byte_length(test_prefix))),
    ("body", relocate(body.node, byte_length(body_prefix))),
  ])
}

///|
fn if_statement(
  condition : Fragment,
  yes : Fragment,
  no : Fragment?,
  gap : String,
) -> Fragment {
  let test_prefix = "if" + gap + "("
  let yes_prefix = test_prefix + condition.text + ")" + gap
  let alternate_prefix = yes_prefix + yes.text + gap + "else" + gap
  let no_text = match no {
    Some(value) => gap + "else" + gap + value.text
    None => ""
  }
  let text = yes_prefix + yes.text + no_text
  fragment("IfStatement", text, [
    ("test", relocate(condition.node, byte_length(test_prefix))),
    ("consequent", relocate(yes.node, byte_length(yes_prefix))),
    (
      "alternate",
      match no {
        Some(value) => relocate(value.node, byte_length(alternate_prefix))
        None => Json::null()
      },
    ),
  ])
}

///|
fn do_statement(
  body : Fragment,
  condition : Fragment,
  gap : String,
  semicolon~ : Bool = true,
) -> Fragment {
  let body_prefix = "do" + gap
  let test_prefix = body_prefix + body.text + gap + "while" + gap + "("
  fragment(
    "DoWhileStatement",
    test_prefix + condition.text + ")" + (if semicolon { ";" } else { "" }),
    [
      ("body", relocate(body.node, byte_length(body_prefix))),
      ("test", relocate(condition.node, byte_length(test_prefix))),
    ],
  )
}

///|
fn classic_for(
  initializer : Fragment?,
  condition : Fragment?,
  update : Fragment?,
  body : Fragment,
  gap : String,
) -> Fragment {
  let text = StringBuilder()
  text.write_string("for" + gap + "(")
  let values : Map[String, Json] = Map([])
  for
    (key, value) in [
      ("init", initializer),
      ("test", condition),
      ("update", update),
    ] {
    match value {
      Some(value) => {
        values[key] = relocate(value.node, byte_length(text.to_string()))
        text.write_string(value.text)
      }
      None => values[key] = Json::null()
    }
    if key != "update" {
      text.write_string(";" + gap)
    }
  }
  text.write_string(")" + gap)
  values["body"] = relocate(body.node, byte_length(text.to_string()))
  text.write_string(body.text)
  fragment("ForStatement", text.to_string(), values.iter().to_array())
}

///|
fn for_in_of(
  left : Fragment,
  right : Fragment,
  body : Fragment,
  of~ : Bool,
  gap : String,
  await_iteration~ : Bool = false,
) -> Fragment {
  let left_prefix = "for" +
    (if await_iteration { " await" } else { "" }) +
    gap +
    "("
  let right_prefix = left_prefix +
    left.text +
    gap +
    (if of { "of" } else { "in" }) +
    gap
  let body_prefix = right_prefix + right.text + ")" + gap
  let values : Array[(String, Json)] = [
    ("left", relocate(left.node, byte_length(left_prefix))),
    ("right", relocate(right.node, byte_length(right_prefix))),
    ("body", relocate(body.node, byte_length(body_prefix))),
  ]
  if of {
    values.push(("await", Json::boolean(await_iteration)))
  }
  fragment(
    if of {
      "ForOfStatement"
    } else {
      "ForInStatement"
    },
    body_prefix + body.text,
    values[:],
  )
}

///|
fn with_statement(
  object_node : Fragment,
  body : Fragment,
  gap : String,
) -> Fragment {
  let object_prefix = "with" + gap + "("
  let body_prefix = object_prefix + object_node.text + ")" + gap
  fragment("WithStatement", body_prefix + body.text, [
    ("object", relocate(object_node.node, byte_length(object_prefix))),
    ("body", relocate(body.node, byte_length(body_prefix))),
  ])
}
