///|
/// Exercise the internal expression entry used by future for-header productions.
fn expression_prefix(
  bytes : BytesView,
  allow_in~ : Bool,
  preserve_parens~ : Bool = true,
  minimum~ : Int32 = 1,
) -> (@ast.Tree, Parsed, @lexer.Token, Array[@diagnostics.Diagnostic]) raise {
  let source = @source.SourceText(
    bytes,
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let scanner = @lexer.Scanner(source)
  let builder = @ast.Builder(source)
  let diagnostics : Array[@diagnostics.Diagnostic] = []
  let context : Context = {
    scanner,
    builder,
    diagnostics,
    scratch: [],
    quasi_scratch: [],
    source_type: Script,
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
  let expression = context.expression(minimum, allow_in~)
  assert_eq(context.depth, 0)
  assert_eq(context.scratch.length(), 0)
  assert_eq(context.quasi_scratch.length(), 0)
  let root = builder.program(builder.list([expression.id]), {
    start: 0,
    end: source.length(),
  })
  let tree = builder.finish(root)
  tree.validate()
  (tree, expression, context.current, diagnostics)
}

///|
test "NoIn stops only the outer operator and resumes permission inside grammar islands" {
  let cases : Array[(Bytes, Int32)] = [
    (b"a in b", 0),
    (b"a=b in c", 0),
    (b"a+=b in c", 0),
    (b"a,b in c", 0),
    (b"a?b in c:d in e", 1),
    (b"a?b?c:d in e:f in g", 1),
    (b"(a in b) in c", 1),
    (b"obj[a in b] in c", 1),
    (b"[a in b] in c", 1),
    (b"({x:a in b}) in c", 1),
    (b"f(a in b) in c", 1),
    (b"new C(a in b) in c", 1),
    (b"import(a in b) in c", 1),
    (b"tag`${a in b}` in c", 1),
    (b"a?b:(c in d) in e", 1),
  ]
  for (bytes, inner_count) in cases {
    for preserve_parens in [false, true] {
      for allow_in in [false, true] {
        let (tree, _, current, diagnostics) = expression_prefix(
          bytes,
          allow_in~,
          preserve_parens~,
        )
        assert_eq(diagnostics.length(), 0)
        assert_eq(current.kind, if allow_in { Eof } else { KwIn })
        let mut actual = 0
        for index in 0..<tree.node_count() {
          if tree.data(@ast.NodeId::from_index(index).unwrap())
            is BinaryExpression(_, _, In) {
            actual += 1
          }
        }
        assert_eq(actual, inner_count + (if allow_in { 1 } else { 0 }))
      }
    }
  }
}

///|
test "NoIn keeps consequent In but leaves the alternate outer token to its caller" {
  let (tree, expression, current, diagnostics) = expression_prefix(
    b"a?b in c:d in e",
    allow_in=false,
  )
  assert_eq(diagnostics.length(), 0)
  assert_eq(expression.start, 0)
  assert_eq(expression.end, 10)
  assert_eq(expression.facts, 0U)
  assert_eq(current.span, { start: 11, end: 13, })
  guard tree.data(expression.id)
    is ConditionalExpression(_, consequent, alternate) else {
    fail("expected conditional")
  }
  assert_true(tree.data(consequent) is BinaryExpression(_, _, In))
  assert_eq(tree.raw_text(alternate), b"d"[:])
}

///|
test "assignment entry leaves commas while sequence and conditional do not become targets" {
  let (tree, expression, current, diagnostics) = expression_prefix(
    b"a=b,c",
    allow_in=true,
    minimum=2,
  )
  assert_eq(current.kind, Comma)
  assert_eq(diagnostics.length(), 0)
  assert_eq(tree.kind(expression.id), AssignmentExpression)
  for bytes in [b"(a,b)", b"(a?b:c)"] {
    for preserve_parens in [false, true] {
      let (_, value, current, diagnostics) = expression_prefix(
        bytes,
        allow_in=true,
        preserve_parens~,
      )
      assert_eq(current.kind, Eof)
      assert_eq(diagnostics.length(), 0)
      assert_eq(value.facts & (FACT_ASSIGNABLE | FACT_IDENTIFIER), 0U)
      assert_true((value.facts & FACT_GROUPED) != 0U)
    }
  }
}

///|
test "a bare private name is rejected when NoIn prevents its brand check" {
  let (_, _, current, diagnostics) = expression_prefix(
    b"#x in obj",
    allow_in=false,
  )
  assert_eq(current.kind, KwIn)
  assert_eq(diagnostics.length(), 1)
  assert_eq(diagnostics[0].code, InvalidPrivateName)
  let (tree, expression, current, diagnostics) = expression_prefix(
    b"#x in obj",
    allow_in=true,
  )
  assert_eq(current.kind, Eof)
  assert_eq(diagnostics.length(), 0)
  assert_true(tree.data(expression.id) is BinaryExpression(_, _, In))
}
