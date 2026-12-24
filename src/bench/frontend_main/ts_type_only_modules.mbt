///|
fn module_ref_child(node : Json, field : String) -> Json? raise {
  guard node is { "fields": Object(fields), "children": Array(children), .. } else {
    fail("invalid TypeScript module syntax record")
  }
  match fields.get(field) {
    Some(Number(index, ..)) => Some(children[index.to_int()])
    _ => None
  }
}

///|
fn compare_module_child(
  tree : @ts.Tree,
  id : @ts.NodeId,
  reference : Json,
  name : String,
) -> Unit raise {
  assert_eq(span_json(tree.span(id)), ref_span(reference), msg=name)
  if reference is { "raw": String(raw), .. } {
    assert_eq(tree.raw_text(id), @utf8.encode(raw), msg=name)
  }
}

///|
fn compare_module_specifier(
  tree : @ts.Tree,
  id : @ts.NodeId,
  expected : Json,
  valid : Bool,
  name : String,
) -> Unit raise {
  match tree.data(id) {
    ImportDefaultSpecifier(binding) =>
      compare_module_child(tree, binding, expected, name)
    ImportNamespaceSpecifier(binding) => {
      assert_eq(span_json(tree.span(id)), ref_span(expected), msg=name)
      compare_module_child(
        tree,
        binding,
        module_ref_child(expected, "name").unwrap(),
        name,
      )
    }
    ImportSpecifier(origin, binding) | ExportSpecifier(origin, binding) => {
      assert_eq(
        (tree.flags(id) & @ts.TYPE_ONLY_MODULE) != 0U,
        expected is { "fields": { "isTypeOnly": True, .. }, .. },
        msg=name,
      )
      if valid {
        assert_eq(span_json(tree.span(id)), ref_span(expected), msg=name)
        let target = module_ref_child(expected, "name").unwrap()
        compare_module_child(
          tree,
          origin,
          module_ref_child(expected, "propertyName").unwrap_or(target),
          name,
        )
        compare_module_child(tree, binding, target, name)
      }
    }
    _ => fail("invalid module specifier for " + name)
  }
}

///|
fn compare_module_declaration(
  tree : @ts.Tree,
  id : @ts.NodeId,
  expected : Json,
  valid : Bool,
  name : String,
) -> Int32 raise {
  let expected_items : Array[Json] = []
  let (items, source, attributes, explicit_type) = match tree.data(id) {
    ImportDeclaration(items, source, attributes) => {
      let clause = module_ref_child(expected, "importClause")
      if clause is Some(clause) {
        if module_ref_child(clause, "name") is Some(binding) {
          expected_items.push(binding)
        }
        match module_ref_child(clause, "namedBindings") {
          Some(
            { "kind": String("NamedImports"), "children": Array(elements), .. },
          ) => expected_items.append(elements)
          Some(binding) => expected_items.push(binding)
          None => ()
        }
      }
      (
        items,
        @ts.NodeSlot::Present(source),
        attributes,
        clause is Some({ "fields": { "isTypeOnly": True, .. }, .. }),
      )
    }
    ExportNamedDeclaration(Absent, items, source, attributes) => {
      guard module_ref_child(expected, "exportClause")
        is Some(
          { "kind": String("NamedExports"), "children": Array(elements), .. },
        ) else {
        fail("expected a named export list for " + name)
      }
      expected_items.append(elements)
      (
        items,
        source,
        attributes,
        expected is { "fields": { "isTypeOnly": True, .. }, .. },
      )
    }
    ExportAllDeclaration(exported, source, attributes) => {
      match (exported, module_ref_child(expected, "exportClause")) {
        (Absent, None) => ()
        (Present(binding), Some(clause)) =>
          compare_module_child(
            tree,
            binding,
            module_ref_child(clause, "name").unwrap(),
            name,
          )
        _ => fail("mismatched namespace export for " + name)
      }
      (
        @ts.IndexRange::checked(0, 0, 0).unwrap(),
        Present(source),
        attributes,
        expected is { "fields": { "isTypeOnly": True, .. }, .. },
      )
    }
    _ => fail("invalid module declaration for " + name)
  }
  assert_eq(
    (tree.flags(id) & @ts.TYPE_ONLY_MODULE) != 0U,
    explicit_type,
    msg=name,
  )
  assert_eq(span_json(tree.span(id)), ref_span(expected), msg=name)
  assert_eq(items.length(), expected_items.length(), msg=name)
  for i, item in expected_items {
    compare_module_specifier(tree, tree.list_at(items, i), item, valid, name)
  }
  match (source, module_ref_child(expected, "moduleSpecifier")) {
    (Absent, None) => ()
    (Present(id), Some(expected)) =>
      compare_module_child(tree, id, expected, name)
    _ => fail("mismatched module source for " + name)
  }
  match (attributes, module_ref_child(expected, "attributes")) {
    (Absent, None) => ()
    (Present(entries), Some({ "children": Array(expected), .. })) => {
      assert_eq(entries.length(), expected.length(), msg=name)
      for i, expected in expected {
        let attribute = tree.list_at(entries, i)
        assert_eq(span_json(tree.span(attribute)), ref_span(expected), msg=name)
        guard tree.data(attribute) is ImportAttribute(key, value) else {
          fail("missing module attribute")
        }
        compare_module_child(
          tree,
          key,
          module_ref_child(expected, "name").unwrap(),
          name,
        )
        compare_module_child(
          tree,
          value,
          module_ref_child(expected, "value").unwrap(),
          name,
        )
      }
    }
    _ => fail("mismatched module attributes for " + name)
  }
  items.length()
}

///|
async fn verify_type_only_modules(fixture : String, snapshot : String) -> Unit {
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
    fail("invalid type-only module oracle")
  }
  assert_eq(input, fixture)
  assert_eq(cases.length(), records.length())
  let summaries : Array[Json] = []
  let mut declarations = 0
  let mut specifiers = 0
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
        "ast": { "children": Array(nodes), .. },
        "diagnostics": Array(issues),
        ..
      } else {
      fail("invalid module fixture case")
    }
    assert_eq(name, expected_name)
    let source = @ts.SourceText(
      @utf8.encode(text),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let parsed = @ts.parse(source, lang=TypeScript)
    let tree = parsed.tree
    tree.validate()
    assert_eq(
      @json.to_json(!parsed.has_errors()),
      accepted,
      msg="\{name}: \{Repr(parsed.diagnostics())}",
    )
    assert_eq(parsed.diagnostics().length(), issues.length(), msg=name)
    for i, issue in parsed.diagnostics() {
      assert_eq(span_json(issue.span), ref_span(issues[i]), msg=name)
    }
    diagnostics += issues.length()
    let expected = nodes.filter(node => {
      node is { "kind": String("ImportDeclaration" | "ExportDeclaration"), .. }
    })
    let mut count = 0
    let mut names = 0
    for i in 0..<tree.child_count(tree.root()) {
      let id = tree.child_at(tree.root(), i)
      if tree.data(id)
        is (ImportDeclaration(_, _, _)
        | ExportNamedDeclaration(Absent, _, _, _)
        | ExportAllDeclaration(_, _, _)) {
        names += compare_module_declaration(
          tree,
          id,
          expected[count],
          !parsed.has_errors(),
          name,
        )
        count += 1
      }
    }
    assert_eq(count, expected.length(), msg=name)
    declarations += count
    specifiers += names
    summaries.push({
      "case": name,
      "declarations": count,
      "specifiers": names,
      "diagnostics": parsed.diagnostics(),
    })
  }
  let report : Json = {
    "backend": "native",
    "typescript_reference": "6.0.3",
    "declarations": declarations,
    "specifiers": specifiers,
    "diagnostic_spans": diagnostics,
    "cases": summaries,
  }
  println(report.stringify(indent=2))
}
