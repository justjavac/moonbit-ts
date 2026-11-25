///|
test "module extension diagnostics append stable identities with useful native messages" {
  for
    (code, id) in [
      (@diagnostics.Code::UnsupportedModuleExtension, 1069U),
      (InvalidSourceImportSpecifier, 1070U),
      (InvalidDeferredImportSpecifier, 1071U),
    ] {
    assert_eq(code.id(), id)
    let diagnostic = @diagnostics.Diagnostic(code, { start: 7, end: 13, })
    assert_eq(diagnostic.span.start, 7)
    assert_eq(diagnostic.severity, @diagnostics.Severity::Error)
    assert_true(diagnostic.message().length() > 20)
  }
  assert_eq(@diagnostics.SCHEMA_VERSION, 27U)
}
