///|
test "composite checkpoint restores an already consumed slash after contextual regexp rescan" {
  let mut rewinds = 0
  for bytes in [b"/x/;", b"/=a/;", b"/\xff/;"] {
    for source_type in [SourceType::Module, Script, CommonJs] {
      for preserve_parens in [false, true] {
        let context : Context = {
          ..statement_context(bytes, source_type~),
          preserve_parens,
        }
        let state = context.save_state()
        let tokens = context.scanner.tokens().to_owned()
        let comments = context.scanner.comments().to_owned()
        let lexical = context.scanner.diagnostics().length()
        let checkpoint = context.checkpoint()
        ignore(
          context.statement_list(
            in_block=false,
            0,
            modules=source_type == Module,
          ),
        )
        errdefer println(
          "consumed rescan source=\{Repr(bytes)} old-token=\{Repr(state.current)} lexer-position=\{context.scanner.position()} table-first=\{Repr(context.scanner.tokens()[0])}",
        )
        let work = context.steps
        let nonce = context.checkpoint_nonce
        context.rewind(checkpoint)
        same_parser_state(context, state)
        assert_eq(context.scanner.tokens(), tokens[:])
        assert_eq(context.scanner.comments(), comments[:])
        assert_eq(context.scanner.diagnostics().length(), lexical)
        assert_eq(context.steps, work)
        assert_eq(context.checkpoint_nonce, nonce)
        rewinds += 1
      }
    }
  }
  assert_eq(rewinds, 18)
  println("consumed-rescan-composite sources=3 goals=3 rewinds=18")
}
