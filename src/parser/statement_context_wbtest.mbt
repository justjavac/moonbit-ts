///|
fn statement_context(
  bytes : Bytes,
  source_type~ : SourceType = Module,
  max_depth~ : Int32 = 64,
) -> Context raise {
  let source = @source.SourceText(
    bytes,
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let scanner = @lexer.Scanner(source, tokens=true, max_checkpoints=max_depth)
  let builder = @ast.Builder(source, max_checkpoints=max_depth)
  let sentinel = builder.error_node({ start: 0, end: 0, })
  {
    scanner,
    builder,
    diagnostics: [],
    scratch: [sentinel],
    quasi_scratch: [sentinel],
    source_type,
    lang: JavaScript,
    resource_management: Disabled,
    source_phase: Disabled,
    deferred_imports: Disabled,
    import_assertions: Disabled,
    preserve_parens: true,
    max_depth,
    max_scratch: 1_000_000,
    max_steps: 10000,
    depth: 0,
    steps: 0,
    functions: 0,
    new_target: source_type == CommonJs,
    super_property: false,
    super_call: false,
    await_context: source_type == Module,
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
    strict: source_type == Module,
    current: scanner.next(),
  }
}

///|
test "block list leaves its closing brace and restores shared expression scratch" {
  let context = statement_context(b"a;{b;};f((c,d),[e,,],`${f}`)}tail;")
  let scratch = context.scratch[:].to_owned()
  let quasis = context.quasi_scratch[:].to_owned()
  let items = context.statement_list(in_block=true, 0)
  assert_eq(items.body.length(), 4)
  assert_eq(context.current.kind, RightBrace)
  assert_eq(context.depth, 0)
  assert_eq(context.scratch, scratch)
  assert_eq(context.quasi_scratch, quasis)
  assert_true(context.diagnostics.is_empty())
  context.advance()
  assert_eq(context.current.kind, Identifier)
  let remaining = context.statement_list(in_block=false, items.end)
  assert_eq(remaining.body.length(), 1)
  assert_eq(context.current.kind, Eof)
  assert_eq(context.scratch, scratch)
  assert_eq(context.quasi_scratch, quasis)
}

///|
test "base statement positions distinguish var from lexical and function declarations" {
  let cases = [
    (b"var x;", true),
    (b"let x=1;", false),
    (b"const x=1;", false),
    (b"function f(){}", false),
    (b"{let x=1;const y=2;function f(){}}", true),
    (b"x;", true),
    (b";", true),
  ]
  for (bytes, allowed) in cases {
    let context = statement_context(bytes)
    ignore(context.statement(declarations=false))
    assert_eq(context.current.kind, Eof)
    assert_eq(context.depth, 0)
    assert_eq(context.diagnostics.is_empty(), allowed)
    if !allowed {
      assert_eq(context.diagnostics.length(), 1)
      assert_eq(context.diagnostics[0].code, UnexpectedToken)
      assert_eq(context.diagnostics[0].span.start, 0)
    }
    let list_context = statement_context(bytes)
    ignore(list_context.statement(declarations=true))
    assert_true(list_context.diagnostics.is_empty())
    assert_eq(list_context.current.kind, Eof)
  }
}

///|
test "semicolon completion consumes explicit punctuation and leaves insertion boundaries" {
  let cases : Array[(Bytes, Int32, @lexer.TokenKind, Bool)] = [
    (b";x", 1, Identifier, true),
    (b"", 0, Eof, true),
    (b"}x", 0, RightBrace, true),
    (b"\nx", 0, Identifier, true),
    (b"/*\n*/x", 0, Identifier, true),
    (b"/* same line */x", 0, Identifier, false),
    (b"x", 0, Identifier, false),
    (b"\n;x", 2, Identifier, true),
  ]
  for (bytes, expected_end, kind, allowed) in cases {
    let context = statement_context(bytes)
    let before = context.current
    assert_eq(context.semicolon(0), expected_end)
    assert_eq(context.current.kind, kind)
    assert_eq(context.diagnostics.is_empty(), allowed)
    if before.kind != Semicolon {
      assert_eq(context.current, before)
      assert_eq(context.steps, 0)
    } else {
      assert_eq(context.steps, 1)
    }
  }
}
