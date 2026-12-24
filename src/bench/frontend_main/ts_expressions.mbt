///|
fn reference_expression_kind(
  tree : @ts.Tree,
  node : @ts.NodeId,
) -> String raise {
  match tree.data(node) {
    Identifier(_) | ErrorNode => "Identifier"
    AsExpression(_, _) => "AsExpression"
    SatisfiesExpression(_, _) => "SatisfiesExpression"
    TypeAssertionExpression(_, _) => "TypeAssertionExpression"
    NonNullExpression(_) => "NonNullExpression"
    InstantiationExpression(_, _) => "ExpressionWithTypeArguments"
    ParenthesizedExpression(_) => "ParenthesizedExpression"
    BinaryExpression(_, _, _) | AssignmentExpression(_, _, _) =>
      "BinaryExpression"
    UnaryExpression(_, _) => "PrefixUnaryExpression"
    ConditionalExpression(_, _, _) => "ConditionalExpression"
    MemberExpression(_, _, true, _) => "ElementAccessExpression"
    MemberExpression(_, _, false, _) => "PropertyAccessExpression"
    CallExpression(_, _, _) => "CallExpression"
    NewExpression(_, _, _) => "NewExpression"
    TaggedTemplateExpression(_, _) => "TaggedTemplateExpression"
    TemplateLiteral(_, values) if values.length() == 0 =>
      "NoSubstitutionTemplateLiteral"
    ArrayExpression(_) => "ArrayLiteralExpression"
    _ => fail("unregistered native expression: \{Repr(tree.kind(node))}")
  }
}

///|
fn verify_expression_annotation(
  tree : @ts.Tree,
  actual : @ts.NodeId,
  expected : Json,
) -> Unit raise {
  if expected
    is {
      "kind": String("TypeReference"),
      "children": [{ "kind": String("Identifier"), "raw": String(""), .. }],
      ..
    } {
    assert_eq(tree.kind(actual), ErrorNode)
    assert_eq(span_json(tree.span(actual)), ref_span(expected))
  } else {
    assert_eq(native_type(tree, actual), ref_type(expected))
  }
}

///|
/// Check the source-order expression view. A reference optional-chain token
/// corresponds to a native flag, and a native ChainExpression is an extent.
fn verify_expression_tree(
  tree : @ts.Tree,
  actual : @ts.NodeId,
  expected : Json,
) -> Int32 raise {
  let actual = if tree.data(actual) is ChainExpression(inner) {
    assert_eq(tree.span(actual), tree.span(inner))
    inner
  } else {
    actual
  }
  guard expected
    is {
      "kind": String(kind),
      "fields": Object(fields),
      "children": Array(children),
      ..
    } else {
    fail("invalid reference expression")
  }
  assert_eq(reference_expression_kind(tree, actual), kind)
  assert_eq(span_json(tree.span(actual)), ref_span(expected), msg=kind)
  let data = tree.data(actual)
  if expected is { "raw": String(raw), .. } {
    if data is ErrorNode {
      assert_eq(raw, "")
    } else {
      let text = tree.source().slice(tree.span(actual)).unwrap()
      assert_eq(text.to_owned(), @utf8.encode(raw))
    }
  }
  match data {
    BinaryExpression(_, _, operator) | AssignmentExpression(_, _, operator) => {
      guard fields.get("operatorToken") is Some(Number(index, ..)) &&
        children[index.to_int()]
        is { "start": Number(start, ..), "end": Number(end, ..), .. } else {
        fail("missing binary operator")
      }
      let text = tree
        .source()
        .slice({ start: start.to_int(), end: end.to_int(), })
        .unwrap()
      assert_eq(text.to_owned(), operator.bytes().to_owned())
    }
    UnaryExpression(_, operator) => {
      let name = match operator {
        Positive => "PlusToken"
        Negate => "MinusToken"
        _ => fail("unregistered unary operator")
      }
      assert_eq(fields.get("operator"), Some(Json::string(name)))
    }
    MemberExpression(_, _, _, optional) | CallExpression(_, _, optional) =>
      assert_eq(optional, fields.get("questionDotToken") is Some(_))
    TemplateLiteral(quasis, values) => {
      assert_eq(quasis.length(), 1)
      assert_eq(values.length(), 0)
      assert_true(children.is_empty())
      return 1
    }
    _ => ()
  }
  let types = match
    (fields.get("typeArguments"), tree.expression_type_arguments(actual)) {
    (Some(Array(indices)), Some(actual)) => {
      assert_eq(actual.length(), indices.length())
      indices
    }
    (None, None) => []
    _ => fail("type argument list presence differs")
  }
  let mut position = 0
  let mut compared = 1
  for i, child in children {
    if child
      is {
        "kind": String("QuestionDotToken" | "QuestionToken" | "ColonToken"),
        ..
      } ||
      (
        fields.get("operatorToken") is Some(Number(index, ..)) &&
        index.to_int() == i
      ) {
      continue
    }
    let item = tree.child_at(actual, position)
    if types.any(index => index is Number(index, ..) && index.to_int() == i) ||
      (fields.get("type") is Some(Number(index, ..)) && index.to_int() == i) {
      verify_expression_annotation(tree, item, child)
    } else {
      compared += verify_expression_tree(tree, item, child)
    }
    position += 1
  }
  assert_eq(tree.child_count(actual), position, msg=kind)
  compared
}

///|
fn verify_expression_declarations(
  tree : @ts.Tree,
  reference : Json,
) -> (Int32, Int32) raise {
  guard reference
    is { "kind": String("SourceFile"), "children": Array(statements), .. } else {
    fail("invalid reference program")
  }
  let mut count = 0
  let mut nodes = 0
  let mut initializers = 0
  for statement in statements {
    if statement is { "kind": String("EndOfFileToken"), .. } {
      continue
    }
    guard statement
      is {
        "kind": String("VariableStatement"),
        "children": [
          {
            "kind": String("VariableDeclarationList"),
            "children": Array(items),
            ..
          },
        ],
        ..
      } else {
      fail("non-variable statement in expression fixture")
    }
    let actual = tree.child_at(tree.root(), count)
    assert_eq(span_json(tree.span(actual)), ref_span(statement))
    assert_eq(tree.kind(actual), VariableStatement)
    assert_eq(tree.child_count(actual), items.length())
    for i, item in items {
      guard item
        is { "fields": Object(fields), "children": Array(children), .. } else {
        fail("invalid reference declaration")
      }
      let actual = tree.child_at(actual, i)
      assert_eq(span_json(tree.span(actual)), ref_span(item))
      guard reference_function_child(fields, children, "name") is Some(name) else {
        fail("missing reference binding")
      }
      ignore(verify_expression_tree(tree, tree.child_at(actual, 0), name))
      let (annotation, initializer) = match tree.data(actual) {
        TypedVariableDeclarator(_, type_id, initializer) =>
          (Some(type_id), initializer)
        VariableDeclarator(_, initializer) => (None, initializer)
        _ => fail("missing native declaration")
      }
      match (annotation, reference_function_child(fields, children, "type")) {
        (Some(value), Some(type_node)) =>
          verify_expression_annotation(tree, value, type_node)
        (None, None) => ()
        _ => fail("annotation presence differs")
      }
      match
        (initializer, reference_function_child(fields, children, "initializer")) {
        (Some(value), Some(expression)) => {
          nodes += verify_expression_tree(tree, value, expression)
          initializers += 1
        }
        (None, None) => ()
        _ => fail("initializer presence differs")
      }
    }
    count += 1
  }
  assert_eq(tree.child_count(tree.root()), count)
  (initializers, nodes)
}

///|
async fn verify_type_expressions(fixture : String, reference : String) -> Unit {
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
    fail("invalid TypeScript expression oracle")
  }
  assert_eq(input, fixture)
  assert_eq(cases.length(), expected.length())
  let reports : Array[Json] = []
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
      fail("invalid expression fixture case")
    }
    assert_eq(name, expected_name)
    let source = @ts.SourceText(
      @utf8.encode(text),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    for tokens in [false, true] {
      let parsed = @ts.parse(source, lang=TypeScript, tokens~)
      let tree = parsed.tree
      tree.validate()
      assert_eq(@json.to_json(!parsed.has_errors()), accepted, msg=name)
      assert_eq(
        parsed.diagnostics().length(),
        expected_diagnostics.length(),
        msg=name,
      )
      for index, diagnostic in parsed.diagnostics() {
        assert_false(diagnostic.code == InvalidAst, msg=name)
        assert_eq(
          span_json(diagnostic.span),
          ref_span(expected_diagnostics[index]),
          msg=name,
        )
      }
      let (initializers, nodes) = verify_expression_declarations(tree, ast) catch {
        error => fail("\{name}, tokens=\{tokens}: \{Repr(error)}")
      }
      reports.push({
        "name": name,
        "tokens": tokens,
        "matched_initializers": initializers,
        "matched_expression_nodes": nodes,
        "native_diagnostics": parsed.diagnostics(),
        "reference_diagnostics": expected_diagnostics,
      })
    }
  }
  println(
    (
      { "backend": "native", "typescript_reference": "6.0.3", "cases": reports } :
      Json).stringify(indent=2),
  )
}
