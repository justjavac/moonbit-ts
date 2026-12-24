///|
fn native_signature_parameters(
  tree : @ts.Tree,
  items : @ts.IndexRange,
) -> Array[Json] raise {
  let parameters : Array[Json] = Array(capacity=items.length())
  for i in 0..<items.length() {
    parameters.push(native_function_parameter(tree, tree.list_at(items, i)))
  }
  parameters
}

///|
fn native_structural_type(
  tree : @ts.Tree,
  id : @ts.NodeId,
  span : Json,
  data : @ts.NodeData,
) -> Json raise {
  let flags = tree.flags(id)
  match data {
    TupleElement(label, element) =>
      {
        "kind": "tuple-element",
        "span": span,
        "name": native_function_type(tree, label),
        "type": native_type(tree, element),
        "optional": (flags & @ts.TUPLE_OPTIONAL) != 0U,
        "rest": (flags & @ts.TUPLE_REST) != 0U,
      }
    TypePredicate(target, annotation) =>
      {
        "kind": "TypePredicate",
        "span": span,
        "target": native_type(tree, target),
        "type": native_function_type(tree, annotation),
        "asserts": (flags & @ts.ASSERTS_PREDICATE) != 0U,
      }
    MappedType(
      parameter,
      name_type,
      value_type,
      members,
      readonly_modifier,
      optional,
    ) =>
      native_mapped_type(
        tree, span, parameter, name_type, value_type, members, readonly_modifier,
        optional,
      )
    PropertySignature(name, annotation, initializer) =>
      {
        "kind": "PropertySignature",
        "span": span,
        "name": native_type_member_name(tree, Some(name), flags),
        "type": native_function_type(tree, annotation),
        "initializer": if initializer is Some(value) {
          span_json(tree.span(value))
        } else {
          Json::null()
        },
        "optional": (flags & @ts.TYPE_MEMBER_OPTIONAL) != 0U,
        "readonly": (flags & @ts.TYPE_MEMBER_READONLY) != 0U,
      }
    TypeSignature(kind, name, types, parameters, result) => {
      let kind_name = match kind {
        FunctionType => "FunctionType"
        ConstructorType => "ConstructorType"
        MethodSignature => "MethodSignature"
        IndexSignature => "IndexSignature"
        CallSignature => "CallSignature"
        ConstructSignature => "ConstructSignature"
        GetSignature => "GetAccessor"
        SetSignature => "SetAccessor"
        _ => fail("unexpected signature kind")
      }
      {
        "kind": kind_name,
        "span": span,
        "name": native_type_member_name(tree, name, flags),
        "types": native_signature_parameters(tree, types),
        "params": native_signature_parameters(tree, parameters),
        "type": native_function_type(tree, result),
        "optional": kind == MethodSignature &&
        (flags & @ts.TYPE_MEMBER_OPTIONAL) != 0U,
        "readonly": (flags & @ts.TYPE_MEMBER_READONLY) != 0U,
        "abstract": kind == ConstructorType &&
        (flags & @ts.ABSTRACT_CONSTRUCTOR) != 0U,
      }
    }
    _ => fail("unexpected native structural type")
  }
}

///|
fn native_type_member_name(
  tree : @ts.Tree,
  name : @ts.NodeId?,
  flags : UInt32,
) -> Json raise {
  if name is Some(name) && (flags & @ts.TYPE_MEMBER_COMPUTED) != 0U {
    { "kind": "computed", "expression_span": span_json(tree.span(name)) }
  } else {
    native_function_type(tree, name)
  }
}

///|
fn reference_type_member_name(name : Json?) -> Json raise {
  if name
    is Some(
      {
        "kind": String("ComputedPropertyName"),
        "children": Array([expression]),
        ..
      },
    ) {
    { "kind": "computed", "expression_span": ref_span(expression) }
  } else {
    reference_function_type(name)
  }
}

///|
fn reference_structural_type(
  node : Json,
  kind : String,
  children : Array[Json],
  span : Json,
) -> Json raise {
  guard node is { "fields": Object(fields), .. } else {
    fail("missing reference structural fields")
  }
  let name = reference_function_child(fields, children, "name")
  let annotation = reference_function_type(
    reference_function_child(fields, children, "type"),
  )
  match kind {
    "NamedTupleMember" | "OptionalType" | "RestType" =>
      {
        "kind": "tuple-element",
        "span": span,
        "name": reference_function_type(name),
        "type": annotation,
        "optional": kind == "OptionalType" ||
        fields.get("questionToken") is Some(_),
        "rest": kind == "RestType" || fields.get("dotDotDotToken") is Some(_),
      }
    "TypePredicate" => {
      let asserts = fields.get("assertsModifier") is Some(_)
      {
        "kind": kind,
        "span": span,
        "target": ref_type(children[if asserts { 1 } else { 0 }]),
        "type": annotation,
        "asserts": asserts,
      }
    }
    "MappedType" => reference_mapped_type(fields, children, span)
    "PropertySignature" =>
      {
        "kind": kind,
        "span": span,
        "name": reference_type_member_name(name),
        "type": annotation,
        "initializer": if reference_function_child(
            fields, children, "initializer",
          )
          is Some(value) {
          ref_span(value)
        } else {
          Json::null()
        },
        "optional": fields.get("questionToken") is Some(_),
        "readonly": children.any(child => {
          child is { "kind": String("ReadonlyKeyword"), .. }
        }),
      }
    "FunctionType"
    | "ConstructorType"
    | "MethodSignature"
    | "IndexSignature"
    | "CallSignature"
    | "ConstructSignature"
    | "GetAccessor"
    | "SetAccessor" =>
      {
        "kind": kind,
        "span": span,
        "name": reference_type_member_name(name),
        "types": reference_function_parameters(
          fields, children, "typeParameters",
        ),
        "params": reference_function_parameters(fields, children, "parameters"),
        "type": annotation,
        "optional": fields.get("questionToken") is Some(_),
        "readonly": children.any(child => {
          child is { "kind": String("ReadonlyKeyword"), .. }
        }),
        "abstract": children.any(child => {
          child is { "kind": String("AbstractKeyword"), .. }
        }),
      }
    _ => fail("unexpected TypeScript reference type " + kind)
  }
}
