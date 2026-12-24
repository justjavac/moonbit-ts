///|
test "diagnostic output preserves warning severity number parameters and fallback" {
  let warning = @diagnostics.Diagnostic(
    ExpectedToken,
    { start: 0, end: 0, },
    severity=Warning,
    parameters=[Number(12)],
  )
  assert_eq(warning.message(), "Expected a token.")
  json_inspect(warning, content={
    "code": 1002,
    "severity": "warning",
    "span": { "start": 0, "end": 0 },
    "parameters": [["Number", 12]],
  })
  assert_eq(
    @diagnostics.Diagnostic(ExpectedToken, { start: 0, end: 0, }).message(),
    "Expected a token.",
  )
}

///|
test "all registered error messages and identities are available without a parser" {
  let cases : Array[(@diagnostics.Code, String)] = [
    (UnexpectedToken, "Unexpected token."),
    (ExpectedExpression, "Expected an expression."),
    (UnterminatedComment, "Unterminated block comment."),
    (UnterminatedString, "Unterminated string literal."),
    (InvalidUtf8, "Invalid UTF-8 source bytes."),
    (UnsupportedSyntax, "Syntax is not supported by this prototype."),
    (UnsupportedLanguage, "Language is not supported by this prototype."),
    (NodeBudgetExceeded, "AST node or payload budget exceeded."),
    (WorkBudgetExceeded, "Parser work or nesting budget exceeded."),
    (OutputBudgetExceeded, "Type erasure output byte budget exceeded."),
    (InvalidAst, "Invalid AST schema or node reference."),
    (InvalidIdentifier, "Invalid identifier spelling."),
    (InvalidIdentifierEscape, "Invalid Unicode escape in identifier."),
    (
      InvalidNumber,
      "Invalid numeric literal spelling or strict-mode legacy form.",
    ),
    (
      InvalidStringEscape,
      "Invalid escape sequence or strict-mode legacy escape.",
    ),
    (UnterminatedRegExp, "Unterminated regular expression literal."),
    (
      InvalidRegExpFlags,
      "Invalid, duplicate, or incompatible regular expression flags.",
    ),
    (UnterminatedTemplate, "Unterminated template literal."),
    (InvalidJsxText, "Unescaped closing delimiter in JSX text."),
  ]
  let seen : Map[UInt32, Unit] = Map([])
  for (code, expected) in cases {
    let diagnostic = @diagnostics.Diagnostic(code, { start: 3, end: 5, })
    assert_eq(diagnostic.message(), expected)
    assert_false(seen.contains(code.id()))
    seen[code.id()] = ()
    assert_eq(diagnostic.parameters().length(), 0)
  }
}
