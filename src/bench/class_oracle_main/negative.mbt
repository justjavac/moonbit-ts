///|
/// Exact local recovery diagnostics are specified against the complete source.
fn negative_contract(
  path : String,
) -> Array[(@diagnostics.Code, @source.Span, String?)] {
  let entries : Array[(@diagnostics.Code, Int32, Int32, String?)] = match
    path.split("/").to_array().last().unwrap().to_owned() {
    "class-extends-simple-arrow-function.js" =>
      [
        (ExpectedToken, 28, 30, Some("'{'")),
        (ExpectedToken, 28, 30, Some("';'")),
        (ExpectedExpression, 28, 30, None),
        (ExpectedToken, 31, 32, Some("';'")),
      ]
    "class-extends-async-function-line-terminator-1.js" =>
      [
        (ExpectedToken, 22, 30, Some("'{'")),
        (InvalidBindingIdentifier, 30, 31, None),
      ]
    "class-extends-async-function-line-terminator-2.js" =>
      [
        (ExpectedToken, 28, 36, Some("'{'")),
        (InvalidBindingIdentifier, 36, 37, None),
      ]
    "class-extends-async-arrow-function-1.js" =>
      [
        (ExpectedToken, 25, 27, Some("'{'")),
        (ExpectedExpression, 25, 27, None),
        (ExpectedToken, 28, 29, Some("';'")),
      ]
    "class-extends-async-arrow-function-2.js" =>
      [
        (ExpectedToken, 22, 23, Some("'{'")),
        (ExpectedToken, 29, 30, Some("';'")),
      ]
    "class-field-yield.js" =>
      [(ExpectedExpression, 36, 41, None), (ExpectedExpression, 82, 87, None)]
    "class-static-block-await-context.js" =>
      [(InvalidStaticAwait, 25, 30, None)]
    "async-function-escaped-keyword.js" =>
      [
        (ExpectedToken, 15, 23, Some("';'")),
        (InvalidBindingIdentifier, 23, 24, None),
        (ExpectedToken, 56, 64, Some("'{'")),
        (InvalidBindingIdentifier, 64, 65, None),
        (ExpectedToken, 84, 92, Some("')'")),
        (ExpectedToken, 84, 92, Some("';'")),
        (InvalidBindingIdentifier, 92, 93, None),
        (ExpectedToken, 96, 97, Some("';'")),
        (ExpectedExpression, 96, 97, None),
      ]
    "async-function-reserved-binding.js" =>
      [
        (InvalidBindingIdentifier, 19, 24, None),
        (InvalidBindingIdentifier, 50, 55, None),
        (InvalidBindingIdentifier, 91, 96, None),
      ]
    "for-head-in-operator.js" =>
      [
        (InvalidAssignmentTarget, 392, 397, None),
        (ExpectedToken, 402, 403, Some("')'")),
        (ExpectedToken, 404, 405, Some("';'")),
        (ExpectedExpression, 404, 405, None),
        (InvalidAssignmentTarget, 412, 430, None),
        (ExpectedToken, 435, 436, Some("')'")),
        (ExpectedToken, 437, 438, Some("';'")),
        (ExpectedExpression, 437, 438, None),
      ]
    _ => abort("unregistered complete negative class source")
  }
  entries.map(entry => {
    let (code, start, end, parameter) = entry
    (code, { start, end, }, parameter)
  })
}

///|
/// Apply only independently selected invalid Identifier spans to an upstream tree.
/// The source and original snapshot remain untouched; no parser builds this oracle.
fn recovery_projection(
  value : Json,
  rejected : ArrayView[@source.Span],
) -> Json raise {
  match value {
    Object(fields) => {
      if fields
        is {
          "type": String("Identifier"),
          "start": Number(start, ..),
          "end": Number(end, ..),
          "name": String(name),
          ..
        } {
        for span in rejected {
          if start == span.start.to_double() && end == span.end.to_double() {
            assert_true(name is ("await" | "yield"))
            assert_eq(fields.length(), 4)
            return { "type": "ErrorNode", "start": start, "end": end }
          }
        }
      }
      let result : Map[String, Json] = Map([])
      for key, item in fields {
        result[key] = recovery_projection(item, rejected)
      }
      Json::object(result)
    }
    Array(items) =>
      Json::array(items.map(item => recovery_projection(item, rejected)))
    _ => value
  }
}

///|
fn verify_negative_contract(
  parsed : @ts.ParseResult,
  path : String,
  snapshot : Json,
) -> Json raise {
  let expected = negative_contract(path)
  assert_eq(parsed.diagnostics().length(), expected.length(), msg=path)
  for index, (code, span, parameter) in expected {
    let diagnostic = parsed.diagnostics()[index]
    assert_eq(diagnostic.code, code, msg=path)
    assert_eq(diagnostic.span, span, msg=path)
    assert_eq(diagnostic.severity, Error)
    assert_true(parsed.source().slice(span) is Some(_))
    match parameter {
      Some(value) =>
        assert_eq(
          diagnostic.parameters(),
          [@diagnostics.Parameter::Text(value)][:],
        )
      None => assert_eq(diagnostic.parameters().length(), 0)
    }
  }
  parsed.tree.validate()
  assert_eq(parsed.tree.span(parsed.tree.root()), {
    start: 0,
    end: parsed.source().length(),
  })
  let ranges : Array[Json] = []
  for index in 0..<parsed.tree.node_count() {
    let id = @ts.NodeId::from_index(index).unwrap()
    let span = parsed.tree.span(id)
    assert_true(parsed.source().slice(span) is Some(_))
    if parsed.tree.kind(id) == ErrorNode {
      assert_eq(parsed.tree.flags(id) & @ast.RECOVERED, @ast.RECOVERED)
      ranges.push({
        "span": span,
        "source": @json.to_json(parsed.source().slice(span).unwrap().to_owned()),
      })
    }
  }
  let rejected : Array[@source.Span] = if path.has_suffix(
      "class-field-yield.js",
    ) {
    [{ start: 36, end: 41, }, { start: 82, end: 87, }]
  } else if path.has_suffix("async-function-reserved-binding.js") {
    [{ start: 19, end: 24, }, { start: 50, end: 55, }, { start: 91, end: 96, }]
  } else {
    []
  }
  let full = !rejected.is_empty() ||
    path.has_suffix("class-static-block-await-context.js")
  if full {
    guard snapshot is { "program": program, .. } else {
      abort("missing independent recovery program")
    }
    @exprcheck.verify_recovery_program(
      parsed,
      recovery_projection(program, rejected),
    )
    assert_eq(ranges.length(), rejected.length())
  }
  {
    "exact_diagnostic_sequence": true,
    "source_valid_ranges": parsed.tree.node_count(),
    "error_ranges": ranges,
    "independent_complete_local_program": full,
    "explicit_rejected_identifier_spans": rejected,
  }
}
