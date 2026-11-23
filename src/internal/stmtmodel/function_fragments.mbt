///|
fn function_fragment(
  name : Fragment?,
  parameters : ArrayView[Fragment],
  body : Fragment,
  gap : String,
  declaration~ : Bool,
  async_function~ : Bool = false,
  generator~ : Bool = false,
  method_value~ : Bool = false,
) -> Fragment {
  let text = StringBuilder()
  let name_prefix = (if async_function { "async " } else { "" }) +
    "function" +
    (if generator { "*" } else { "" }) +
    gap
  let identity = if method_value {
    Json::null()
  } else {
    text.write_string(name_prefix)
    match name {
      Some(name) => {
        text.write_string(name.text)
        relocate(name.node, byte_length(name_prefix))
      }
      None => Json::null()
    }
  }
  text.write_string("(" + gap)
  let params : Array[Json] = []
  for index, parameter in parameters {
    if index > 0 {
      text.write_string("," + gap)
    }
    params.push(relocate(parameter.node, byte_length(text.to_string())))
    text.write_string(parameter.text)
  }
  text.write_string(gap + ")" + gap)
  let body_node = relocate(body.node, byte_length(text.to_string()))
  text.write_string(body.text)
  fragment(
    if declaration {
      "FunctionDeclaration"
    } else {
      "FunctionExpression"
    },
    text.to_string(),
    [
      ("id", identity),
      ("params", Json::array(params)),
      ("body", body_node),
      ("generator", Json::boolean(generator)),
      ("async", Json::boolean(async_function)),
      ("expression", Json::boolean(false)),
    ],
  )
}

///|
fn arrow_fragment(
  parameters : ArrayView[Fragment],
  body : Fragment,
  gap : String,
  async_function~ : Bool = false,
  single~ : Bool = false,
  expression~ : Bool = true,
) -> Fragment {
  let text = StringBuilder()
  let params : Array[Json] = []
  if async_function {
    text.write_string("async ")
  }
  if !single {
    text.write_string("(" + gap)
  }
  for index, parameter in parameters {
    if index > 0 {
      text.write_string("," + gap)
    }
    params.push(relocate(parameter.node, byte_length(text.to_string())))
    text.write_string(parameter.text)
  }
  if !single {
    text.write_string(gap + ")")
  }
  text.write_string(" => " + gap)
  let value = relocate(body.node, byte_length(text.to_string()))
  text.write_string(body.text)
  fragment("ArrowFunctionExpression", text.to_string(), [
    ("id", Json::null()),
    ("params", Json::array(params)),
    ("body", value),
    ("generator", Json::boolean(false)),
    ("async", Json::boolean(async_function)),
    ("expression", Json::boolean(expression)),
  ])
}

///|
fn method_property(
  key : Fragment,
  parameters : ArrayView[Fragment],
  body : Fragment,
  gap : String,
  kind~ : String = "init",
  computed~ : Bool = false,
  async_function~ : Bool = false,
  generator~ : Bool = false,
) -> Fragment {
  let prefix = (if async_function { "async " } else { "" }) +
    (if generator { "*" + gap } else { "" }) +
    (if kind != "init" { kind + gap } else { "" })
  let key_text = if computed { "[" + key.text + "]" } else { key.text }
  let signature_prefix = prefix + key_text + gap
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
  fragment("Property", signature_prefix + value.text, [
    ("kind", Json::string(kind)),
    (
      "key",
      relocate(key.node, byte_length(prefix) + (if computed { 1 } else { 0 })),
    ),
    ("value", relocate(value.node, byte_length(signature_prefix))),
    ("method", Json::boolean(kind == "init")),
    ("shorthand", Json::boolean(false)),
    ("computed", Json::boolean(computed)),
  ])
}
