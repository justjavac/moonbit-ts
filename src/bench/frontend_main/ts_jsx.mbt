///|
fn native_jsx_kind(tree : @ts.Tree, id : @ts.NodeId) -> String? raise {
  match tree.data(id) {
    JsxElement(opening, _, _) =>
      if (tree.flags(opening) & @ast.JSX_SELF_CLOSING) != 0U {
        Some("JsxSelfClosingElement")
      } else if tree.data(opening) is JsxOpening(None, _) {
        Some("JsxFragment")
      } else {
        Some("JsxElement")
      }
    JsxOpening(name, _) =>
      if (tree.flags(id) & @ast.JSX_SELF_CLOSING) != 0U {
        None
      } else {
        Some(
          if name is None {
            "JsxOpeningFragment"
          } else {
            "JsxOpeningElement"
          },
        )
      }
    JsxClosing(name) =>
      Some(
        if name is None {
          "JsxClosingFragment"
        } else {
          "JsxClosingElement"
        },
      )
    JsxAttribute(_, _) => Some("JsxAttribute")
    JsxSpreadAttribute(_) => Some("JsxSpreadAttribute")
    JsxExpression(_) => Some("JsxExpression")
    JsxText => Some("JsxText")
    JsxString => Some("JsxString")
    _ => None
  }
}

///|
fn collect_native_jsx(
  tree : @ts.Tree,
  id : @ts.NodeId,
  output : Array[(String, @ts.NodeId)],
  typed : Bool,
) -> Unit raise {
  if native_jsx_kind(tree, id) is Some(kind) {
    output.push((kind, id))
  } else if typed {
    let kind = match tree.kind(id) {
      ArrowFunctionExpression => Some("ArrowFunction")
      TypeParameter => Some("TypeParameter")
      AsExpression => Some("AsExpression")
      SatisfiesExpression => Some("SatisfiesExpression")
      NonNullExpression => Some("NonNullExpression")
      _ => None
    }
    if kind is Some(kind) {
      output.push((kind, id))
    }
  }
  for i in 0..<tree.child_count(id) {
    collect_native_jsx(tree, tree.child_at(id, i), output, typed)
  }
}

///|
fn collect_reference_jsx(
  node : Json,
  output : Array[(String, Json)],
  typed : Bool,
) -> Unit raise {
  guard node is { "kind": String(kind), "children": Array(children), .. } else {
    fail("invalid JSX reference node")
  }
  if kind
    is ("JsxElement"
    | "JsxFragment"
    | "JsxSelfClosingElement"
    | "JsxOpeningElement"
    | "JsxOpeningFragment"
    | "JsxClosingElement"
    | "JsxClosingFragment"
    | "JsxAttribute"
    | "JsxSpreadAttribute"
    | "JsxExpression"
    | "JsxText"
    | "JsxTextAllWhiteSpaces") ||
    (
      typed &&
      kind
      is ("ArrowFunction"
      | "TypeParameter"
      | "AsExpression"
      | "SatisfiesExpression"
      | "NonNullExpression")
    ) {
    output.push(
      (if kind == "JsxTextAllWhiteSpaces" { "JsxText" } else { kind }, node),
    )
  }
  for child in children {
    collect_reference_jsx(child, output, typed)
    if kind == "JsxAttribute" &&
      child is { "kind": String("StringLiteral"), .. } {
      output.push(("JsxString", child))
    }
  }
}

///|
fn verify_jsx_type_arguments(
  tree : @ts.Tree,
  opening : @ts.NodeId,
  node : Json,
  name : String,
) -> Int32 raise {
  guard node is { "fields": Object(fields), "children": Array(children), .. } else {
    fail("invalid JSX opening reference")
  }
  match (tree.jsx_type_arguments(opening), fields.get("typeArguments")) {
    (None, None) => 0
    (Some(types), Some(Array(indices))) => {
      assert_eq(types.length(), indices.length(), msg=name)
      for i, index in indices {
        guard index is Number(index, ..) else {
          fail("invalid reference type index")
        }
        let argument = tree.list_at(types, i)
        let expected = children[index.to_int()]
        compare_module_child(tree, argument, expected, name)
        assert_eq(native_type(tree, argument), ref_type(expected), msg=name)
      }
      indices.length()
    }
    _ => fail("different JSX type-argument presence in \{name}")
  }
}

///|
async fn verify_jsx(
  fixture : String,
  snapshot : String,
  lang : @ts.Lang,
) -> Unit {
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
    fail("invalid JSX oracle")
  }
  assert_eq(input, fixture)
  assert_eq(cases.length(), records.length())
  let summaries : Array[Json] = []
  let mut matched = 0
  let mut negatives = 0
  let mut matched_type_arguments = 0
  for i, item in cases {
    guard item
      is {
        "name": String(name),
        "filename": String(filename),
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
      fail("invalid JSX case")
    }
    if !filename.has_suffix(if lang == Tsx { ".tsx" } else { ".jsx" }) {
      continue
    }
    assert_eq(name, expected_name)
    let source = @ts.SourceText(
      @utf8.encode(text),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let parsed = @ts.parse(source, lang~, tokens=true)
    let tree = parsed.tree
    tree.validate()
    assert_eq(
      @json.to_json(!parsed.has_errors()),
      accepted,
      msg="\{name}: \{Repr(parsed.diagnostics())}",
    )
    let mut nodes = 0
    if parsed.has_errors() {
      assert_false(
        parsed.diagnostics().any(issue => issue.code == InvalidAst),
        msg=name,
      )
      if lang == Jsx || name == "tsx-missing-jsx-brace" {
        assert_eq(tree.child_count(tree.root()), 2, msg=name)
      }
      if issues.length() == 1 {
        assert_eq(parsed.diagnostics().length(), 1, msg=name)
        assert_eq(
          span_json(parsed.diagnostics()[0].span),
          ref_span(issues[0]),
          msg=name,
        )
      }
      negatives += 1
    } else {
      let native : Array[(String, @ts.NodeId)] = []
      let reference : Array[(String, Json)] = []
      collect_native_jsx(tree, tree.root(), native, lang == Tsx)
      collect_reference_jsx(ast, reference, lang == Tsx)
      assert_eq(native.length(), reference.length(), msg=name)
      for j, (kind, id) in native {
        let (reference_kind, node) = reference[j]
        assert_eq(kind, reference_kind, msg=name)
        compare_module_child(tree, id, node, name)
        if lang == Tsx {
          match tree.data(id) {
            JsxOpening(_, _) =>
              matched_type_arguments += verify_jsx_type_arguments(
                tree, id, node, name,
              )
            JsxElement(opening, _, _) if kind == "JsxSelfClosingElement" =>
              matched_type_arguments += verify_jsx_type_arguments(
                tree, opening, node, name,
              )
            _ => ()
          }
        }
      }
      nodes = native.length()
      matched += nodes
    }
    summaries.push({
      "case": name,
      "matched_nodes": nodes,
      "reference_diagnostics": issues,
      "diagnostics": parsed.diagnostics(),
      "top_level_statements": tree.child_count(tree.root()),
    })
  }
  let report : Json = {
    "backend": "native",
    "typescript_reference": "6.0.3",
    "language": if lang == Tsx {
      "tsx"
    } else {
      "jsx"
    },
    "jsx_cases": summaries.length(),
    "rejected": negatives,
    "matched_nodes": matched,
    "matched_type_arguments": matched_type_arguments,
    "cases": summaries,
  }
  println(report.stringify(indent=2))
}
