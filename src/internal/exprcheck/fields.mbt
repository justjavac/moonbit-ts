///|
/// Require every field of the reference shape; unknown/missing fields fail.
fn fields(
  value : Json,
  required : ArrayView[String],
) -> Map[String, Json] raise {
  guard value is Object(result) else {
    fail("reference node must be an object")
  }
  assert_eq(
    result.length(),
    required.length(),
    msg="reference field count changed: \{Repr(required)} vs \{value.stringify()}",
  )
  for key in required {
    assert_true(result.contains(key), msg="missing reference field: \{key}")
  }
  result
}

///|
fn text(value : Json) -> String raise {
  guard value is String(result) else { fail("expected reference string") }
  result
}

///|
fn units(actual : @lexer.CookedText, expected : Json) -> Unit raise {
  if expected is Object(_) {
    let value = fields(expected, ["utf16"])
    guard value["utf16"] is Array(units) else {
      fail("explicit UTF16 expectation is not a unit vector")
    }
    let expected : Array[UInt16] = []
    for unit in units {
      guard unit is Number(number, ..) &&
        number >= 0.0 &&
        number <= 65535.0 &&
        number.to_int().to_double() == number else {
        fail("invalid expected UTF16 unit")
      }
      expected.push(number.to_int().to_uint16())
    }
    assert_eq(actual.units(), expected[:])
    return
  }
  let expected = text(expected).code_units().to_owned()
  assert_eq(actual.units(), expected[:])
}

///|
fn same_span(
  value : Json,
  span : @source.Span,
  expected_type : String,
) -> Unit raise {
  guard value
    is {
      "type": String(actual_type),
      "start": Number(start, ..),
      "end": Number(end, ..),
      ..
    } else {
    fail("reference type/span missing")
  }
  assert_eq(actual_type, expected_type)
  assert_eq(start, span.start.to_double())
  assert_eq(end, span.end.to_double())
}

///|
fn bool_field(actual : Bool, expected : Json) -> Unit raise {
  assert_eq(@json.to_json(actual), expected)
}

///|
fn list_nodes(
  result : @parser.ParseResult,
  range : @ast.IndexRange,
  expected : Json,
) -> Unit raise {
  guard expected is Array(values) else { fail("reference child list missing") }
  assert_eq(values.length(), range.length())
  for index in 0..<range.length() {
    verify_node(result, result.tree.list_at(range, index), values[index])
  }
}

///|
fn identifier(
  result : @parser.ParseResult,
  id : @ast.NodeId,
  expected : Json,
) -> Unit raise {
  let raw = result.tree.raw_text(id)
  let mut flags = 0U
  for byte in raw {
    if byte == b'\\' {
      flags = @lexer.HAS_ESCAPE
    }
  }
  let token : @lexer.Token = {
    kind: Identifier,
    span: result.tree.span(id),
    flags,
  }
  assert_eq(
    token.identifier_text(result.source()),
    @utf8.encode(text(expected))[:],
  )
}
