///|
test "static and private declaration diagnostics append stable identities" {
  assert_eq(@diagnostics.SCHEMA_VERSION, 23U)
  assert_eq(@diagnostics.Code::DuplicateConstructor.id(), 1055U)
  let messages : Map[String, Unit] = Map([])
  for
    (code, id) in [
      (@diagnostics.Code::DuplicatePrivateName, 1056U),
      (InvalidStaticArguments, 1057U),
      (InvalidStaticAwait, 1058U),
      (InvalidStaticReturn, 1059U),
    ] {
    let span : @source.Span = { start: 3, end: 14, }
    let diagnostic = @diagnostics.Diagnostic(code, span)
    assert_eq(diagnostic.code.id(), id)
    assert_eq(diagnostic.span, span)
    let message = diagnostic.message()
    assert_false(message.is_empty())
    assert_false(messages.contains(message))
    messages[message] = ()
  }
}

///|
test "diagnostics preserve byte spans and copy mutable parameter scratch" {
  let parameters : Array[@diagnostics.Parameter] = [Text("semicolon")]
  let diagnostic = @diagnostics.Diagnostic(
    ExpectedToken,
    { start: 3, end: 3, },
    parameters~,
  )
  parameters[0] = Text("changed")
  assert_eq(diagnostic.code.id(), 1002U)
  assert_eq(diagnostic.parameters()[0], Text("semicolon"))
  assert_eq(diagnostic.message(), "Expected semicolon.")
  json_inspect(diagnostic, content={
    "code": 1002,
    "severity": "error",
    "span": { "start": 3, "end": 3 },
    "parameters": [["Text", "semicolon"]],
  })
}

///|
test "numeric diagnostics preserve existing stable identities" {
  assert_eq(@diagnostics.SCHEMA_VERSION, 23U)
  assert_eq(@diagnostics.Code::InvalidIdentifier.id(), 1009U)
  assert_eq(@diagnostics.Code::InvalidIdentifierEscape.id(), 1010U)
  let diagnostic = @diagnostics.Diagnostic(InvalidNumber, { start: 3, end: 9, })
  assert_eq(diagnostic.code.id(), 1011U)
  assert_eq(
    diagnostic.message(),
    "Invalid numeric literal spelling or strict-mode legacy form.",
  )
}

///|
test "class method errors append stable identities and distinct constructor and name messages" {
  assert_eq(@diagnostics.Code::InvalidFieldArguments.id(), 1052U)
  let span : @source.Span = { start: 3, end: 14, }
  for
    (code, id, message) in [
      (
        @diagnostics.Code::InvalidClassMethod,
        1053U,
        "Invalid class method name.",
      ),
      (
        InvalidConstructor,
        1054U,
        "A constructor cannot be async, a generator or an accessor.",
      ),
      (
        DuplicateConstructor,
        1055U,
        "A class cannot declare more than one constructor.",
      ),
    ] {
    let diagnostic = @diagnostics.Diagnostic(code, span)
    assert_eq(diagnostic.code.id(), id)
    assert_eq(diagnostic.span, span)
    assert_eq(diagnostic.message(), message)
  }
}

///|
test "string escape diagnostics add a stable identity without renumbering errors" {
  assert_eq(@diagnostics.Code::InvalidNumber.id(), 1011U)
  assert_eq(@diagnostics.Code::UnterminatedString.id(), 1005U)
  let diagnostic = @diagnostics.Diagnostic(InvalidStringEscape, {
    start: 1,
    end: 3,
  })
  assert_eq(diagnostic.code.id(), 1012U)
  assert_eq(
    diagnostic.message(),
    "Invalid escape sequence or strict-mode legacy escape.",
  )
}

///|
test "regexp diagnostics retain the earlier lexical identities" {
  assert_eq(@diagnostics.Code::InvalidStringEscape.id(), 1012U)
  assert_eq(@diagnostics.Code::UnterminatedRegExp.id(), 1013U)
  assert_eq(@diagnostics.Code::InvalidRegExpFlags.id(), 1014U)
  assert_eq(
    @diagnostics.Diagnostic(UnterminatedRegExp, { start: 0, end: 2, }).message(),
    "Unterminated regular expression literal.",
  )
}

///|
test "template EOF adds its stable diagnostic without changing regexp IDs" {
  assert_eq(@diagnostics.Code::InvalidRegExpFlags.id(), 1014U)
  let diagnostic = @diagnostics.Diagnostic(UnterminatedTemplate, {
    start: 0,
    end: 3,
  })
  assert_eq(diagnostic.code.id(), 1015U)
  assert_eq(diagnostic.message(), "Unterminated template literal.")
}

///|
test "JSX text diagnostics preserve template and encoding identities" {
  assert_eq(@diagnostics.Code::UnterminatedTemplate.id(), 1015U)
  assert_eq(@diagnostics.Code::InvalidUtf8.id(), 1006U)
  let diagnostic = @diagnostics.Diagnostic(InvalidJsxText, { start: 0, end: 1, })
  assert_eq(diagnostic.code.id(), 1016U)
  assert_eq(diagnostic.message(), "Unescaped closing delimiter in JSX text.")
}

///|
test "operator diagnostics append stable identities and distinct messages" {
  let codes = [
    (@diagnostics.Code::InvalidAssignmentTarget, 1017U),
    (InvalidExponentiation, 1018U),
    (InvalidNullishMix, 1019U),
    (InvalidDelete, 1020U),
    (InvalidEscapedOperator, 1021U),
    (InvalidOptionalChain, 1022U),
    (InvalidNewCallee, 1023U),
    (InvalidImportCall, 1024U),
    (InvalidMetaProperty, 1025U),
    (InvalidPrivateName, 1026U),
    (InvalidObjectProperty, 1027U),
    (DuplicateProto, 1028U),
    (InvalidTemplateEscape, 1029U),
    (InvalidBindingIdentifier, 1030U),
    (MissingInitializer, 1031U),
    (InvalidForHead, 1032U),
    (InvalidJumpTarget, 1033U),
    (DuplicateLabel, 1034U),
    (LineTerminatorAfterThrow, 1035U),
    (DuplicateDefault, 1036U),
    (StrictWith, 1037U),
    (InvalidTry, 1038U),
    (DuplicateParameter, 1039U),
    (InvalidParameter, 1040U),
    (StrictNonSimpleParameters, 1041U),
    (LineTerminatorBeforeArrow, 1042U),
    (AwaitInParameters, 1043U),
    (YieldInParameters, 1044U),
    (InvalidAccessorParameters, 1045U),
    (InvalidSuperExpression, 1046U),
    (InvalidSuperProperty, 1047U),
    (InvalidSuperCall, 1048U),
    (DuplicateBinding, 1049U),
    (InvalidResourceScope, 1050U),
    (InvalidClassField, 1051U),
    (InvalidFieldArguments, 1052U),
  ]
  let messages : Map[String, Unit] = Map([])
  for (code, expected) in codes {
    assert_eq(code.id(), expected)
    let message = @diagnostics.Diagnostic(code, { start: 1, end: 2, }).message()
    assert_true(message.length() > 0)
    assert_false(messages.contains(message))
    messages[message] = ()
  }
  assert_eq(@diagnostics.Code::InvalidJsxText.id(), 1016U)
}
