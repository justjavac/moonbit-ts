///|
fn native_function_type(tree : @ts.Tree, optional : @ts.NodeId?) -> Json raise {
  if optional is Some(id) {
    native_type(tree, id)
  } else {
    Json::null()
  }
}

///|
fn native_function_parameter(tree : @ts.Tree, id : @ts.NodeId) -> Json raise {
  let span = span_json(tree.span(id))
  match tree.data(id) {
    TypeParameter(name, constraint, default_type) =>
      {
        "span": span,
        "name": native_type(tree, name),
        "constraint": native_function_type(tree, constraint),
        "default": native_function_type(tree, default_type),
      }
    TypedParameter(binding, annotation, initializer) => {
      let flags = tree.flags(id)
      let value : Json = if initializer is Some(value) {
        span_json(tree.span(value))
      } else {
        Json::null()
      }
      {
        "span": span,
        "name": native_type(tree, binding),
        "type": native_function_type(tree, annotation),
        "initializer": value,
        "optional": (flags & @ts.PARAMETER_OPTIONAL) != 0U,
        "rest": (flags & @ts.PARAMETER_REST) != 0U,
      }
    }
    _ => fail("unexpected parameter in typed function fixture")
  }
}

///|
fn collect_native_functions(
  tree : @ts.Tree,
  id : @ts.NodeId,
  records : Array[Json],
) -> Unit raise {
  let payload = tree.data(id)
  let shape = match payload {
    FunctionDeclaration(name, types, parameters, return_type, body) =>
      Some(("FunctionDeclaration", name, types, parameters, return_type, body))
    FunctionExpression(name, types, parameters, return_type, body) =>
      Some(("FunctionExpression", name, types, parameters, return_type, body))
    ArrowFunctionExpression(types, parameters, return_type, body, _) =>
      Some(("ArrowFunction", None, types, parameters, return_type, body))
    _ => None
  }
  if shape is Some((kind, name, types, parameters, return_type, body)) {
    let type_params : Array[Json] = Array(capacity=types.length())
    for i in 0..<types.length() {
      type_params.push(native_function_parameter(tree, tree.list_at(types, i)))
    }
    let params : Array[Json] = Array(capacity=parameters.length())
    for i in 0..<parameters.length() {
      params.push(native_function_parameter(tree, tree.list_at(parameters, i)))
    }
    records.push({
      "kind": kind,
      "span": span_json(tree.span(id)),
      "name": native_function_type(tree, name),
      "types": type_params,
      "params": params,
      "return_type": native_function_type(tree, return_type),
      "body": span_json(tree.span(body)),
      "async": (tree.flags(id) & @ts.ASYNC) != 0U,
    })
  }
  for i in 0..<tree.child_count(id) {
    collect_native_functions(tree, tree.child_at(id, i), records)
  }
}

///|
fn reference_function_child(
  fields : Map[String, Json],
  children : Array[Json],
  key : String,
) -> Json? {
  if fields.get(key) is Some(Number(index, ..)) {
    children.get(index.to_int())
  } else {
    None
  }
}

///|
fn reference_function_type(child : Json?) -> Json raise {
  if child is Some(child) {
    ref_type(child)
  } else {
    Json::null()
  }
}

///|
fn reference_function_parameter(node : Json) -> Json raise {
  guard node
    is {
      "kind": String(kind),
      "fields": Object(fields),
      "children": Array(children),
      ..
    } else {
    fail("missing reference parameter")
  }
  let name = reference_function_type(
    reference_function_child(fields, children, "name"),
  )
  if kind == "TypeParameter" {
    {
      "span": ref_span(node),
      "name": name,
      "constraint": reference_function_type(
        reference_function_child(fields, children, "constraint"),
      ),
      "default": reference_function_type(
        reference_function_child(fields, children, "default"),
      ),
    }
  } else {
    assert_eq(kind, "Parameter")
    let initializer = if reference_function_child(
        fields, children, "initializer",
      )
      is Some(value) {
      ref_span(value)
    } else {
      Json::null()
    }
    {
      "span": ref_span(node),
      "name": name,
      "type": reference_function_type(
        reference_function_child(fields, children, "type"),
      ),
      "initializer": initializer,
      "optional": fields.get("questionToken") is Some(_),
      "rest": fields.get("dotDotDotToken") is Some(_),
    }
  }
}

///|
fn reference_function_parameters(
  fields : Map[String, Json],
  children : Array[Json],
  key : String,
) -> Array[Json] raise {
  if fields.get(key) is Some(Array(indices)) {
    indices.map(index => {
      guard index is Number(index, ..) else { fail("missing parameter index") }
      reference_function_parameter(children[index.to_int()])
    })
  } else {
    []
  }
}

///|
fn collect_reference_functions(
  node : Json,
  records : Array[Json],
) -> Unit raise {
  guard node
    is {
      "kind": String(kind),
      "fields": Object(fields),
      "children": Array(children),
      ..
    } else {
    fail("missing reference function node")
  }
  if kind is ("FunctionDeclaration" | "FunctionExpression" | "ArrowFunction") {
    guard reference_function_child(fields, children, "body") is Some(body) else {
      fail("missing reference function body")
    }
    records.push({
      "kind": kind,
      "span": ref_span(node),
      "name": reference_function_type(
        reference_function_child(fields, children, "name"),
      ),
      "types": reference_function_parameters(fields, children, "typeParameters"),
      "params": reference_function_parameters(fields, children, "parameters"),
      "return_type": reference_function_type(
        reference_function_child(fields, children, "type"),
      ),
      "body": ref_span(body),
      "async": children.any(child => {
        child is { "kind": String("AsyncKeyword"), .. }
      }),
    })
  }
  for child in children {
    collect_reference_functions(child, records)
  }
}
