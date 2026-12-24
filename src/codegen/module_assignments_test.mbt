///|
test "module assignments print require and qualified names with comments in both layouts" {
  for
    (bytes, source_type) in [
      (
        b"import X = require(/* module */'pkg'); export import type Item = X.Inner; export = X;",
        @parser.SourceType::Module,
      ),
      (
        b"import X = require('pkg'); export = (X as object);",
        @parser.SourceType::CommonJs,
      ),
    ] {
    let text = @source.SourceText(
      bytes,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    let parsed = @parser.parse(text, lang=TypeScript, source_type~)
    assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
    for compact in [false, true] {
      let output = @codegen.print(
        parsed.tree,
        compact~,
        comments=parsed.comments(),
      )
      let again = @parser.parse(
        text.revise(output).unwrap(),
        lang=TypeScript,
        source_type~,
      )
      assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
      @exprcheck.verify_round_trip(parsed, again)
      assert_eq(
        @codegen.print(again.tree, compact~, comments=again.comments()),
        output,
      )
    }
  }
}
