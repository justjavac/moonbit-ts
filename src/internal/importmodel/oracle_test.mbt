///|
fn rejects_import_reference(
  result : @parser.ParseResult,
  expected : Json,
) -> Unit raise {
  try @exprcheck.verify_generated_snapshot(result, expected) catch {
    _ => ()
  } noraise {
    _ => fail("changed complete import expectation was accepted")
  }
}

///|
test "complete import oracle rejects changed phase ranges names raw values attributes and unknown fields" {
  let cases = @importmodel.generate(0UL)
  let case = cases[3613]
  let source = @source.SourceText(
    case.source,
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  @exprcheck.verify_generated_snapshot(result, case.expected)
  guard case.expected is Object(root) &&
    root["program"] is Object(program) &&
    program["body"] is Array([Object(declared)]) &&
    declared["specifiers"]
    is Array([Object(default_specifier), Object(named), Object(second)]) &&
    default_specifier["local"] is Object(default_name) &&
    named["imported"] is Object(imported) &&
    second["local"] is Object(binding) &&
    declared["source"] is Object(module_source) &&
    declared["attributes"] is Array([Object(first_attribute), _]) &&
    first_attribute["key"] is Object(key) &&
    first_attribute["value"] is Object(value) else {
    fail("complete independent import fixture shape changed")
  }
  let mutations : Array[(Map[String, Json], String, Json)] = [
    (declared, "phase", @json.to_json("source")),
    (declared, "start", @json.to_json(1)),
    (declared, "attributes", @json.to_json(([] : Array[Json]))),
    (default_name, "name", @json.to_json("changed")),
    (imported, "name", @json.to_json("changed")),
    (binding, "name", @json.to_json("changed")),
    (module_source, "value", @json.to_json("changed")),
    (key, "name", @json.to_json("changed")),
    (value, "raw", @json.to_json("'json'")),
    (value, "value", @json.to_json("changed")),
  ]
  for (object, key, changed) in mutations {
    let original = object[key]
    object[key] = changed
    rejects_import_reference(result, case.expected)
    object[key] = original
    @exprcheck.verify_generated_snapshot(result, case.expected)
  }
  declared["importKind"] = @json.to_json("value")
  rejects_import_reference(result, case.expected)
  declared.remove("importKind")
  @exprcheck.verify_generated_snapshot(result, case.expected)
  let case = cases[4333]
  let source = @source.SourceText(
    case.source,
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript)
  guard case.expected
    is {
      "program": {
        "body": Array(
          [{ "specifiers": Array([_, Object(namespace_specifier)]), .. }],
        ),
        ..
      },
      ..
    } &&
    namespace_specifier["local"] is Object(binding) else {
    fail("namespace fixture changed")
  }
  let original = binding["name"]
  binding["name"] = @json.to_json("changed")
  rejects_import_reference(result, case.expected)
  binding["name"] = original
  @exprcheck.verify_generated_snapshot(result, case.expected)
  println("static-import-oracle mutations=12 complete-references-restored=12")
}
