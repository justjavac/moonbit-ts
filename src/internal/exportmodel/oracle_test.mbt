///|
fn rejects_export_reference(
  result : @parser.ParseResult,
  expected : Json,
) -> Unit raise {
  try @exprcheck.verify_generated_snapshot(result, expected) catch {
    _ => ()
  } noraise {
    _ => fail("changed complete export expectation was accepted")
  }
}

///|
fn export_fixture(
  cases : Array[@exportmodel.Case],
  family : Int32,
  two_attributes~ : Bool = false,
) -> @exportmodel.Case raise {
  for case in cases {
    if case.family == family &&
      (
        !two_attributes ||
        case.expected
        is {
          "program": {
            "body": Array([{ "attributes": Array([_, _]), .. }]),
            ..
          },
          ..
        }
      ) {
      return case
    }
  }
  fail("required independent export fixture missing")
}

///|
test "complete export oracle rejects changed fields optional edges roles names spans attributes and unknown keys" {
  let cases = @exportmodel.generate(0UL)
  let named = export_fixture(cases, 1, two_attributes=true)
  let source = @source.SourceText(
    named.source,
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  @exprcheck.verify_generated_snapshot(result, named.expected)
  guard named.expected
    is { "program": { "body": Array([Object(declared)]), .. }, .. } &&
    declared["specifiers"] is Array([Object(first), Object(second)]) &&
    first["local"] is Object(origin) &&
    first["exported"] is Object(exported) &&
    second["exported"] is Object(other_export) &&
    declared["source"] is Object(module_source) &&
    declared["attributes"] is Array([Object(attribute), _]) &&
    attribute["key"] is Object(key) &&
    attribute["value"] is Object(value) else {
    fail("named independent fixture shape changed")
  }
  let mutations : Array[(Map[String, Json], String, Json)] = [
    (declared, "start", @json.to_json(1)),
    (declared, "declaration", @json.to_json(1)),
    (declared, "source", Json::null()),
    (declared, "attributes", @json.to_json(([] : Array[Json]))),
    (first, "end", @json.to_json(1)),
    (origin, "name", @json.to_json("changed")),
    (exported, "name", @json.to_json("changed")),
    (other_export, "name", @json.to_json("changed")),
    (module_source, "raw", @json.to_json("'changed'")),
    (module_source, "value", @json.to_json("changed")),
    (key, "raw", @json.to_json("'changed'")),
    (value, "value", @json.to_json("changed")),
  ]
  let mut checks = 0
  for (object, key, changed) in mutations {
    let original = object.get(key)
    object[key] = changed
    rejects_export_reference(result, named.expected)
    match original {
      Some(value) => object[key] = value
      None => ignore(object.remove(key))
    }
    @exprcheck.verify_generated_snapshot(result, named.expected)
    checks += 1
  }
  declared["exportKind"] = @json.to_json("value")
  rejects_export_reference(result, named.expected)
  declared.remove("exportKind")
  @exprcheck.verify_generated_snapshot(result, named.expected)
  checks += 1
  for family in [2, 9, 10] {
    let case = export_fixture(cases, family)
    let source = @source.SourceText(
      case.source,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    let result = @parser.parse(source, lang=JavaScript)
    @exprcheck.verify_generated_snapshot(result, case.expected)
    guard case.expected
      is { "program": { "body": Array([Object(export_node)]), .. }, .. } else {
      fail("missing export node")
    }
    let field = if family == 2 { "exported" } else { "declaration" }
    let original = export_node[field]
    export_node[field] = Json::null()
    rejects_export_reference(result, case.expected)
    export_node[field] = original
    @exprcheck.verify_generated_snapshot(result, case.expected)
    checks += 1
  }
  assert_eq(checks, 16)
  println("static-export-oracle mutations=16 complete-expectations-restored=16")
}
