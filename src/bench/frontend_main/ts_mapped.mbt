///|
fn mapped_modifier_name(modifier : @ts.MappedModifier) -> String {
  match modifier {
    Absent => "absent"
    Bare => "bare"
    Add => "add"
    Remove => "remove"
  }
}

///|
fn native_mapped_type(
  tree : @ts.Tree,
  span : Json,
  parameter : @ts.NodeId,
  name_type : @ts.NodeId?,
  value_type : @ts.NodeId?,
  members : @ts.IndexRange,
  readonly_modifier : @ts.MappedModifier,
  optional : @ts.MappedModifier,
) -> Json raise {
  let entries = []
  for i in 0..<members.length() {
    entries.push(native_type(tree, tree.list_at(members, i)))
  }
  {
    "kind": "MappedType",
    "span": span,
    "parameter": native_function_parameter(tree, parameter),
    "name_type": native_function_type(tree, name_type),
    "value_type": native_function_type(tree, value_type),
    "readonly": mapped_modifier_name(readonly_modifier),
    "optional": mapped_modifier_name(optional),
    "members": entries,
  }
}

///|
fn reference_mapped_modifier(node : Json?) -> String raise {
  match node {
    None => "absent"
    Some({ "kind": String("ReadonlyKeyword" | "QuestionToken"), .. }) => "bare"
    Some({ "kind": String("PlusToken"), .. }) => "add"
    Some({ "kind": String("MinusToken"), .. }) => "remove"
    _ => fail("invalid reference mapped type modifier")
  }
}

///|
fn reference_mapped_type(
  fields : Map[String, Json],
  children : Array[Json],
  span : Json,
) -> Json raise {
  let parameter_index = if children[0]
    is { "kind": String("TypeParameter"), .. } {
    0
  } else {
    1
  }
  let readonly_node = if parameter_index == 0 {
    None
  } else {
    Some(children[0])
  }
  let optional_node = reference_function_child(
    fields, children, "questionToken",
  )
  let value = reference_function_child(fields, children, "type")
  let tail_length = match fields.get("members") {
    Some(Array(indices)) => indices.length()
    None => 0
    _ => fail("invalid reference mapped member range")
  }
  let tail_start = children.length() - tail_length
  let name_start = parameter_index + 1
  let name_end = tail_start -
    (if value is Some(_) { 1 } else { 0 }) -
    (if optional_node is Some(_) { 1 } else { 0 })
  assert_true(name_end == name_start || name_end == name_start + 1)
  let name_type = if name_start == name_end {
    None
  } else {
    Some(children[name_start])
  }
  let entries = []
  for i in tail_start..<children.length() {
    entries.push(ref_type(children[i]))
  }
  {
    "kind": "MappedType",
    "span": span,
    "parameter": reference_function_parameter(children[parameter_index]),
    "name_type": reference_function_type(name_type),
    "value_type": reference_function_type(value),
    "readonly": reference_mapped_modifier(readonly_node),
    "optional": reference_mapped_modifier(optional_node),
    "members": entries,
  }
}
