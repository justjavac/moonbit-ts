///|
fn native_template_type(
  tree : @ts.Tree,
  span : Json,
  quasis : @ts.IndexRange,
  substitutions : @ts.IndexRange,
) -> Json raise {
  let raw_tokens = []
  let types = []
  for i in 0..<quasis.length() {
    raw_tokens.push(span_json(tree.span(tree.list_at(quasis, i))))
  }
  for i in 0..<substitutions.length() {
    types.push(native_type(tree, tree.list_at(substitutions, i)))
  }
  {
    "kind": "TemplateLiteralType",
    "span": span,
    "quasis": raw_tokens,
    "substitutions": types,
  }
}

///|
fn reference_template_type(children : Array[Json], span : Json) -> Json raise {
  let quasis = [ref_span(children[0])]
  let types = []
  for i in 1..<children.length() {
    guard children[i]
      is {
        "kind": String("TemplateLiteralTypeSpan"),
        "children": Array([value, literal]),
        ..
      } else {
      fail("invalid reference template substitution")
    }
    quasis.push(ref_span(literal))
    types.push(ref_type(value))
  }
  {
    "kind": "TemplateLiteralType",
    "span": span,
    "quasis": quasis,
    "substitutions": types,
  }
}

///|
fn native_import_type(
  tree : @ts.Tree,
  id : @ts.NodeId,
  span : Json,
  argument : @ts.NodeId,
  attributes : @ts.ImportAttributes,
  qualifier : @ts.NodeId?,
  arguments : @ts.IndexRange,
) -> Json raise {
  let types = []
  for i in 0..<arguments.length() {
    types.push(native_type(tree, tree.list_at(arguments, i)))
  }
  let attribute_data = if attributes
    is (Present(entries) | LegacyAssert(entries)) {
    let records : Array[Json] = []
    for i in 0..<entries.length() {
      let entry = tree.list_at(entries, i)
      guard tree.data(entry) is ImportTypeAttribute(key, value) else {
        fail("invalid native import type attribute")
      }
      records.push({
        "span": span_json(tree.span(entry)),
        "key": native_type(tree, key),
        "value": span_json(tree.span(value)),
      })
    }
    let token = if attributes is LegacyAssert(_) {
      "AssertKeyword"
    } else {
      "WithKeyword"
    }
    ({ "token": token, "entries": records } : Json)
  } else {
    Json::null()
  }
  {
    "kind": "ImportType",
    "span": span,
    "argument": native_type(tree, argument),
    "attributes": attribute_data,
    "qualifier": native_function_type(tree, qualifier),
    "arguments": if (tree.flags(id) & @ts.TYPE_ARGUMENTS_PRESENT) != 0U {
      Json::array(types)
    } else {
      Json::null()
    },
    "is_typeof": (tree.flags(id) & @ts.TYPEOF_IMPORT_TYPE) != 0U,
  }
}

///|
fn reference_import_type(
  node : Json,
  children : Array[Json],
  span : Json,
) -> Json raise {
  guard node is { "fields": Object(fields), .. } &&
    reference_function_child(fields, children, "argument") is Some(argument) else {
    fail("missing import type reference roles")
  }
  let qualifier = reference_function_child(fields, children, "qualifier")
  let attribute_data = if reference_function_child(
      fields, children, "attributes",
    )
    is Some(attributes) {
    guard attributes
      is {
        "fields": { "attributeToken": String(token), .. },
        "children": Array(entries),
        ..
      } else {
      fail("missing reference import attributes")
    }
    let records : Array[Json] = []
    for entry in entries {
      guard entry
        is {
          "kind": String("ImportAttribute"),
          "children": Array([key, value]),
          ..
        } else {
        fail("missing reference import attribute entry")
      }
      records.push({
        "span": ref_span(entry),
        "key": ref_type(key),
        "value": ref_span(value),
      })
    }
    ({ "token": token, "entries": records } : Json)
  } else {
    Json::null()
  }
  let arguments = if fields.get("typeArguments") is Some(Array(indices)) {
    Json::array(
      indices.map(index => {
        guard index is Number(i, ..) else {
          fail("invalid import type argument index")
        }
        ref_type(children[i.to_int()])
      }),
    )
  } else {
    Json::null()
  }
  {
    "kind": "ImportType",
    "span": span,
    "argument": ref_type(argument),
    "attributes": attribute_data,
    "qualifier": reference_function_type(qualifier),
    "arguments": arguments,
    "is_typeof": fields.get("isTypeOf") is Some(True),
  }
}
