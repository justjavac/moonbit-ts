///|
test "nested expression lists restore both scratch checkpoints and all depth frames" {
  let cases : Array[Bytes] = [
    b"f((a,b),[a,,...(c,d)],{x:(e,f),[g in h]:i},tag`a${j,k?l:m}`)", b"new C((a,b),{x:c},[`x${d}`])",
    b"({a:{b:[c,,]},...f((x,y))})", b"a?tag`x${[a,(b,c)]}`:f((d,e),{[(f,g)]:h})",
    b"f(a?b.:c,[d?e:],`${f?g:}`)",
  ]
  for bytes in cases {
    for preserve_parens in [false, true] {
      let source = @source.SourceText(
        bytes,
        file_id=@source.FileId::from_index(0).unwrap(),
      )
      let scanner = @lexer.Scanner(source, tokens=true)
      let builder = @ast.Builder(source)
      let sentinel = builder.error_node({ start: 0, end: 0, })
      let context : Context = {
        scanner,
        builder,
        diagnostics: [],
        scratch: [sentinel],
        quasi_scratch: [sentinel],
        source_type: Module,
        lang: JavaScript,
        resource_management: Disabled,
        source_phase: Disabled,
        deferred_imports: Disabled,
        import_assertions: Disabled,
        preserve_parens,
        max_depth: 64,
        max_scratch: 1_000_000,
        max_steps: 10000,
        depth: 0,
        steps: 0,
        functions: 0,
        new_target: false,
        super_property: false,
        super_call: false,
        await_context: true,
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
        strict: true,
        current: scanner.next(),
      }
      let expression = context.expression(1)
      assert_eq(context.current.kind, Eof)
      assert_eq(context.depth, 0)
      assert_eq(context.functions, 0)
      assert_eq(context.scratch, [sentinel])
      assert_eq(context.quasi_scratch, [sentinel])
      assert_true(context.steps >= scanner.tokens().length() - 1)
      assert_true(
        context.steps <= bytes.length() * 4 + 32,
        msg="source=\{Repr(bytes)} work=\{context.steps} length=\{bytes.length()}",
      )
      let root = builder.program(builder.list([expression.id]), {
        start: 0,
        end: source.length(),
      })
      builder.finish(root).validate()
    }
  }
}

///|
test "work charging is monotonic and a rejected charge never resets prior work" {
  let source = @source.SourceText(
    b"a",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let scanner = @lexer.Scanner(source)
  let context : Context = {
    scanner,
    builder: @ast.Builder(source),
    diagnostics: [],
    scratch: [],
    quasi_scratch: [],
    source_type: Module,
    lang: JavaScript,
    resource_management: Disabled,
    source_phase: Disabled,
    deferred_imports: Disabled,
    import_assertions: Disabled,
    preserve_parens: true,
    max_depth: 1,
    max_scratch: 1_000_000,
    max_steps: 5,
    depth: 0,
    steps: 0,
    functions: 0,
    new_target: false,
    super_property: false,
    super_call: false,
    await_context: true,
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
    strict: true,
    current: scanner.next(),
  }
  context.charge(4)
  for amount in [2, -1] {
    try context.charge(amount) catch {
      WorkLimit => ()
      _ => fail("ordinary charge returned a non-work limit")
    } noraise {
      _ => fail("invalid work charge accepted")
    }
    assert_eq(context.steps, 4)
  }
  context.charge(1)
  assert_eq(context.steps, 5)
  try context.charge(1) catch {
    WorkLimit => ()
    _ => fail("ordinary charge returned a non-work limit")
  } noraise {
    _ => fail("work limit ignored")
  }
  assert_eq(context.steps, 5)
  context.enter()
  try context.enter() catch {
    WorkLimit => ()
    _ => fail("ordinary depth returned a non-work limit")
  } noraise {
    _ => fail("depth limit ignored")
  }
  assert_eq(context.depth, 1)
  context.leave()
  assert_eq(context.depth, 0)
}
