///|
test "complete static snapshot checks direct body order fields spans and identifier roles" {
  let bytes = b"class C{static{x;}static{}}"
  let source = @source.SourceText(
    bytes,
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(
    source,
    lang=JavaScript,
    source_type=Script,
    preserve_parens=true,
  )
  assert_eq(bytes.length(), 27)
  let snapshot : Json = {
    "program": {
      "type": "Program",
      "start": 0,
      "end": 27,
      "sourceType": "script",
      "hashbang": null,
      "body": [
        {
          "type": "ClassDeclaration",
          "start": 0,
          "end": 27,
          "decorators": [],
          "id": { "type": "Identifier", "start": 6, "end": 7, "name": "C" },
          "superClass": null,
          "body": {
            "type": "ClassBody",
            "start": 7,
            "end": 27,
            "body": [
              {
                "type": "StaticBlock",
                "start": 8,
                "end": 18,
                "body": [
                  {
                    "type": "ExpressionStatement",
                    "start": 15,
                    "end": 17,
                    "expression": {
                      "type": "Identifier",
                      "start": 15,
                      "end": 16,
                      "name": "x",
                    },
                  },
                ],
              },
              { "type": "StaticBlock", "start": 18, "end": 26, "body": [] },
            ],
          },
        },
      ],
    },
    "comments": [],
    "diagnostics": [],
  }
  @exprcheck.verify_statement_snapshot(parsed, snapshot)
}
