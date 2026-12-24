///|
fn span_json(span : @ts.Span) -> Json {
  [span.start, span.end]
}

///|
fn type_reference_projection(
  span : Json,
  name : Json,
  arguments : Array[Json]?,
  kind~ : String = "reference",
) -> Json {
  match arguments {
    Some(arguments) =>
      { "kind": kind, "span": span, "name": name, "arguments": arguments }
    None => { "kind": kind, "span": span, "name": name }
  }
}

///|
fn native_type(tree : @ts.Tree, id : @ts.NodeId) -> Json raise {
  let span = span_json(tree.span(id))
  match tree.data(id) {
    KeywordType(keyword) =>
      {
        "kind": "keyword",
        "span": span,
        "text": @utf8.decode(keyword.spelling()),
      }
    Identifier(_) =>
      { "kind": "name", "span": span, "text": @utf8.decode(tree.raw_text(id)) }
    QualifiedTypeName(left, right) =>
      {
        "kind": "qualified",
        "span": span,
        "left": native_type(tree, left),
        "right": native_type(tree, right),
      }
    TypeReference(name, arguments) | TypeQuery(name, arguments) => {
      let kind = if tree.kind(id) == TypeQuery {
        "TypeQuery"
      } else {
        "reference"
      }
      let items = if (tree.flags(id) & @ts.TYPE_ARGUMENTS_PRESENT) != 0U {
        let items : Array[Json] = Array(capacity=arguments.length())
        for i in 0..<arguments.length() {
          items.push(native_type(tree, tree.list_at(arguments, i)))
        }
        Some(items)
      } else {
        None
      }
      type_reference_projection(span, native_type(tree, name), items, kind~)
    }
    LiteralType(child) | ParenthesizedType(child) | ArrayType(child) => {
      let kind = match tree.kind(id) {
        LiteralType => "LiteralType"
        ParenthesizedType => "ParenthesizedType"
        _ => "ArrayType"
      }
      { "kind": kind, "span": span, "children": [native_type(tree, child)] }
    }
    TypeOperator(child, operator) =>
      {
        "kind": "TypeOperator",
        "span": span,
        "operator": @utf8.decode(operator.spelling()),
        "children": [native_type(tree, child)],
      }
    IndexedAccessType(base, index) =>
      {
        "kind": "IndexedAccessType",
        "span": span,
        "children": [native_type(tree, base), native_type(tree, index)],
      }
    ConditionalType(check, constraint, consequent, alternate) =>
      {
        "kind": "ConditionalType",
        "span": span,
        "children": [
          native_type(tree, check),
          native_type(tree, constraint),
          native_type(tree, consequent),
          native_type(tree, alternate),
        ],
      }
    InferType(parameter) =>
      {
        "kind": "InferType",
        "span": span,
        "parameter": native_function_parameter(tree, parameter),
      }
    TemplateLiteralType(quasis, substitutions) =>
      native_template_type(tree, span, quasis, substitutions)
    ImportType(argument, attributes, qualifier, arguments) =>
      native_import_type(
        tree, id, span, argument, attributes, qualifier, arguments,
      )
    UnionType(items)
    | IntersectionType(items)
    | TupleType(items)
    | TypeLiteral(items) => {
      let kind = match tree.kind(id) {
        UnionType => "UnionType"
        IntersectionType => "IntersectionType"
        TupleType => "TupleType"
        _ => "TypeLiteral"
      }
      let children : Array[Json] = Array(capacity=items.length())
      for i in 0..<items.length() {
        children.push(native_type(tree, tree.list_at(items, i)))
      }
      { "kind": kind, "span": span, "children": children }
    }
    NumericLiteral(_)
    | BigIntLiteral(_)
    | StringLiteral(_)
    | BooleanLiteral(_) => {
      let kind = match tree.data(id) {
        NumericLiteral(_) => "NumericLiteral"
        BigIntLiteral(_) => "BigIntLiteral"
        StringLiteral(_) => "StringLiteral"
        BooleanLiteral(true) => "TrueKeyword"
        _ => "FalseKeyword"
      }
      { "kind": kind, "span": span, "text": @utf8.decode(tree.raw_text(id)) }
    }
    UnaryExpression(child, Negate) =>
      {
        "kind": "PrefixUnaryExpression",
        "span": span,
        "operator": "MinusToken",
        "children": [native_type(tree, child)],
      }
    ArrayPattern(_) => { "kind": "ArrayBindingPattern", "span": span }
    ObjectPattern(_) => { "kind": "ObjectBindingPattern", "span": span }
    data => native_structural_type(tree, id, span, data)
  }
}

///|
fn ref_span(node : Json) -> Json raise {
  guard node is { "start": start, "end": end, .. } else {
    fail("missing reference span")
  }
  [start, end]
}

///|
fn ref_type(node : Json) -> Json raise {
  let span = ref_span(node)
  guard node is { "kind": String(kind), "children": Array(children), .. } else {
    fail("missing reference type data")
  }
  match kind {
    "Identifier" => {
      guard node is { "raw": String(raw), .. } else {
        fail("missing identifier spelling")
      }
      { "kind": "name", "span": span, "text": raw }
    }
    "QualifiedName" => {
      assert_eq(children.length(), 2)
      {
        "kind": "qualified",
        "span": span,
        "left": ref_type(children[0]),
        "right": ref_type(children[1]),
      }
    }
    "TypeReference" | "TypeQuery" => {
      let arguments = if node
        is { "fields": { "typeArguments": Array(indices), .. }, .. } {
        Some(
          indices.map(index => {
            guard index is Number(index, ..) else {
              fail("missing type argument child index")
            }
            ref_type(children[index.to_int()])
          }),
        )
      } else {
        None
      }
      type_reference_projection(
        span,
        ref_type(children[0]),
        arguments,
        kind=if kind == "TypeReference" { "reference" } else { kind },
      )
    }
    "LiteralType" if children is [{ "kind": String("NullKeyword"), .. }] =>
      { "kind": "keyword", "span": span, "text": "null" }
    "LiteralType" if children
      is [{ "kind": String("NoSubstitutionTemplateLiteral"), .. }] =>
      {
        "kind": "TemplateLiteralType",
        "span": span,
        "quasis": [ref_span(children[0])],
        "substitutions": [],
      }
    "TemplateLiteralType" => reference_template_type(children, span)
    "ImportType" => reference_import_type(node, children, span)
    "LiteralType"
    | "ParenthesizedType"
    | "ArrayType"
    | "UnionType"
    | "IntersectionType"
    | "IndexedAccessType"
    | "ConditionalType"
    | "TupleType"
    | "TypeLiteral" =>
      { "kind": kind, "span": span, "children": children.map(ref_type) }
    "InferType" => {
      assert_eq(children.length(), 1)
      {
        "kind": kind,
        "span": span,
        "parameter": reference_function_parameter(children[0]),
      }
    }
    "TypeOperator" | "PrefixUnaryExpression" => {
      guard node is { "fields": { "operator": String(operator), .. }, .. } else {
        fail("missing type operator")
      }
      let operator = if kind == "TypeOperator" {
        assert_true(operator.has_suffix("Keyword"))
        operator[:operator.length() - 7].to_owned().to_lower()
      } else {
        operator
      }
      {
        "kind": kind,
        "span": span,
        "operator": operator,
        "children": children.map(ref_type),
      }
    }
    "NumericLiteral" | "BigIntLiteral" | "StringLiteral" => {
      guard node is { "raw": String(raw), .. } else {
        fail("missing literal spelling")
      }
      { "kind": kind, "span": span, "text": raw }
    }
    "TrueKeyword" | "FalseKeyword" =>
      {
        "kind": kind,
        "span": span,
        "text": if kind == "TrueKeyword" {
          "true"
        } else {
          "false"
        },
      }
    "ThisType" => { "kind": "keyword", "span": span, "text": "this" }
    kind if kind.has_suffix("Keyword") =>
      {
        "kind": "keyword",
        "span": span,
        "text": kind[:kind.length() - 7].to_owned().to_lower(),
      }
    "ArrayBindingPattern" | "ObjectBindingPattern" =>
      { "kind": kind, "span": span }
    _ => reference_structural_type(node, kind, children, span)
  }
}

///|
fn collect_native_annotations(
  tree : @ts.Tree,
  id : @ts.NodeId,
  records : Array[(@ts.NodeId, @ts.NodeId, @ts.NodeId, @ts.NodeId?)],
) -> Unit raise @ts.AstError {
  if tree.data(id) is TypedVariableDeclarator(binding, annotation, initializer) {
    records.push((id, binding, annotation, initializer))
  }
  for i in 0..<tree.child_count(id) {
    collect_native_annotations(tree, tree.child_at(id, i), records)
  }
}

///|
fn collect_reference_annotations(
  node : Json,
  records : Array[(Json, Json, Json, Json?)],
) -> Unit raise {
  guard node
    is {
      "kind": String(kind),
      "fields": Object(fields),
      "children": Array(children),
      ..
    } else {
    fail("missing reference node")
  }
  if kind == "VariableDeclaration" &&
    fields.get("type") is Some(Number(annotation, ..)) {
    guard fields.get("name") is Some(Number(binding, ..)) else {
      fail("missing typed binding")
    }
    let initializer = match fields.get("initializer") {
      Some(Number(initializer, ..)) => Some(children[initializer.to_int()])
      _ => None
    }
    records.push(
      (
        node,
        children[binding.to_int()],
        children[annotation.to_int()],
        initializer,
      ),
    )
  }
  for child in children {
    collect_reference_annotations(child, records)
  }
}

///|
async fn verify_type_annotations(
  fixture : String,
  reference : String,
  names : ArrayView[String],
) -> Unit {
  guard @json.parse(@fs.read_file(fixture).text())
    is { "cases": Array(cases), .. } &&
    @json.parse(@fs.read_file(reference).text())
    is {
      "input": String(input),
      "reference": {
        "typescript": String("6.0.3"),
        "records": Array(expected),
        ..
      },
      ..
    } else {
    fail("invalid TypeScript annotation oracle")
  }
  assert_eq(input, fixture)
  assert_eq(cases.length(), expected.length())
  let reports : Array[Json] = []
  let mut compared = 0
  let mut function_count = 0
  for i, item in cases {
    guard item
      is {
        "name": String(name),
        "source": String(text),
        "accepted": accepted,
        ..
      } &&
      expected[i]
      is {
        "name": String(expected_name),
        "diagnostics": Array(expected_diagnostics),
        "ast": ast,
        ..
      } else {
      fail("invalid annotation case")
    }
    assert_eq(name, expected_name)
    if !names.is_empty() && !names.any(selected => selected == name) {
      continue
    }
    let compare_from = if item is { "compare_from": Number(first, ..), .. } {
      first.to_int()
    } else {
      0
    }
    let source = @ts.SourceText(
      @utf8.encode(text),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let parsed = @ts.parse(source, lang=TypeScript)
    let tree = parsed.tree
    tree.validate()
    assert_eq(@json.to_json(!parsed.has_errors()), accepted, msg=name)
    assert_eq(expected_diagnostics.is_empty(), !parsed.has_errors(), msg=name)
    assert_false(parsed.diagnostics().any(item => item.code == InvalidAst))
    assert_eq(
      parsed.diagnostics().length(),
      expected_diagnostics.length(),
      msg=name,
    )
    for diagnostic_index, diagnostic in parsed.diagnostics() {
      assert_eq(
        span_json(diagnostic.span),
        ref_span(expected_diagnostics[diagnostic_index]),
        msg=name,
      )
    }
    let matched_functions : Array[Json] = []
    if item is { "compare_functions": True, .. } {
      let reference_functions : Array[Json] = []
      collect_native_functions(tree, tree.root(), matched_functions)
      collect_reference_functions(ast, reference_functions)
      assert_true(!matched_functions.is_empty(), msg=name)
      assert_eq(matched_functions, reference_functions, msg=name)
      function_count += matched_functions.length()
    }
    let native : Array[(@ts.NodeId, @ts.NodeId, @ts.NodeId, @ts.NodeId?)] = []
    collect_native_annotations(tree, tree.root(), native)
    let snapshots : Array[(Json, Json, Json, Json?)] = []
    collect_reference_annotations(ast, snapshots)
    assert_eq(native.length(), snapshots.length(), msg=name)
    let matched : Array[Json] = []
    for index in compare_from..<native.length() {
      let (declaration, binding, annotation, initializer) = native[index]
      let (expected_decl, expected_binding, expected_type, expected_initializer) = snapshots[index]
      assert_eq(
        span_json(tree.span(declaration)),
        ref_span(expected_decl),
        msg=name,
      )
      assert_eq(
        span_json(tree.span(binding)),
        ref_span(expected_binding),
        msg=name,
      )
      let projection = native_type(tree, annotation)
      assert_eq(projection, ref_type(expected_type), msg=name)
      let actual_value = if initializer is Some(id) {
        Some(span_json(tree.span(id)))
      } else {
        None
      }
      let expected_value = if expected_initializer is Some(node) {
        Some(ref_span(node))
      } else {
        None
      }
      assert_eq(actual_value, expected_value, msg=name)
      matched.push(projection)
      compared += 1
    }
    reports.push({
      "name": name,
      "native_diagnostics": parsed.diagnostics(),
      "reference_diagnostics": expected_diagnostics,
      "matched_annotations": matched,
      "matched_functions": matched_functions,
    })
  }
  if !names.is_empty() {
    assert_eq(
      reports.length(),
      names.length(),
      msg="missing or duplicate case filter",
    )
  }
  let report : Json = {
    "backend": "native",
    "typescript_reference": "6.0.3",
    "cases": reports,
    "matched_annotations": compared,
    "matched_functions": function_count,
  }
  println(report.stringify(indent=2))
}
