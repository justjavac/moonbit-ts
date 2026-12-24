///|
/// Keep the effective start of wrapped declarations in the reference projection.
fn collect_native_classes(
  tree : @ts.Tree,
  id : @ts.NodeId,
  outer_start : Int32?,
  output : Array[(@ts.NodeId, @ts.Span)],
) -> Unit raise {
  let span = tree.span(id)
  match tree.data(id) {
    AmbientDeclaration(child)
    | ExportNamedDeclaration(Present(child), _, _, _)
    | ExportDefaultDeclaration(child) =>
      collect_native_classes(
        tree,
        child,
        Some(outer_start.unwrap_or(span.start)),
        output,
      )
    ClassDeclaration(_, _, _)
    | ClassExpression(_, _, _)
    | TypedClassDeclaration(_, _, _, _, _)
    | TypedClassExpression(_, _, _, _, _) => {
      output.push(
        (id, { start: outer_start.unwrap_or(span.start), end: span.end, }),
      )
      for i in 0..<tree.child_count(id) {
        collect_native_classes(tree, tree.child_at(id, i), None, output)
      }
    }
    _ =>
      for i in 0..<tree.child_count(id) {
        collect_native_classes(tree, tree.child_at(id, i), None, output)
      }
  }
}

///|
fn collect_reference_classes(node : Json, output : Array[Json]) -> Unit raise {
  guard node is { "kind": String(kind), "children": Array(children), .. } else {
    fail("missing TypeScript class node")
  }
  if kind is ("ClassDeclaration" | "ClassExpression") {
    output.push(node)
  }
  for child in children {
    collect_reference_classes(child, output)
  }
}

///|
fn class_member_type(
  tree : @ts.Tree,
  id : @ts.NodeId,
  expected : Json,
  case_name : String,
) -> Unit raise {
  guard expected
    is {
      "kind": String(kind),
      "fields": Object(fields),
      "children": Array(children),
      ..
    } else {
    fail("invalid reference class member")
  }
  assert_eq(span_json(tree.span(id)), ref_span(expected), msg=case_name)
  let (name, annotation) = match tree.data(id) {
    TypedPropertyDefinition(name, annotation, _, _, _) => {
      assert_eq(kind, "PropertyDeclaration", msg=case_name)
      (Some(name), annotation)
    }
    PropertyDefinition(name, _, _, _) => {
      assert_eq(kind, "PropertyDeclaration", msg=case_name)
      (Some(name), None)
    }
    TypeSignature(IndexSignature, _, _, _, annotation) => {
      assert_eq(kind, "IndexSignature", msg=case_name)
      (None, annotation)
    }
    MethodDefinition(name, callable, form, _, _)
    | TypedMethodDefinition(name, callable, form, _, _) => {
      assert_eq(
        kind,
        match form {
          Method => "MethodDeclaration"
          Constructor => "Constructor"
          Get => "GetAccessor"
          Set => "SetAccessor"
        },
        msg=case_name,
      )
      let (parameters, annotation, has_body) = match tree.data(callable) {
        FunctionExpression(None, _, parameters, annotation, _) =>
          (parameters, annotation, true)
        FunctionSignature(None, _, parameters, annotation) =>
          (parameters, annotation, false)
        _ => fail("invalid native method")
      }
      assert_eq(fields.contains("body"), has_body, msg=case_name)
      assert_eq(
        declaration_spans(tree, parameters),
        class_reference_spans(fields, children, "parameters"),
        msg=case_name,
      )
      (if form == Constructor { None } else { Some(name) }, annotation)
    }
    _ => fail("invalid native class member")
  }
  assert_eq(name is Some(_), fields.contains("name"), msg=case_name)
  if name is Some(name) && fields.get("name") is Some(Number(index, ..)) {
    let target = children[index.to_int()]
    if !(target is { "kind": String("ComputedPropertyName"), .. }) {
      assert_eq(span_json(tree.span(name)), ref_span(target), msg=case_name)
    }
  }
  assert_eq(annotation is Some(_), fields.contains("type"), msg=case_name)
  if annotation is Some(annotation) &&
    fields.get("type") is Some(Number(index, ..)) {
    assert_eq(
      span_json(tree.span(annotation)),
      ref_span(children[index.to_int()]),
      msg=case_name,
    )
  }
}

///|
fn class_reference_spans(
  fields : Map[String, Json],
  children : Array[Json],
  role : String,
) -> Array[Json] raise {
  let spans : Array[Json] = []
  if fields.get(role) is Some(Array(indexes)) {
    for index in indexes {
      guard index is Number(index, ..) else {
        fail("invalid reference class field")
      }
      spans.push(ref_span(children[index.to_int()]))
    }
  }
  spans
}

///|
fn compare_class_types(
  tree : @ts.Tree,
  id : @ts.NodeId,
  span : @ts.Span,
  expected : Json,
  case_name : String,
  recovered : Bool,
) -> Int32 raise {
  guard expected
    is {
      "kind": String(kind),
      "fields": Object(fields),
      "children": Array(children),
      ..
    } else {
    fail("invalid reference class")
  }
  let empty = @ts.IndexRange::checked(0, 0, 0).unwrap()
  let (name, types, heritage, interfaces, body) = match tree.data(id) {
    ClassDeclaration(name, heritage, body)
    | ClassExpression(name, heritage, body) =>
      (name, empty, heritage, empty, body)
    TypedClassDeclaration(name, types, heritage, interfaces, body)
    | TypedClassExpression(name, types, heritage, interfaces, body) =>
      (name, types, heritage, interfaces, body)
    _ => fail("invalid native class")
  }
  assert_eq(
    tree.kind(id) is (ClassDeclaration | TypedClassDeclaration),
    kind == "ClassDeclaration",
    msg=case_name,
  )
  assert_eq(name is Some(_), fields.contains("name"), msg=case_name)
  if name is Some(name) && fields.get("name") is Some(Number(index, ..)) {
    assert_eq(
      span_json(tree.span(name)),
      ref_span(children[index.to_int()]),
      msg=case_name,
    )
  }
  assert_eq(
    declaration_spans(tree, types),
    class_reference_spans(fields, children, "typeParameters"),
    msg=case_name,
  )
  let native_heritage : Array[Json] = []
  if heritage is Some(heritage) {
    native_heritage.push(span_json(tree.span(heritage)))
  }
  native_heritage.append(declaration_spans(tree, interfaces))
  let reference_heritage : Array[Json] = []
  for child in children {
    if child
      is { "kind": String("HeritageClause"), "children": Array(entries), .. } {
      for entry in entries {
        reference_heritage.push(ref_span(entry))
      }
    }
  }
  assert_eq(native_heritage, reference_heritage, msg=case_name)
  guard tree.data(body) is ClassBody(entries) &&
    fields.get("members") is Some(Array(indexes)) else {
    fail("missing class member list")
  }
  assert_eq(entries.length(), indexes.length(), msg=case_name)
  if !recovered {
    assert_eq(span_json(span), ref_span(expected), msg=case_name)
    for i, index in indexes {
      guard index is Number(index, ..) else {
        fail("invalid class member index")
      }
      class_member_type(
        tree,
        tree.list_at(entries, i),
        children[index.to_int()],
        case_name,
      )
    }
  }
  entries.length()
}

///|
async fn verify_class_types(fixture : String, reference : String) -> Unit {
  guard @json.parse(@fs.read_file(fixture).text())
    is { "cases": Array(cases), .. } &&
    @json.parse(@fs.read_file(reference).text())
    is {
      "input": String(input),
      "reference": {
        "typescript": String("6.0.3"),
        "records": Array(records),
        ..
      },
      ..
    } else {
    fail("invalid TypeScript class oracle")
  }
  assert_eq(input, fixture)
  assert_eq(cases.length(), records.length())
  let reports : Array[Json] = []
  let mut class_count = 0
  let mut member_count = 0
  let mut diagnostic_count = 0
  for i, item in cases {
    guard item
      is {
        "name": String(name),
        "source": String(text),
        "accepted": accepted,
        ..
      } &&
      records[i]
      is {
        "name": String(expected_name),
        "diagnostics": Array(expected),
        "ast": ast,
        ..
      } else {
      fail("invalid class fixture")
    }
    assert_eq(name, expected_name)
    let source = @ts.SourceText(
      @utf8.encode(text),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let parsed = @ts.parse(
      source,
      lang=TypeScript,
      declaration_file=has_declaration_filename(item),
    )
    let tree = parsed.tree
    tree.validate()
    assert_eq(@json.to_json(!parsed.has_errors()), accepted, msg=name)
    assert_eq(parsed.diagnostics().length(), expected.length(), msg=name)
    for j, issue in parsed.diagnostics() {
      assert_false(issue.code == InvalidAst, msg=name)
      assert_eq(span_json(issue.span), ref_span(expected[j]), msg=name)
    }
    let native : Array[(@ts.NodeId, @ts.Span)] = []
    let reference : Array[Json] = []
    collect_native_classes(tree, tree.root(), None, native)
    collect_reference_classes(ast, reference)
    assert_eq(native.length(), reference.length(), msg=name)
    let mut members = 0
    for j, item in native {
      let (id, span) = item
      members += compare_class_types(
        tree,
        id,
        span,
        reference[j],
        name,
        parsed.has_errors(),
      )
    }
    class_count += native.length()
    member_count += members
    diagnostic_count += expected.length()
    reports.push({
      "case": name,
      "classes": native.length(),
      "members": members,
      "diagnostics": parsed.diagnostics(),
    })
  }
  let report : Json = {
    "backend": "native",
    "typescript_reference": "6.0.3",
    "classes": class_count,
    "members": member_count,
    "diagnostic_spans": diagnostic_count,
    "cases": reports,
  }
  println(report.stringify(indent=2))
}
