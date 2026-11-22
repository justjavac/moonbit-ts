///|
test "declaration corpus contains real variable kinds roles and nested initializer lists" {
  for groups in [1, 3, 64] {
    let source = @ts.SourceText(
      @frontend.declaration_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    for tokens in [false, true] {
      let result = @ts.parse(source, lang=JavaScript, tokens~)
      assert_false(result.has_errors())
      let tree = result.tree
      assert_eq(tree.node_count(), groups * 49 + 1)
      assert_eq(tree.child_count(tree.root()), groups)
      let forms : Map[UInt32, Unit] = Map([])
      let mut bindings = 0
      for index in 0..<tree.node_count() {
        let id = @ts.NodeId::from_index(index).unwrap()
        match tree.data(id) {
          VariableStatement(kind, _) => forms[kind.id()] = ()
          Identifier(_) =>
            if tree.identifier_role(id) == Binding {
              bindings += 1
            }
          _ => ()
        }
      }
      assert_eq(forms.length(), 3)
      assert_eq(bindings, groups * 10)
      tree.validate()
      for compact in [false, true] {
        let output = @ts.print(tree, comments=result.comments(), compact~)
        let again = @ts.parse(source.revise(output).unwrap(), lang=JavaScript)
        assert_false(again.has_errors())
        assert_eq(again.tree.node_count(), tree.node_count())
        assert_eq(
          @ts.print(again.tree, comments=again.comments(), compact~),
          output,
        )
      }
    }
  }
  assert_true(@frontend.declaration_corpus(0) is None)
  assert_true(@frontend.declaration_corpus(1025) is None)
}

///|
test "native semantic observer distinguishes identifier roles with the same bytes and edges" {
  let source = @ts.SourceText(b"x;", file_id=@ts.FileId::from_index(0).unwrap())
  let roles : Array[@ts.IdentifierRole] = [Reference, Binding, Name]
  let hashes : Array[UInt64] = []
  for role in roles {
    let builder = @ts.Builder(source)
    let name = builder.identifier({ start: 0, end: 1, }, role~)
    let statement = builder.expression_statement(name, { start: 0, end: 2, })
    let root = builder.program(builder.statement_list([statement]), {
      start: 0,
      end: 2,
    })
    let tree = builder.finish(root)
    tree.validate()
    hashes.push(
      @frontend.checksum(@ts.ParseResult::from_tree(tree, lang=JavaScript)),
    )
  }
  for index in 0..<hashes.length() {
    for other in (index + 1)..<hashes.length() {
      assert_false(hashes[index] == hashes[other])
    }
  }
}
