///|
test "native module diagnostics append stable identities and meaningful messages" {
  for
    (code, id) in [
      (@diagnostics.Code::InvalidModuleContext, 1060U),
      (InvalidModuleSpecifier, 1061U),
      (InvalidImportSpecifier, 1062U),
      (InvalidImportAttribute, 1063U),
      (DuplicateImportAttribute, 1064U),
      (InvalidModuleExportName, 1065U),
    ] {
    assert_eq(code.id(), id)
    assert_true(
      @diagnostics.Diagnostic(code, { start: 0, end: 0, }).message().length() >
      20,
    )
  }
  assert_eq(@diagnostics.SCHEMA_VERSION, 29U)
  println("static-import-diagnostics stable-identities=6")
}
