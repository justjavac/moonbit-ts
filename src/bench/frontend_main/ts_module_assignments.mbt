///|
fn collect_native_assignments(
  tree : @ts.Tree,
  id : @ts.NodeId,
  output : Array[(@ts.NodeId, @ts.Span)],
) -> Unit raise {
  match tree.data(id) {
    ExportNamedDeclaration(Present(child), _, _, _) if tree.kind(child) ==
      ImportEqualsDeclaration => output.push((child, tree.span(id)))
    ImportEqualsDeclaration(_, _)
    | ExportEqualsDeclaration(_)
    | ExportDefaultDeclaration(_) => output.push((id, tree.span(id)))
    _ =>
      for i in 0..<tree.child_count(id) {
        collect_native_assignments(tree, tree.child_at(id, i), output)
      }
  }
}

///|
fn collect_reference_assignments(
  node : Json,
  output : Array[Json],
) -> Unit raise {
  guard node is { "kind": String(kind), "children": Array(children), .. } else {
    fail("invalid TypeScript module assignment record")
  }
  if kind is ("ImportEqualsDeclaration" | "ExportAssignment") {
    output.push(node)
    return
  }
  for child in children {
    collect_reference_assignments(child, output)
  }
}

///|
fn compare_assignment_target(
  tree : @ts.Tree,
  id : @ts.NodeId,
  node : Json,
  name : String,
) -> Unit raise {
  compare_module_child(tree, id, node, name)
  match tree.data(id) {
    ExternalModuleReference(source) => {
      assert_true(
        node is { "kind": String("ExternalModuleReference"), .. },
        msg=name,
      )
      compare_module_child(
        tree,
        source,
        module_ref_child(node, "expression").unwrap(),
        name,
      )
    }
    QualifiedTypeName(left, right) => {
      assert_true(node is { "kind": String("QualifiedName"), .. }, msg=name)
      compare_assignment_target(
        tree,
        left,
        module_ref_child(node, "left").unwrap(),
        name,
      )
      compare_module_child(
        tree,
        right,
        module_ref_child(node, "right").unwrap(),
        name,
      )
    }
    Identifier(_) =>
      assert_true(node is { "kind": String("Identifier"), .. }, msg=name)
    _ => fail("unexpected import assignment target for " + name)
  }
}

///|
async fn verify_module_assignments(fixture : String, snapshot : String) -> Unit {
  guard @json.parse(@fs.read_file(fixture).text())
    is { "cases": Array(cases), .. } &&
    @json.parse(@fs.read_file(snapshot).text())
    is {
      "input": String(input),
      "reference": {
        "typescript": String("6.0.3"),
        "records": Array(records),
        ..
      },
      ..
    } else {
    fail("invalid module assignment oracle")
  }
  assert_eq(input, fixture)
  assert_eq(cases.length(), records.length())
  let summaries : Array[Json] = []
  let mut assignments = 0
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
        "ast": ast,
        "diagnostics": Array(issues),
        ..
      } else {
      fail("invalid module assignment fixture case")
    }
    assert_eq(name, expected_name)
    let source = @ts.SourceText(
      @utf8.encode(text),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let source_type : @ts.SourceType = if item
      is { "filename": String(filename), .. } &&
      filename.has_suffix(".cts") {
      CommonJs
    } else {
      Module
    }
    let parsed = @ts.parse(
      source,
      lang=TypeScript,
      source_type~,
      declaration_file=has_declaration_filename(item),
    )
    let tree = parsed.tree
    tree.validate()
    let valid = !parsed.has_errors()
    assert_eq(
      @json.to_json(valid),
      accepted,
      msg="\{name}: \{Repr(parsed.diagnostics())}",
    )
    assert_eq(parsed.diagnostics().length(), issues.length(), msg=name)
    for i, issue in parsed.diagnostics() {
      assert_eq(span_json(issue.span), ref_span(issues[i]), msg=name)
    }
    let candidates : Array[(@ts.NodeId, @ts.Span)] = []
    let reference : Array[Json] = []
    collect_native_assignments(tree, tree.root(), candidates)
    collect_reference_assignments(ast, reference)
    assert_eq(candidates.length(), reference.length(), msg=name)
    for i, (id, span) in candidates {
      let expected = reference[i]
      assert_eq(span_json(span), ref_span(expected), msg=name)
      match tree.data(id) {
        ImportEqualsDeclaration(binding, target) => {
          assert_true(
            expected is { "kind": String("ImportEqualsDeclaration"), .. },
            msg=name,
          )
          assert_eq(
            (tree.flags(id) & @ts.TYPE_ONLY_MODULE) != 0U,
            expected is { "fields": { "isTypeOnly": True, .. }, .. },
            msg=name,
          )
          compare_module_child(
            tree,
            binding,
            module_ref_child(expected, "name").unwrap(),
            name,
          )
          if valid {
            compare_assignment_target(
              tree,
              target,
              module_ref_child(expected, "moduleReference").unwrap(),
              name,
            )
          }
        }
        ExportEqualsDeclaration(value) | ExportDefaultDeclaration(value) => {
          assert_true(
            expected is { "kind": String("ExportAssignment"), .. },
            msg=name,
          )
          assert_eq(
            tree.kind(id) == ExportEqualsDeclaration,
            expected is { "fields": { "isExportEquals": True, .. }, .. },
            msg=name,
          )
          if valid {
            compare_module_child(
              tree,
              value,
              module_ref_child(expected, "expression").unwrap(),
              name,
            )
          }
        }
        _ => fail("unexpected native module assignment for " + name)
      }
    }
    assignments += candidates.length()
    diagnostics += issues.length()
    summaries.push({
      "case": name,
      "assignments": candidates.length(),
      "diagnostics": parsed.diagnostics(),
    })
  }
  let report : Json = {
    "backend": "native",
    "typescript_reference": "6.0.3",
    "assignments": assignments,
    "diagnostic_spans": diagnostics,
    "cases": summaries,
  }
  println(report.stringify(indent=2))
}
