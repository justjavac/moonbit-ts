///|
test "non async arrow await failure keeps independently specified statements and exact diagnostic" {
  let source = @source.SourceText(
    b"const execute = (promise) => {\n  await promise;\n};\n",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let expected : Json = {
    "type": "Program",
    "start": 0,
    "end": 51,
    "sourceType": "script",
    "hashbang": @json.null,
    "body": [
      {
        "type": "VariableDeclaration",
        "start": 0,
        "end": 50,
        "kind": "const",
        "declarations": [
          {
            "type": "VariableDeclarator",
            "start": 6,
            "end": 49,
            "id": {
              "type": "Identifier",
              "start": 6,
              "end": 13,
              "name": "execute",
            },
            "init": {
              "type": "ArrowFunctionExpression",
              "start": 16,
              "end": 49,
              "id": @json.null,
              "generator": false,
              "async": false,
              "expression": false,
              "params": [
                {
                  "type": "Identifier",
                  "start": 17,
                  "end": 24,
                  "name": "promise",
                },
              ],
              "body": {
                "type": "BlockStatement",
                "start": 29,
                "end": 49,
                "body": [
                  {
                    "type": "ExpressionStatement",
                    "start": 33,
                    "end": 38,
                    "expression": {
                      "type": "Identifier",
                      "start": 33,
                      "end": 38,
                      "name": "await",
                    },
                  },
                  {
                    "type": "ExpressionStatement",
                    "start": 39,
                    "end": 47,
                    "expression": {
                      "type": "Identifier",
                      "start": 39,
                      "end": 46,
                      "name": "promise",
                    },
                  },
                ],
              },
            },
          },
        ],
      },
    ],
  }
  let mut checks = 0
  for preserve_parens in [false, true] {
    for tokens in [false, true] {
      for comments in [@lexer.CommentPolicy::Collect, Skip] {
        let result = @parser.parse(
          source,
          lang=JavaScript,
          source_type=Script,
          preserve_parens~,
          tokens~,
          comments~,
        )
        @exprcheck.verify_recovery_program(result, expected)
        assert_eq(result.diagnostics().length(), 1)
        let diagnostic = result.diagnostics()[0]
        assert_eq(diagnostic.code.id(), 1002U)
        assert_eq(diagnostic.span, { start: 39, end: 46, })
        assert_eq(diagnostic.parameters().length(), 1)
        assert_eq(result.comments().length(), 0)
        assert_eq(result.tree.node_count(), 11)
        checks += 1
      }
    }
  }
  assert_eq(checks, 8)
  println(
    "function-recovery-full-ast sources=1 policies=\{checks} byte-diagnostic=39..46",
  )
}
