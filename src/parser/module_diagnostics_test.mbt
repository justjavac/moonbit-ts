///|
test "module version and phase diagnostics retain exact code byte interval and empty parameters" {
  let cases : Array[
    (
      Bytes,
      @parser.SourcePhaseImports,
      @parser.DeferredImports,
      @parser.ImportAssertions,
      @diagnostics.Code,
      Int32,
      Int32,
    ),
  ] = [
    (
      b"import.source('m');",
      Disabled,
      Disabled,
      Disabled,
      UnsupportedModuleExtension,
      7,
      13,
    ),
    (
      b"import.defer('m');",
      Disabled,
      Disabled,
      Disabled,
      UnsupportedModuleExtension,
      7,
      12,
    ),
    (
      b"import source local from 'm';",
      Disabled,
      Disabled,
      Disabled,
      UnsupportedModuleExtension,
      7,
      13,
    ),
    (
      b"import defer * as ns from 'm';",
      Disabled,
      Disabled,
      Disabled,
      UnsupportedModuleExtension,
      7,
      12,
    ),
    (
      b"import 'm' assert {};",
      Disabled,
      Disabled,
      Disabled,
      UnsupportedModuleExtension,
      11,
      17,
    ),
    (
      b"import.source('m',opts);",
      Tc39V1,
      Tc39V1,
      Legacy2021,
      InvalidImportCall,
      0,
      23,
    ),
    (
      b"import.source('m',);",
      Tc39V1,
      Tc39V1,
      Legacy2021,
      InvalidImportCall,
      0,
      19,
    ),
    (
      b"import source local,{} from 'm';",
      YukuV1,
      Tc39V1,
      Legacy2021,
      InvalidSourceImportSpecifier,
      7,
      13,
    ),
    (
      b"import defer local from 'm';",
      YukuV1,
      Tc39V1,
      Legacy2021,
      InvalidDeferredImportSpecifier,
      7,
      12,
    ),
  ]
  for
    (bytes, source_phase, deferred_imports, import_assertions, code, start, end) in cases {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_phase~,
      deferred_imports~,
      import_assertions~,
    )
    assert_eq(
      result.diagnostics().length(),
      1,
      msg="\{Repr(bytes)}: \{Repr(result.diagnostics())}",
    )
    assert_eq(result.diagnostics()[0].code, code)
    assert_eq(result.diagnostics()[0].span, @source.Span::{ start, end, })
    assert_true(result.diagnostics()[0].parameters().is_empty())
    result.tree.validate()
  }
  println("module-exact-diagnostics cases=9 byte-intervals=9")
}
