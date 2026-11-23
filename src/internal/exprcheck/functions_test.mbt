///|
fn function_source(bytes : Bytes) -> @parser.ParseResult {
  @parser.parse(
    @source.SourceText(bytes, file_id=@source.FileId::from_index(0).unwrap()),
    lang=JavaScript,
    source_type=Script,
  )
}

///|
fn generator_snapshot() -> Json {
  {
    "program": {
      "type": "Program",
      "start": 0,
      "end": 38,
      "sourceType": "script",
      "hashbang": @json.null,
      "body": [
        {
          "type": "FunctionDeclaration",
          "start": 0,
          "end": 38,
          "id": { "type": "Identifier", "start": 16, "end": 17, "name": "f" },
          "generator": true,
          "async": true,
          "expression": false,
          "params": [
            {
              "type": "AssignmentPattern",
              "start": 18,
              "end": 21,
              "left": {
                "type": "Identifier",
                "start": 18,
                "end": 19,
                "name": "a",
              },
              "right": {
                "type": "Literal",
                "start": 20,
                "end": 21,
                "value": 1,
                "raw": "1",
              },
            },
            {
              "type": "RestElement",
              "start": 22,
              "end": 26,
              "argument": {
                "type": "Identifier",
                "start": 25,
                "end": 26,
                "name": "r",
              },
            },
          ],
          "body": {
            "type": "BlockStatement",
            "start": 27,
            "end": 38,
            "body": [
              {
                "type": "ExpressionStatement",
                "start": 28,
                "end": 37,
                "expression": {
                  "type": "YieldExpression",
                  "start": 28,
                  "end": 36,
                  "delegate": true,
                  "argument": {
                    "type": "Identifier",
                    "start": 35,
                    "end": 36,
                    "name": "a",
                  },
                },
              },
            ],
          },
        },
      ],
    },
    "comments": [],
    "diagnostics": [],
  }
}

///|
fn changed_field(
  value : Json,
  kind : String,
  field : String,
  replacement : Json,
) -> Json {
  match value {
    Object(fields) => {
      let output : Map[String, Json] = Map([])
      for name, child in fields {
        output[name] = changed_field(child, kind, field, replacement)
      }
      if fields.get("type") == Some(@json.to_json(kind)) {
        output[field] = replacement
      }
      @json.to_json(output)
    }
    Array(values) =>
      @json.to_json(values.map(v => changed_field(v, kind, field, replacement)))
    _ => value
  }
}

///|
test "complete async generator default rest and delegate fields reject corrupt independent references" {
  let result = function_source(b"async function* f(a=1,...r){yield* a;}")
  let expected = generator_snapshot()
  @exprcheck.verify_generated_snapshot(result, expected)
  for
    (kind, field, value) in [
      ("FunctionDeclaration", "generator", @json.to_json(false)),
      ("FunctionDeclaration", "async", @json.to_json(false)),
      ("FunctionDeclaration", "expression", @json.to_json(true)),
      ("FunctionDeclaration", "id", @json.null),
      ("FunctionDeclaration", "params", @json.Json::array([])),
      ("FunctionDeclaration", "unexpected", @json.to_json(true)),
      ("YieldExpression", "delegate", @json.to_json(false)),
      ("YieldExpression", "argument", @json.null),
      ("AssignmentPattern", "type", @json.to_json("AssignmentExpression")),
      ("RestElement", "end", @json.to_json(25)),
    ] {
    try
      @exprcheck.verify_generated_snapshot(
        result,
        changed_field(expected, kind, field, value),
      )
    catch {
      _ => ()
    } noraise {
      _ =>
        fail(
          "corrupt independent function field was accepted: \{kind}.\{field}",
        )
    }
  }
}

///|
test "arrow expression body and nullable identity use the complete independent shape" {
  let result = function_source(b"(a=1)=>a;")
  let expected : Json = {
    "program": {
      "type": "Program",
      "start": 0,
      "end": 9,
      "sourceType": "script",
      "hashbang": @json.null,
      "body": [
        {
          "type": "ExpressionStatement",
          "start": 0,
          "end": 9,
          "expression": {
            "type": "ArrowFunctionExpression",
            "start": 0,
            "end": 8,
            "id": @json.null,
            "generator": false,
            "async": false,
            "expression": true,
            "params": [
              {
                "type": "AssignmentPattern",
                "start": 1,
                "end": 4,
                "left": {
                  "type": "Identifier",
                  "start": 1,
                  "end": 2,
                  "name": "a",
                },
                "right": {
                  "type": "Literal",
                  "start": 3,
                  "end": 4,
                  "value": 1,
                  "raw": "1",
                },
              },
            ],
            "body": { "type": "Identifier", "start": 7, "end": 8, "name": "a" },
          },
        },
      ],
    },
    "comments": [],
    "diagnostics": [],
  }
  @exprcheck.verify_generated_snapshot(result, expected)
  for
    (field, value) in [
      ("expression", @json.to_json(false)),
      ("generator", @json.to_json(true)),
      ("async", @json.to_json(true)),
      ("id", @json.to_json(0)),
    ] {
    try
      @exprcheck.verify_generated_snapshot(
        result,
        changed_field(expected, "ArrowFunctionExpression", field, value),
      )
    catch {
      _ => ()
    } noraise {
      _ => fail("corrupt independent arrow field was accepted")
    }
  }
}

///|
test "pattern property names bindings and default RHS have separate expected roles" {
  let result = function_source(b"let {x:y=1,...r}=src;")
  let expected : Json = {
    "program": {
      "type": "Program",
      "start": 0,
      "end": 21,
      "sourceType": "script",
      "hashbang": @json.null,
      "body": [
        {
          "type": "VariableDeclaration",
          "start": 0,
          "end": 21,
          "kind": "let",
          "declarations": [
            {
              "type": "VariableDeclarator",
              "start": 4,
              "end": 20,
              "id": {
                "type": "ObjectPattern",
                "start": 4,
                "end": 16,
                "properties": [
                  {
                    "type": "Property",
                    "start": 5,
                    "end": 10,
                    "kind": "init",
                    "method": false,
                    "shorthand": false,
                    "computed": false,
                    "key": {
                      "type": "Identifier",
                      "start": 5,
                      "end": 6,
                      "name": "x",
                    },
                    "value": {
                      "type": "AssignmentPattern",
                      "start": 7,
                      "end": 10,
                      "left": {
                        "type": "Identifier",
                        "start": 7,
                        "end": 8,
                        "name": "y",
                      },
                      "right": {
                        "type": "Literal",
                        "start": 9,
                        "end": 10,
                        "value": 1,
                        "raw": "1",
                      },
                    },
                  },
                  {
                    "type": "RestElement",
                    "start": 11,
                    "end": 15,
                    "argument": {
                      "type": "Identifier",
                      "start": 14,
                      "end": 15,
                      "name": "r",
                    },
                  },
                ],
              },
              "init": {
                "type": "Identifier",
                "start": 17,
                "end": 20,
                "name": "src",
              },
            },
          ],
        },
      ],
    },
    "comments": [],
    "diagnostics": [],
  }
  @exprcheck.verify_generated_snapshot(result, expected)
  for field in ["computed", "shorthand", "method"] {
    try
      @exprcheck.verify_generated_snapshot(
        result,
        changed_field(expected, "Property", field, @json.to_json(true)),
      )
    catch {
      _ => ()
    } noraise {
      _ => fail("corrupt independent property field was accepted")
    }
  }
}

///|
test "binary source coordinates keep every field and reject interior surrogate offsets" {
  let source = @source.SourceText(
    @utf8.encode("\u{20bb7}a;\r\n"),
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let original : Json = {
    "type": "Program",
    "start": 0,
    "end": 6,
    "child": {
      "type": "Identifier",
      "start": 0,
      "end": 3,
      "name": "\u{20bb7}a",
    },
    "diagnostics": [{ "start": 4, "end": 6, "message": "kept" }],
    "unknown": "kept",
  }
  let mapped = @exprcheck.byte_snapshot(source, original)
  assert_eq(mapped, {
    "type": "Program",
    "start": 0,
    "end": 8,
    "child": {
      "type": "Identifier",
      "start": 0,
      "end": 5,
      "name": "\u{20bb7}a",
    },
    "diagnostics": [{ "start": 6, "end": 8, "message": "kept" }],
    "unknown": "kept",
  })
  for offset in [-1, 1, 7] {
    try
      @exprcheck.byte_snapshot(
        source,
        changed_field(original, "Identifier", "end", @json.to_json(offset)),
      )
    catch {
      _ => ()
    } noraise {
      _ => fail("invalid UTF16 boundary was accepted")
    }
  }
}
