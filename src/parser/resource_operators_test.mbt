///|
test "using and await using keep binary keyword expression heads across goals and policies" {
  let sources : Array[Bytes] = [
    b"using in using;using instanceof ctor;", b"for(using in source){}for(using instanceof ctor;;){}",
    b"async function f(){await using in source;await using instanceof ctor;}", b"const f=async()=>{await using instanceof using;await using in using;};",
  ]
  let mut checks = 0
  for bytes in sources {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      for resource_management in [@parser.ResourceManagement::Disabled, Tc39V1] {
        let result = @parser.parse(
          input(bytes),
          lang=JavaScript,
          source_type~,
          resource_management~,
        )
        assert_false(
          result.has_errors(),
          msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
        )
        result.tree.validate()
        let mut operators = 0
        for index in 0..<result.tree.node_count() {
          let id = @ast.NodeId::from_index(index).unwrap()
          match result.tree.data(id) {
            BinaryExpression(_, _, operator) if operator is (In | Instanceof) =>
              operators += 1
            VariableStatement(kind, _) =>
              assert_false(kind is (Using | AwaitUsing))
            _ => ()
          }
        }
        assert_eq(operators, if bytes.has_prefix(b"for(") { 1 } else { 2 })
        checks += verify_expression_modes(
          bytes,
          source_type~,
          resource_management~,
        )
      }
    }
  }
  assert_eq(checks, 192)
  println(
    "resource-operator-heads sources=\{sources.length()} policies=\{checks}",
  )
}

///|
test "using lookahead still diagnoses contextual binding names and preserves reserved operator boundaries" {
  for
    (bytes, source_type) in [
      (b"{using let=src;}", @parser.SourceType::Script),
      (b"using await=src;", Module),
      (b"function* f(){using yield=src;}", Script),
      (b"async function f(){await using await=src;}", Script),
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type~,
      resource_management=Tc39V1,
    )
    assert_true(
      result.diagnostics().any(d => d.code == InvalidBindingIdentifier),
    )
    result.tree.validate()
  }
}
