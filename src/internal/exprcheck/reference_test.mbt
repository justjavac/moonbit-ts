///|
fn parse_pair() -> @parser.ParseResult {
  @parser.parse(
    @source.SourceText(b"a+b;", file_id=@source.FileId::from_index(0).unwrap()),
    lang=JavaScript,
    source_type=Script,
    preserve_parens=false,
  )
}

///|
fn pair_snapshot(
  operator : String,
  right_end : Int32,
  extra~ : Bool = false,
) -> Json {
  let right : Map[String, Json] = Map([
    ("type", @json.to_json("Identifier")),
    ("start", @json.to_json(2)),
    ("end", @json.to_json(right_end)),
    ("name", @json.to_json("b")),
  ])
  if extra {
    right["unexpected"] = @json.to_json(true)
  }
  {
    "program": {
      "type": "Program",
      "start": 0,
      "end": 4,
      "sourceType": "script",
      "hashbang": @json.Json::null(),
      "body": [
        {
          "type": "ExpressionStatement",
          "start": 0,
          "end": 4,
          "expression": {
            "type": "BinaryExpression",
            "start": 0,
            "end": 3,
            "operator": operator,
            "left": { "type": "Identifier", "start": 0, "end": 1, "name": "a" },
            "right": @json.to_json(right),
          },
        },
      ],
    },
    "comments": [],
    "diagnostics": [],
  }
}

///|
test "reference checker compares every operator span and rejects unknown fields" {
  let result = parse_pair()
  @exprcheck.verify_snapshot(result, pair_snapshot("+", 3))
  for
    expected in [
      pair_snapshot("*", 3),
      pair_snapshot("+", 4),
      pair_snapshot("+", 3, extra=true),
    ] {
    try @exprcheck.verify_snapshot(result, expected) catch {
      _ => ()
    } noraise {
      _ => fail("corrupt reference was accepted")
    }
  }
}

///|
test "template adapter checks exact content span TV TRV and tail" {
  let result = @parser.parse(
    @source.SourceText(
      b"tag`x`;",
      file_id=@source.FileId::from_index(0).unwrap(),
    ),
    lang=JavaScript,
    source_type=Script,
  )
  let expected : Json = {
    "program": {
      "type": "Program",
      "start": 0,
      "end": 7,
      "sourceType": "script",
      "hashbang": @json.Json::null(),
      "body": [
        {
          "type": "ExpressionStatement",
          "start": 0,
          "end": 7,
          "expression": {
            "type": "TaggedTemplateExpression",
            "start": 0,
            "end": 6,
            "tag": { "type": "Identifier", "start": 0, "end": 3, "name": "tag" },
            "quasi": {
              "type": "TemplateLiteral",
              "start": 3,
              "end": 6,
              "quasis": [
                {
                  "type": "TemplateElement",
                  "start": 4,
                  "end": 5,
                  "tail": true,
                  "value": { "raw": "x", "cooked": "x" },
                },
              ],
              "expressions": [],
            },
          },
        },
      ],
    },
    "comments": [],
    "diagnostics": [],
  }
  @exprcheck.verify_snapshot(result, expected)
}
