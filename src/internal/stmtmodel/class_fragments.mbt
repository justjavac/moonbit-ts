///|
fn private_identifier(spelling : String, name : String) -> Fragment {
  fragment("PrivateIdentifier", spelling, [("name", Json::string(name))])
}

///|
fn class_field(
  key : Fragment,
  value : Fragment?,
  gap : String,
  computed~ : Bool = false,
  is_static~ : Bool = false,
) -> Fragment {
  let modifier = if is_static { "static" + gap } else { "" }
  let key_text = if computed { "[" + key.text + "]" } else { key.text }
  let prefix = modifier + key_text
  let (text, value_node) = match value {
    Some(value) => {
      let prefix = prefix + gap + "=" + gap
      (prefix + value.text, relocate(value.node, byte_length(prefix)))
    }
    None => (prefix, Json::null())
  }
  fragment("PropertyDefinition", text + ";", [
    ("decorators", Json::array([])),
    (
      "key",
      relocate(key.node, byte_length(modifier) + (if computed { 1 } else { 0 })),
    ),
    ("value", value_node),
    ("computed", Json::boolean(computed)),
    ("static", Json::boolean(is_static)),
  ])
}

///|
fn class_method(
  key : Fragment,
  parameters : ArrayView[Fragment],
  body : Fragment,
  gap : String,
  kind~ : String = "method",
  computed~ : Bool = false,
  is_static~ : Bool = false,
  async_function~ : Bool = false,
  generator~ : Bool = false,
) -> Fragment {
  let prefix = (if is_static { "static" + gap } else { "" }) +
    (if async_function { "async " } else { "" }) +
    (if generator { "*" + gap } else { "" }) +
    (if kind is ("get" | "set") { kind + gap } else { "" })
  let key_text = if computed { "[" + key.text + "]" } else { key.text }
  let signature = prefix + key_text + gap
  let value = function_fragment(
    None,
    parameters,
    body,
    gap,
    declaration=false,
    async_function~,
    generator~,
    method_value=true,
  )
  fragment("MethodDefinition", signature + value.text, [
    ("decorators", Json::array([])),
    (
      "key",
      relocate(key.node, byte_length(prefix) + (if computed { 1 } else { 0 })),
    ),
    ("value", relocate(value.node, byte_length(signature))),
    ("kind", Json::string(kind)),
    ("computed", Json::boolean(computed)),
    ("static", Json::boolean(is_static)),
  ])
}

///|
fn class_static_block(items : ArrayView[Fragment], gap : String) -> Fragment {
  let body = block(items, gap)
  guard body.node is Object(fields) else {
    abort("independent block fields missing")
  }
  let prefix = "static" + gap
  fragment("StaticBlock", prefix + body.text, [
    ("body", relocate(fields["body"], byte_length(prefix))),
  ])
}

///|
fn class_fragment(
  name : Fragment?,
  heritage : Fragment?,
  members : ArrayView[Fragment],
  gap : String,
  declaration~ : Bool = true,
) -> Fragment {
  let text = StringBuilder()
  text.write_string("class" + gap)
  let name_node = match name {
    Some(name) => {
      let node = relocate(name.node, byte_length(text.to_string()))
      text.write_string(name.text)
      node
    }
    None => Json::null()
  }
  let heritage_node = match heritage {
    Some(value) => {
      text.write_string(gap + "extends" + gap)
      let node = relocate(value.node, byte_length(text.to_string()))
      text.write_string(value.text)
      node
    }
    None => Json::null()
  }
  text.write_string(gap)
  let body_start = byte_length(text.to_string())
  let body_text = StringBuilder()
  let body : Array[Json] = []
  body_text.write_string("{")
  for element in members {
    body_text.write_string(gap)
    body.push(relocate(element.node, byte_length(body_text.to_string())))
    body_text.write_string(element.text)
  }
  body_text.write_string(gap + "}")
  let body_node = fragment("ClassBody", body_text.to_string(), [
    ("body", Json::array(body)),
  ])
  text.write_string(body_node.text)
  fragment(
    if declaration {
      "ClassDeclaration"
    } else {
      "ClassExpression"
    },
    text.to_string(),
    [
      ("decorators", Json::array([])),
      ("id", name_node),
      ("superClass", heritage_node),
      ("body", relocate(body_node.node, body_start)),
    ],
  )
}
