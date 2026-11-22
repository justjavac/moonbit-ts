///|
test "pattern output keeps defaults expression islands holes keys and target roles" {
  let sources : Array[Bytes] = [
    b"[a,b=1,...rest]=source;", b"({a,b:c=1,[key]:d,...rest}=source);", b"var [a=1,...{b}]=source;",
    b"let [,,]=source;", b"const {\\u0061=b,k:\\u0063,...\\u0072}=d;", b"[(a),...(obj.x)]=xs;",
    b"({a:(b)=1}=src);", b"[{a:[b=({value:x}),,...rest]}]=source;", b"try{}catch([e,...r]){e;}try{}catch({message:msg}){msg;}",
    b"/* lead */let {a=1,/* gap */b:[c,...rest]}=input;\r\n", b"for([{[key]:obj.x=left in right},...rest]=source;;);",
  ]
  for bytes in sources {
    let source = @source.SourceText(
      bytes,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    for preserve in [false, true] {
      let result = @parser.parse(
        source,
        lang=JavaScript,
        source_type=Script,
        preserve_parens=preserve,
      )
      assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
      for compact in [false, true] {
        let output = @codegen.print(
          result.tree,
          comments=result.comments(),
          compact~,
        )
        let again = @parser.parse(
          source.revise(output).unwrap(),
          lang=JavaScript,
          source_type=Script,
          preserve_parens=preserve,
        )
        assert_false(
          again.has_errors(),
          msg="\{Repr(bytes)} output=\{Repr(output)} \{Repr(again.diagnostics())}",
        )
        again.tree.validate()
        assert_eq(
          again.tree.node_count(),
          result.tree.node_count(),
          msg="\{Repr(bytes)}",
        )
        assert_eq(again.comments().length(), result.comments().length())
        assert_eq(
          @codegen.print(again.tree, comments=again.comments(), compact~),
          output,
        )
        for index in 0..<result.tree.node_count() {
          let id = @ast.NodeId::from_index(index).unwrap()
          assert_eq(again.tree.kind(id), result.tree.kind(id))
          if result.tree.kind(id) == Identifier {
            assert_eq(
              again.tree.identifier_role(id),
              result.tree.identifier_role(id),
            )
          }
        }
      }
    }
  }
}
