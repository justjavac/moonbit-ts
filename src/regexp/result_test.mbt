///|
test "regexp reason ids remain stable for parser diagnostic parameters" {
  let reasons : Array[@regexp.RegExpCode] = [
    InvalidUtf8,
    UnexpectedCharacter,
    InvalidGroup,
    UnterminatedGroup,
    UnterminatedClass,
    UnterminatedEscape,
    InvalidEscape,
    InvalidReference,
    InvalidQuantifier,
    QuantifierOutOfOrder,
    NothingToRepeat,
    InvalidRange,
    WorkLimit,
    DepthLimit,
    CaptureLimit,
    InvalidName,
    UnboundName,
    DuplicateName,
    InvalidModifiers,
    InvalidProperty,
    InvalidUnicodeSet,
    InvalidClassString,
    InvalidStringNegation,
    ScratchLimit,
  ]
  for index, reason in reasons {
    assert_eq(reason.id(), (index + 1).reinterpret_as_uint())
  }
}
