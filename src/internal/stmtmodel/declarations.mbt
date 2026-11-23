///|
fn declaration(
  kind : String,
  binding : Fragment,
  initializer : Fragment?,
  gap : String,
  semicolon~ : Bool = true,
) -> Fragment {
  let initializer_text = match initializer {
    Some(value) => gap + "=" + gap + value.text
    None => ""
  }
  let declarator_text = binding.text + initializer_text
  let init = match initializer {
    Some(value) =>
      relocate(value.node, byte_length(binding.text + gap + "=" + gap))
    None => Json::null()
  }
  let declarator = fragment("VariableDeclarator", declarator_text, [
    ("id", binding.node),
    ("init", init),
  ])
  // Resource declaration keywords and the binding share a no-LineTerminator
  // boundary; initializer/list trivia still uses the selected source variant.
  let prefix = kind +
    (if kind is ("using" | "await using") { " " } else { gap })
  fragment(
    "VariableDeclaration",
    prefix + declarator_text + (if semicolon { ";" } else { "" }),
    [
      ("kind", Json::string(kind)),
      (
        "declarations",
        Json::array([relocate(declarator.node, byte_length(prefix))]),
      ),
    ],
  )
}

///|
fn function_declaration(
  name : Fragment,
  parameter : Fragment,
  body : Fragment,
  gap : String,
) -> Fragment {
  let parameter_prefix = "function" + gap + name.text + "("
  let body_prefix = parameter_prefix + parameter.text + ")" + gap
  fragment("FunctionDeclaration", body_prefix + body.text, [
    ("id", relocate(name.node, byte_length("function" + gap))),
    (
      "params",
      Json::array([relocate(parameter.node, byte_length(parameter_prefix))]),
    ),
    ("body", relocate(body.node, byte_length(body_prefix))),
    ("generator", Json::boolean(false)),
    ("async", Json::boolean(false)),
    ("expression", Json::boolean(false)),
  ])
}

///|
fn return_statement(argument : Fragment?, semicolon~ : Bool = true) -> Fragment {
  let argument_text = match argument {
    Some(value) => " " + value.text
    None => ""
  }
  let text = "return" + argument_text
  fragment("ReturnStatement", text + (if semicolon { ";" } else { "" }), [
    (
      "argument",
      match argument {
        Some(value) => relocate(value.node, 7)
        None => Json::null()
      },
    ),
  ])
}

///|
fn throw_statement(argument : Fragment) -> Fragment {
  fragment("ThrowStatement", "throw " + argument.text + ";", [
    ("argument", relocate(argument.node, 6)),
  ])
}

///|
fn jump(kind : String, label : Fragment?) -> Fragment {
  let spelling = if kind == "BreakStatement" { "break" } else { "continue" }
  let prefix = spelling + " "
  let label_text = match label {
    Some(value) => " " + value.text
    None => ""
  }
  fragment(kind, spelling + label_text + ";", [
    (
      "label",
      match label {
        Some(value) => relocate(value.node, byte_length(prefix))
        None => Json::null()
      },
    ),
  ])
}

///|
fn labeled(label : Fragment, body : Fragment, gap : String) -> Fragment {
  let prefix = label.text + ":" + gap
  fragment("LabeledStatement", prefix + body.text, [
    ("label", label.node),
    ("body", relocate(body.node, byte_length(prefix))),
  ])
}
