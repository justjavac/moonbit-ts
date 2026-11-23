///|
fn comment_key(value : Json) -> String raise {
  guard value
    is {
      "type": String(kind),
      "start": Number(start, ..),
      "end": Number(end, ..),
      ..
    } else {
    fail("missing reference comment identity")
  }
  "\{kind}:\{start}:\{end}"
}

///|
fn reference_comment(
  value : Json,
  placement~ : Bool = true,
) -> Map[String, Json] raise {
  if !placement {
    let result = fields(value, ["type", "value", "start", "end"])
    assert_true(result["type"] is (String("Line") | String("Block")))
    ignore(text(result["value"]))
    return result
  }
  let result = fields(value, [
    "type", "value", "start", "end", "position", "sameLine",
  ])
  assert_true(result["type"] is (String("Line") | String("Block")))
  assert_true(
    result["position"]
    is (String("before") | String("after") | String("inside")),
  )
  assert_true(result["sameLine"] is (True | False))
  ignore(text(result["value"]))
  result
}

///|
fn same_line(source : @source.SourceText, start : Double, end : Double) -> Bool {
  for index in 0..<source.length() {
    let position = index.to_double()
    if position >= start &&
      position < end &&
      source.bytes()[index] is (b'\n' | b'\r') {
      return false
    }
  }
  true
}

///|
/// Validate all known attachments before projecting the metadata-free grammar.
fn statement_ast(
  source : @source.SourceText,
  expected : Json,
  attachments : Map[String, Json],
) -> Json raise {
  match expected {
    Object(value) => {
      if value.contains("comments") {
        guard value
          is {
            "start": Number(start, ..),
            "end": Number(end, ..),
            "comments": Array(comments),
            ..
          } else {
          fail("comment attachment requires an AST node span")
        }
        for comment in comments {
          let data = reference_comment(comment)
          guard data
            is {
              "start": Number(comment_start, ..),
              "end": Number(comment_end, ..),
              ..
            } else {
            fail("missing comment span")
          }
          let inline = match text(data["position"]) {
            "before" => {
              assert_true(comment_end <= start)
              same_line(source, comment_end, start)
            }
            "after" => {
              assert_true(end <= comment_start)
              same_line(source, end, comment_start)
            }
            _ => {
              assert_true(start <= comment_start && comment_end <= end)
              false // Yuku inside attachments use a non-same-line placement bit.
            }
          }
          bool_field(inline, data["sameLine"])
          let key = comment_key(comment)
          if attachments.contains(key) {
            assert_eq(attachments[key], comment)
          } else {
            attachments[key] = comment
          }
        }
      }
      let result : Map[String, Json] = Map([])
      for key, value in value {
        if key != "comments" {
          result[key] = statement_ast(source, value, attachments)
        }
      }
      @json.to_json(result)
    }
    Array(values) =>
      @json.to_json(
        values.map(value => statement_ast(source, value, attachments)),
      )
    _ => expected
  }
}

///|
/// Verify statement AST plus raw comments and explicit upstream attachment facts.
///
/// Native AST stores a global source-order comment table rather than per-node
/// attachments. This adapter validates every upstream attachment field/span,
/// its source relation/sameLine and global identity before grammar projection;
/// no unknown grammar or comment fields are discarded.
/// A nonempty target_diagnostics must explicitly match every target code/span;
/// the original snapshot's empty diagnostics table is still checked unchanged.
pub fn verify_statement_snapshot(
  result : @parser.ParseResult,
  expected : Json,
  target_diagnostics~ : ArrayView[(@diagnostics.Code, @source.Span)] = [],
) -> Unit raise {
  result.tree.validate()
  assert_eq(result.has_errors(), !target_diagnostics.is_empty())
  assert_eq(result.diagnostics().length(), target_diagnostics.length())
  for index, (code, span) in target_diagnostics {
    let actual = result.diagnostics()[index]
    assert_eq(actual.code, code)
    assert_eq(actual.span, span)
    assert_eq(actual.severity, Error)
    assert_eq(actual.parameters().length(), 0)
  }
  let root = fields(expected, ["program", "comments", "diagnostics"])
  guard root["comments"] is Array(comments) &&
    root["diagnostics"] is Array(diagnostics) else {
    fail("missing complete statement tables")
  }
  assert_eq(diagnostics.length(), 0)
  assert_eq(comments.length(), result.comments().length())
  let attachments : Map[String, Json] = Map([])
  let mut placed = 0
  let program = statement_ast(result.source(), root["program"], attachments)
  for index, expected in comments {
    let placement = match expected {
      Object(value) => value.contains("position") || value.contains("sameLine")
      _ => false
    }
    let value = reference_comment(expected, placement~)
    let actual = result.comments()[index]
    let kind = match actual.kind {
      Line => "Line"
      Block => "Block"
      Hashbang => "Hashbang"
    }
    assert_eq(text(value["type"]), kind)
    assert_eq(value["start"], @json.to_json(actual.span.start))
    assert_eq(value["end"], @json.to_json(actual.span.end))
    let raw = result.source().slice(actual.span).unwrap()
    let body = if kind == "Block" { raw[2:raw.length() - 2] } else { raw[2:] }
    assert_eq(text(value["value"]), @utf8.decode(body))
    if placement {
      placed += 1
      assert_true(
        attachments.contains(comment_key(expected)),
        msg="missing node attachment",
      )
      assert_eq(attachments[comment_key(expected)], expected)
    } else {
      assert_false(
        attachments.contains(comment_key(expected)),
        msg="raw-only reference must not imply placement metadata",
      )
    }
  }
  assert_eq(attachments.length(), placed)
  verify_node(result, result.tree.root(), program)
}
