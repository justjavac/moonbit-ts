///|
/// Mutate generated grammar bytes while checking recovery storage and ownership.
pub fn mutations() -> Int32 raise {
  let goals : Array[@ts.SourceType] = [Script, Module, CommonJs]
  let mut state = 0x12b606U
  let mut checked = 0
  let cases = @stmtmodel.generate(
    0UL,
    source_type=Script,
    preserve_parens=false,
  )
  for index = 0; index < cases.length(); index = index + 13 {
    let case = cases[index]
    let source = @ts.SourceText(
      case.source,
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let kept = @ts.parse(
      source,
      lang=JavaScript,
      source_type=Script,
      preserve_parens=false,
    )
    assert_false(kept.has_errors())
    let output = @ts.print(kept.tree, comments=kept.comments(), compact=true)
    for _ in 0..<16 {
      state = state * 1664525U + 1013904223U
      let position = (state >> 16).reinterpret_as_int() % source.length()
      for mutation in 0..<3 {
        let bytes : Array[Byte] = []
        for at in 0..<case.source.length() {
          if at == position {
            if mutation == 0 {
              bytes.push(b'\xff')
            }
            if mutation == 2 {
              bytes.push(b'}')
              bytes.push(case.source[at])
            }
          } else {
            bytes.push(case.source[at])
          }
        }
        let revision = source.revise(Bytes::from_array(bytes[:])).unwrap()
        for goal in goals {
          for tokens in [false, true] {
            let result = @ts.parse(
              revision,
              lang=JavaScript,
              source_type=goal,
              tokens~,
              max_nodes=512,
              max_depth=32,
              max_work=8000,
            )
            result.tree.validate()
            assert_false(
              result
              .diagnostics()
              .any(diagnostic => diagnostic.code == InvalidAst),
              msg="\{case.name} position=\{position} mutation=\{mutation} bytes=\{Repr(revision.bytes())}",
            )
            for diagnostic in result.diagnostics() {
              assert_true(revision.slice(diagnostic.span) is Some(_))
            }
            assert_eq(result.source().bytes(), revision.bytes())
            checked += 1
          }
        }
      }
    }
    assert_eq(
      @ts.print(kept.tree, comments=kept.comments(), compact=true),
      output,
    )
    assert_eq(kept.source().bytes(), source.bytes())
  }
  checked
}
