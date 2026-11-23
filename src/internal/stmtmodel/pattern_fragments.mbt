///|
fn argument_element(
  value : Fragment,
  rest~ : Bool,
  pattern~ : Bool,
) -> Fragment {
  if rest {
    fragment(
      if pattern {
        "RestElement"
      } else {
        "SpreadElement"
      },
      "..." + value.text,
      [("argument", relocate(value.node, 3))],
    )
  } else {
    value
  }
}

///|
fn default_pattern(left : Fragment, right : Fragment, gap : String) -> Fragment {
  let prefix = left.text + gap + "=" + gap
  fragment("AssignmentPattern", prefix + right.text, [
    ("left", left.node),
    ("right", relocate(right.node, byte_length(prefix))),
  ])
}

///|
fn array_fragment(
  elements : ArrayView[Fragment?],
  gap : String,
  pattern~ : Bool,
) -> Fragment {
  let text = StringBuilder()
  let values : Array[Json] = []
  text.write_string("[" + gap)
  for index, value in elements {
    if index > 0 {
      text.write_string("," + gap)
    }
    match value {
      Some(value) => {
        values.push(relocate(value.node, byte_length(text.to_string())))
        text.write_string(value.text)
      }
      None => values.push(Json::null())
    }
  }
  if elements.last() is Some(None) {
    text.write_string(",")
  }
  text.write_string(gap + "]")
  fragment(
    if pattern {
      "ArrayPattern"
    } else {
      "ArrayExpression"
    },
    text.to_string(),
    [("elements", Json::array(values))],
  )
}

///|
fn pattern_property(
  key : Fragment,
  value : Fragment,
  gap : String,
  computed~ : Bool = false,
  shorthand~ : Bool = false,
) -> Fragment {
  let key_text = if computed { "[" + key.text + "]" } else { key.text }
  let prefix = key_text + ":" + gap
  let text = if shorthand { value.text } else { prefix + value.text }
  fragment("Property", text, [
    ("kind", Json::string("init")),
    ("key", relocate(key.node, if computed { 1 } else { 0 })),
    (
      "value",
      relocate(value.node, if shorthand { 0 } else { byte_length(prefix) }),
    ),
    ("method", Json::boolean(false)),
    ("computed", Json::boolean(computed)),
    ("shorthand", Json::boolean(shorthand)),
  ])
}

///|
fn object_fragment(
  properties : ArrayView[Fragment],
  gap : String,
  pattern~ : Bool,
) -> Fragment {
  let text = StringBuilder()
  let values : Array[Json] = []
  text.write_string("{" + gap)
  for index, value in properties {
    if index > 0 {
      text.write_string("," + gap)
    }
    values.push(relocate(value.node, byte_length(text.to_string())))
    text.write_string(value.text)
  }
  text.write_string(gap + "}")
  fragment(
    if pattern {
      "ObjectPattern"
    } else {
      "ObjectExpression"
    },
    text.to_string(),
    [("properties", Json::array(values))],
  )
}

///|
fn member_access(
  object_node : Fragment,
  property : Fragment,
  computed~ : Bool = false,
) -> Fragment {
  let prefix = object_node.text + (if computed { "[" } else { "." })
  fragment(
    "MemberExpression",
    prefix + property.text + (if computed { "]" } else { "" }),
    [
      ("object", object_node.node),
      ("property", relocate(property.node, byte_length(prefix))),
      ("computed", Json::boolean(computed)),
      ("optional", Json::boolean(false)),
    ],
  )
}

///|
fn meta_property() -> Fragment {
  fragment("MetaProperty", "new.target", [
    ("meta", identifier("new").node),
    ("property", relocate(identifier("target").node, 4)),
  ])
}

///|
fn suspension(
  value : Fragment?,
  gap : String,
  await_value~ : Bool,
  delegate~ : Bool = false,
) -> Fragment {
  let keyword = if await_value { "await" } else { "yield" }
  let prefix = keyword + (if delegate { "*" } else { "" }) + " "
  let argument = match value {
    Some(value) => relocate(value.node, byte_length(prefix))
    None => Json::null()
  }
  let fields : Array[(String, Json)] = [("argument", argument)]
  if !await_value {
    fields.push(("delegate", Json::boolean(delegate)))
  }
  let text = match value {
    Some(value) => prefix + value.text
    None => keyword
  }
  ignore(gap) // No-LineTerminator around Yield and its argument is kept explicit.
  fragment(
    if await_value {
      "AwaitExpression"
    } else {
      "YieldExpression"
    },
    text,
    fields[:],
  )
}
