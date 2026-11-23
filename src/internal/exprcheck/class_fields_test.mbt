///|
test "class field independent adapter rejects changed nullable bits coordinates decorators and unknown fields" {
  let source = @source.SourceText(
    b"class C{x=1;}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, source_type=Script)
  let expected : Json = {
    "program": {
      "type": "Program",
      "start": 0,
      "end": 13,
      "sourceType": "script",
      "hashbang": null,
      "body": [
        {
          "type": "ClassDeclaration",
          "start": 0,
          "end": 13,
          "decorators": [],
          "id": { "type": "Identifier", "start": 6, "end": 7, "name": "C" },
          "superClass": null,
          "body": {
            "type": "ClassBody",
            "start": 7,
            "end": 13,
            "body": [
              {
                "type": "PropertyDefinition",
                "start": 8,
                "end": 12,
                "decorators": [],
                "key": {
                  "type": "Identifier",
                  "start": 8,
                  "end": 9,
                  "name": "x",
                },
                "value": {
                  "type": "Literal",
                  "start": 10,
                  "end": 11,
                  "value": 1,
                  "raw": "1",
                },
                "computed": false,
                "static": false,
              },
            ],
          },
        },
      ],
    },
    "comments": [],
    "diagnostics": [],
  }
  @exprcheck.verify_snapshot(result, expected)
  guard expected is Object(root) &&
    root["program"] is Object(program) &&
    program["body"] is Array([Object(declared)]) &&
    declared["body"] is Object(body) &&
    body["body"] is Array([Object(field)]) else {
    fail("independent field fixture shape")
  }
  for
    (key, changed) in [
      ("computed", @json.to_json(true)),
      ("static", @json.to_json(true)),
      ("value", @json.null),
      ("start", @json.to_json(9)),
      ("end", @json.to_json(11)),
      ("decorators", @json.to_json([@json.null])),
      ("type", @json.to_json("MethodDefinition")),
    ] {
    let original = field[key]
    field[key] = changed
    try @exprcheck.verify_snapshot(result, expected) catch {
      _ => ()
    } noraise {
      _ => fail("accepted changed independent class field: \{key}")
    }
    field[key] = original
    @exprcheck.verify_snapshot(result, expected)
  }
  field["optional"] = @json.to_json(false)
  try @exprcheck.verify_snapshot(result, expected) catch {
    _ => ()
  } noraise {
    _ => fail("ignored unknown expected class field")
  }
  field.remove("optional")
  @exprcheck.verify_snapshot(result, expected)
}
