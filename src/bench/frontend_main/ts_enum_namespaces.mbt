///|
fn collect_native_enum_namespace(
  tree : @ts.Tree,
  id : @ts.NodeId,
  modifier_start : Int32?,
  output : Array[(@ts.NodeId, @ts.Span)],
) -> Unit raise {
  let span = tree.span(id)
  match tree.data(id) {
    AmbientDeclaration(child)
    | ExportNamedDeclaration(Present(child), _, _, _) =>
      collect_native_enum_namespace(
        tree,
        child,
        Some(modifier_start.unwrap_or(span.start)),
        output,
      )
    data => {
      if data
        is (EnumDeclaration(_, _)
        | EnumMember(_, _)
        | NamespaceDeclaration(_, _, _)
        | NamespaceBody(_)) {
        output.push(
          (id, { start: modifier_start.unwrap_or(span.start), end: span.end, }),
        )
      }
      for i in 0..<tree.child_count(id) {
        collect_native_enum_namespace(tree, tree.child_at(id, i), None, output)
      }
    }
  }
}

///|
fn collect_reference_enum_namespace(
  node : Json,
  output : Array[Json],
) -> Unit raise {
  guard node is { "kind": String(kind), "children": Array(children), .. } else {
    fail("invalid enum or namespace reference node")
  }
  if kind
    is ("EnumDeclaration" | "EnumMember" | "ModuleDeclaration" | "ModuleBlock") {
    output.push(node)
  }
  for child in children {
    collect_reference_enum_namespace(child, output)
  }
}

///|
fn enum_namespace_field(node : Json, field : String) -> Json? raise {
  guard node is { "fields": Object(fields), "children": Array(children), .. } else {
    fail("invalid enum or namespace reference fields")
  }
  match fields.get(field) {
    Some(Number(index, ..)) => Some(children[index.to_int()])
    _ => None
  }
}

///|
fn compare_enum_namespace_node(
  tree : @ts.Tree,
  id : @ts.NodeId,
  span : @ts.Span,
  reference : Json,
  case_name : String,
) -> Unit raise {
  assert_eq(span_json(span), ref_span(reference), msg=case_name)
  guard reference is { "kind": String(kind), "children": Array(children), .. } else {
    fail("invalid enum or namespace reference node")
  }
  let (name, value, field) = match tree.data(id) {
    EnumDeclaration(name, items) => {
      assert_eq(kind, "EnumDeclaration", msg=case_name)
      guard reference is { "fields": { "members": Array(members), .. }, .. } else {
        fail("missing enum member list")
      }
      assert_eq(items.length(), members.length(), msg=case_name)
      assert_eq(
        (tree.flags(id) & @ast.CONST_ENUM) != 0U,
        children
        .iter()
        .any(child => child is { "kind": String("ConstKeyword"), .. }),
        msg=case_name,
      )
      (name, None, "body")
    }
    EnumMember(key, initializer) => {
      assert_eq(kind, "EnumMember", msg=case_name)
      (key, initializer, "initializer")
    }
    NamespaceDeclaration(_, name, body) => {
      assert_eq(kind, "ModuleDeclaration", msg=case_name)
      (name, body, "body")
    }
    NamespaceBody(items) => {
      assert_eq(kind, "ModuleBlock", msg=case_name)
      assert_eq(items.length(), children.length(), msg=case_name)
      for i, child in children {
        assert_eq(
          span_json(tree.span(tree.list_at(items, i))),
          ref_span(child),
          msg=case_name,
        )
      }
      return
    }
    _ => fail("unexpected native enum or namespace node")
  }
  let expected_name = enum_namespace_field(reference, "name").unwrap()
  let computed = expected_name is { "kind": String("ComputedPropertyName"), .. }
  if kind == "EnumMember" {
    assert_eq(
      computed,
      (tree.flags(id) & @ast.COMPUTED_ENUM_MEMBER) != 0U,
      msg=case_name,
    )
  }
  let expected_name = if computed {
    enum_namespace_field(expected_name, "expression").unwrap()
  } else {
    expected_name
  }
  assert_eq(span_json(tree.span(name)), ref_span(expected_name), msg=case_name)
  match (value, enum_namespace_field(reference, field)) {
    (None, None) => ()
    (Some(value), Some(expected)) =>
      assert_eq(span_json(tree.span(value)), ref_span(expected), msg=case_name)
    _ => fail("mismatched child for \{case_name}")
  }
}

///|
async fn verify_enum_namespaces(fixture : String, path : String) -> Unit {
  guard @json.parse(@fs.read_file(fixture).text())
    is { "cases": Array(cases), .. } &&
    @json.parse(@fs.read_file(path).text())
    is {
      "input": String(input),
      "reference": {
        "typescript": String("6.0.3"),
        "records": Array(records),
        ..
      },
      ..
    } else {
    fail("invalid enum or namespace oracle")
  }
  assert_eq(fixture, input)
  assert_eq(cases.length(), records.length())
  let reports : Array[Json] = []
  let mut count = 0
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
        "name": String(reference_name),
        "ast": ast,
        "diagnostics": Array(expected),
        ..
      } else {
      fail("invalid enum or namespace fixture")
    }
    assert_eq(name, reference_name)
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
    assert_eq(
      @json.to_json(!parsed.has_errors()),
      accepted,
      msg="\{name}: \{Repr(parsed.diagnostics())}",
    )
    assert_eq(parsed.diagnostics().length(), expected.length(), msg=name)
    for j, issue in parsed.diagnostics() {
      assert_false(issue.code == InvalidAst, msg=name)
      assert_eq(span_json(issue.span), ref_span(expected[j]), msg=name)
    }
    let native : Array[(@ts.NodeId, @ts.Span)] = []
    let reference : Array[Json] = []
    collect_native_enum_namespace(tree, tree.root(), None, native)
    collect_reference_enum_namespace(ast, reference)
    assert_eq(native.length(), reference.length(), msg=name)
    for j, (id, span) in native {
      compare_enum_namespace_node(tree, id, span, reference[j], name)
    }
    count += native.length()
    reports.push({
      "case": name,
      "matched_nodes": native.length(),
      "diagnostics": parsed.diagnostics(),
    })
  }
  let report : Json = {
    "backend": "native",
    "typescript_reference": "6.0.3",
    "matched_nodes": count,
    "cases": reports,
  }
  println(report.stringify(indent=2))
}
