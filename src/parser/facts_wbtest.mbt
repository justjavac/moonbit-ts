///|
test "grouped target facts remain independent of AST parenthesis retention" {
  for preserve_parens in [true, false] {
    let source = @source.SourceText(
      b"(a)",
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    let scanner = @lexer.Scanner(source)
    let builder = @ast.Builder(source)
    let context : Context = {
      scanner,
      builder,
      diagnostics: [],
      scratch: [],
      quasi_scratch: [],
      source_type: Script,
      lang: JavaScript,
      resource_management: Disabled,
      source_phase: Disabled,
      deferred_imports: Disabled,
      import_assertions: Disabled,
      preserve_parens,
      max_depth: 32,
      max_scratch: 1_000_000,
      max_steps: 100,
      depth: 0,
      steps: 0,
      functions: 0,
      new_target: false,
      super_property: false,
      super_call: false,
      await_context: false,
      yield_context: false,
      in_parameters: false,
      class_initializer: None,
      in_namespace: false,
      lexical_accounted: 0UL,
      checkpoint_nonce: 0UL,
      active_checkpoints: None,
      rejected_arrows: None,
      arrow_rejection_count: 0,
      loops: 0,
      switches: 0,
      label_base: 0,
      labels: [],
      legacy_directives: [],
      parameter_scratch: [],
      parameter_slots: [],
      class_private_slots: [],
      groups: [],
      rest_commas: [],
      cover_errors: [],
      strict: false,
      current: scanner.next(),
    }
    let expression = context.expression(1)
    assert_true((expression.facts & FACT_ASSIGNABLE) != 0U)
    assert_true((expression.facts & FACT_GROUPED) != 0U)
    let root = builder.program(builder.list([expression.id]), {
      start: 0,
      end: 3,
    })
    let tree = builder.finish(root)
    tree.validate()
    assert_eq(
      tree.kind(expression.id),
      if preserve_parens {
        ParenthesizedExpression
      } else {
        Identifier
      },
    )
    assert_eq(context.current.kind, Eof)
    assert_eq(context.diagnostics.length(), 0)
  }
}
