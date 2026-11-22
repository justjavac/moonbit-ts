///|
test "successful native head corpus validates real resource kinds patterns and iteration counts" {
  assert_true(@frontend.head_resource_corpus(0) is None)
  assert_true(@frontend.head_resource_corpus(1025) is None)
  for groups in [1, 3, 16, 128] {
    let bytes = @frontend.head_resource_corpus(groups).unwrap()
    let source = @ts.SourceText(
      bytes,
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    for preserve_parens in [false, true] {
      for tokens in [false, true] {
        let result = @ts.parse(
          source,
          lang=JavaScript,
          resource_management=Tc39V1,
          preserve_parens~,
          tokens~,
        )
        assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
        result.tree.validate()
        let mut using_count = 0
        let mut await_using = 0
        let mut bindings = 0
        let mut patterns = 0
        let mut iterations = 0
        let mut awaited = 0
        for index in 0..<result.tree.node_count() {
          let id = @ts.NodeId::from_index(index).unwrap()
          match result.tree.data(id) {
            VariableStatement(Using, list) => {
              using_count += 1
              bindings += list.length()
            }
            VariableStatement(AwaitUsing, list) => {
              await_using += 1
              bindings += list.length()
            }
            ForOfStatement(_, _, _, is_await) => {
              iterations += 1
              if is_await {
                awaited += 1
              }
            }
            ArrayPattern(_) | ObjectPattern(_) => patterns += 1
            _ => ()
          }
        }
        assert_eq(using_count, groups * 12)
        assert_eq(await_using, groups * 4)
        assert_eq(bindings, groups * 81)
        assert_eq(patterns, groups * 16)
        assert_eq(iterations, groups * 13)
        assert_eq(awaited, groups * 5)
        assert_eq(
          result.tree.node_count(),
          groups * (if preserve_parens { 483 } else { 482 }) + 1,
        )
        assert_eq(result.resource_management, Tc39V1)
        let output = @ts.print(result.tree, comments=result.comments())
        let again = @ts.parse(
          source.revise(output).unwrap(),
          lang=JavaScript,
          resource_management=Tc39V1,
          preserve_parens~,
        )
        assert_false(again.has_errors())
        assert_eq(again.tree.node_count(), result.tree.node_count())
        println(
          "heads-corpus groups=\{groups} parens=\{preserve_parens} tokens=\{tokens} nodes=\{result.tree.node_count()} using=\{using_count} await-using=\{await_using} resources=\{bindings} for-of=\{iterations} for-await=\{awaited} patterns=\{patterns} bytes=\{bytes.length()}",
        )
      }
    }
  }
}

///|
test "head corpus remains an explicit extension under all three native source goals" {
  let bytes = @frontend.head_resource_corpus(1).unwrap()
  let source = @ts.SourceText(bytes, file_id=@ts.FileId::from_index(0).unwrap())
  for source_type in [@ts.SourceType::Script, Module, CommonJs] {
    let result = @ts.parse(
      source,
      lang=JavaScript,
      source_type~,
      resource_management=Tc39V1,
    )
    assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
    result.tree.validate()
    let disabled = @ts.parse(source, lang=JavaScript, source_type~)
    assert_true(disabled.has_errors())
    assert_eq(disabled.resource_management, Disabled)
    assert_false(disabled.diagnostics().any(d => d.code == InvalidAst))
    disabled.tree.validate()
  }
  let owner = @frontend.Retained(source, resource_management=Tc39V1)
  owner.load()
  assert_eq(
    owner.checksum(),
    Some(
      @frontend.checksum(
        @ts.parse(source, lang=JavaScript, resource_management=Tc39V1),
      ),
    ),
  )
  owner.release()
  assert_true(owner.checksum() is None)
}
