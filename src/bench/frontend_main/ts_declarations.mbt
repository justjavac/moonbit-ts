///|
/// Collect the declaration and effective export span from the native tree.
fn collect_native_type_declarations(
  tree : @ts.Tree,
  id : @ts.NodeId,
  output : Array[(@ts.NodeId, @ts.Span)],
) -> Unit raise {
  match tree.data(id) {
    TypeAliasDeclaration(_, _, _)
    | InterfaceDeclaration(_, _, _, _)
    | FunctionSignature(_, _, _, _)
    | FunctionDeclaration(_, _, _, _, _) => output.push((id, tree.span(id)))
    AmbientDeclaration(child)
    | ExportNamedDeclaration(Present(child), _, _, _)
    | ExportDefaultDeclaration(child) => {
      let declaration = if tree.data(child) is AmbientDeclaration(inner) {
        inner
      } else {
        child
      }
      if tree.kind(declaration)
        is (TypeAliasDeclaration
        | InterfaceDeclaration
        | FunctionSignature
        | FunctionDeclaration) {
        output.push((declaration, tree.span(id)))
      }
    }
    _ =>
      for i in 0..<tree.child_count(id) {
        collect_native_type_declarations(tree, tree.child_at(id, i), output)
      }
  }
}

///|
fn collect_reference_type_declarations(
  node : Json,
  output : Array[Json],
) -> Unit raise {
  guard node is { "kind": String(kind), "children": Array(children), .. } else {
    fail("missing TypeScript declaration node")
  }
  if kind
    is ("TypeAliasDeclaration" | "InterfaceDeclaration" | "FunctionDeclaration") {
    output.push(node)
  } else {
    for child in children {
      collect_reference_type_declarations(child, output)
    }
  }
}

///|
fn declaration_spans(
  tree : @ts.Tree,
  nodes : @ts.IndexRange,
) -> Array[Json] raise {
  let spans : Array[Json] = []
  for i in 0..<nodes.length() {
    spans.push(span_json(tree.span(tree.list_at(nodes, i))))
  }
  spans
}

///|
fn compare_type_declaration(
  tree : @ts.Tree,
  id : @ts.NodeId,
  span : @ts.Span,
  expected : Json,
  case_name : String,
  recovered : Bool,
) -> Json raise {
  guard expected
    is {
      "kind": String(kind),
      "children": Array(children),
      "fields": Object(fields),
      ..
    } &&
    fields.get("name") is Some(Number(name_index, ..)) else {
    fail("missing TypeScript declaration fields")
  }
  let (name, types) = match tree.data(id) {
    TypeAliasDeclaration(name, types, value) => {
      assert_eq(kind, "TypeAliasDeclaration", msg=case_name)
      if !recovered {
        guard fields.get("type") is Some(Number(index, ..)) else {
          fail("missing TypeScript alias right-hand side")
        }
        assert_eq(
          native_type(tree, value),
          ref_type(children[index.to_int()]),
          msg=case_name,
        )
      }
      (name, types)
    }
    InterfaceDeclaration(name, types, bases, body) => {
      assert_eq(kind, "InterfaceDeclaration", msg=case_name)
      let reference_bases : Array[Json] = []
      let reference_members : Array[Json] = []
      for child in children {
        if child
          is {
            "kind": String("HeritageClause"),
            "children": Array(entries),
            ..
          } {
          for entry in entries {
            reference_bases.push(ref_span(entry))
          }
        } else if child is { "kind": String(kind), .. } &&
          kind.has_suffix("Signature") {
          reference_members.push(ref_span(child))
        }
      }
      assert_eq(declaration_spans(tree, bases), reference_bases, msg=case_name)
      guard tree.data(body) is TypeLiteral(members) else {
        fail("missing native interface member list")
      }
      assert_eq(
        declaration_spans(tree, members),
        reference_members,
        msg=case_name,
      )
      (name, types)
    }
    FunctionSignature(Some(name), types, parameters, result)
    | FunctionDeclaration(Some(name), types, parameters, result, _) => {
      assert_eq(kind, "FunctionDeclaration", msg=case_name)
      assert_eq(
        fields.contains("body"),
        tree.kind(id) == FunctionDeclaration,
        msg=case_name,
      )
      let reference_params : Array[Json] = []
      if fields.get("parameters") is Some(Array(indexes)) {
        for index in indexes {
          guard index is Number(index, ..) else {
            fail("invalid parameter index")
          }
          reference_params.push(ref_span(children[index.to_int()]))
        }
      }
      assert_eq(
        declaration_spans(tree, parameters),
        reference_params,
        msg=case_name,
      )
      if !recovered && result is Some(annotation) {
        guard fields.get("type") is Some(Number(index, ..)) else {
          fail("missing TypeScript signature result")
        }
        assert_eq(
          native_type(tree, annotation),
          ref_type(children[index.to_int()]),
          msg=case_name,
        )
      }
      (name, types)
    }
    _ => fail("missing native declaration")
  }
  let reference_types : Array[Json] = []
  if fields.get("typeParameters") is Some(Array(indexes)) {
    for index in indexes {
      guard index is Number(index, ..) else {
        fail("invalid type parameter index")
      }
      reference_types.push(ref_span(children[index.to_int()]))
    }
  }
  assert_eq(declaration_spans(tree, types), reference_types, msg=case_name)
  assert_eq(tree.identifier_role(name), Binding, msg=case_name)
  assert_eq(
    span_json(tree.span(name)),
    ref_span(children[name_index.to_int()]),
    msg=case_name,
  )
  if !recovered {
    assert_eq(span_json(span), ref_span(expected), msg=case_name)
  }
  {
    "kind": kind,
    "span": span_json(span),
    "name": @utf8.decode(tree.raw_text(name)),
    "recovered": recovered,
  }
}

///|
async fn verify_type_declarations(fixture : String, reference : String) -> Unit {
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
    fail("invalid TypeScript declaration oracle")
  }
  assert_eq(input, fixture)
  assert_eq(cases.length(), records.length())
  let reports : Array[Json] = []
  let mut declarations = 0
  let mut diagnostics = 0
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
      fail("invalid declaration fixture")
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
    collect_native_type_declarations(tree, tree.root(), native)
    collect_reference_type_declarations(ast, reference)
    assert_eq(native.length(), reference.length(), msg=name)
    let matched : Array[Json] = []
    for j, item in native {
      let (id, span) = item
      matched.push(
        compare_type_declaration(
          tree,
          id,
          span,
          reference[j],
          name,
          parsed.has_errors(),
        ),
      )
    }
    declarations += matched.length()
    diagnostics += expected.length()
    reports.push({
      "case": name,
      "declarations": matched,
      "native_diagnostics": parsed.diagnostics(),
      "reference_diagnostics": expected,
    })
  }
  let report : Json = {
    "backend": "native",
    "typescript_reference": "6.0.3",
    "matched_declarations": declarations,
    "diagnostic_spans": diagnostics,
    "cases": reports,
  }
  println(report.stringify(indent=2))
}

///|
fn has_declaration_filename(item : Json) -> Bool {
  item is { "filename": String(filename), .. } &&
  (
    filename.has_suffix(".d.ts") ||
    filename.has_suffix(".d.mts") ||
    filename.has_suffix(".d.cts")
  )
}
