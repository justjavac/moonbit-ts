///|
fn method_snapshot(
  kind~ : String = "method",
  computed~ : Bool = false,
  is_static~ : Bool = true,
  bigint~ : String = "1",
) -> Json {
  {
    "program": {
      "type": "Program",
      "start": 0,
      "end": 22,
      "sourceType": "script",
      "hashbang": @json.null,
      "body": [
        {
          "type": "ClassDeclaration",
          "start": 0,
          "end": 22,
          "decorators": [],
          "id": { "type": "Identifier", "start": 6, "end": 7, "name": "C" },
          "superClass": @json.null,
          "body": {
            "type": "ClassBody",
            "start": 7,
            "end": 22,
            "body": [
              {
                "type": "MethodDefinition",
                "start": 8,
                "end": 21,
                "decorators": [],
                "kind": kind,
                "computed": computed,
                "static": is_static,
                "key": {
                  "type": "Literal",
                  "start": 15,
                  "end": 17,
                  "raw": "1n",
                  "bigint": bigint,
                  "value": "(BigInt) 1n",
                },
                "value": {
                  "type": "FunctionExpression",
                  "start": 17,
                  "end": 21,
                  "id": @json.null,
                  "generator": false,
                  "async": false,
                  "params": [],
                  "expression": false,
                  "body": {
                    "type": "BlockStatement",
                    "start": 19,
                    "end": 21,
                    "body": [],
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
test "independent class method reference checks kind static computed and decimal BigInt fields" {
  let parsed = function_source(b"class C{static 1n(){}}")
  assert_false(parsed.has_errors())
  @exprcheck.verify_statement_snapshot(parsed, method_snapshot())
  for
    expected in [
      method_snapshot(kind="get"),
      method_snapshot(computed=true),
      method_snapshot(is_static=false),
      method_snapshot(bigint="2"),
    ] {
    try @exprcheck.verify_statement_snapshot(parsed, expected) catch {
      _ => ()
    } noraise {
      _ => fail("method reference metadata mismatch was discarded")
    }
  }
}
