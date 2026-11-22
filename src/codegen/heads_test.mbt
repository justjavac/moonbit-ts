///|
test "for binding assignment and async heads print without losing pattern or lookahead grouping" {
  let sources : Array[Bytes] = [
    b"for(let [a,,...r] of xs){}", b"for(const {[k]:a} in src){}", b"for(var [a]=source;a;a++){break;}",
    b"for([a,...r] of xs){}", b"for({x:a} in src){}", b"for(let {[(a,b)]:x} of src){}",
    b"for(var {a=1,...r} in src){}", b"for(const [a]=src;;){break;}", b"for await(const [a] of xs){}",
    b"async function f(){for await(let [a] of xs){return a;}}", b"const f=async()=>{for await(async of xs){}};",
    b"const o={async m(){for await({x:a} of super.values){return a;}}};",
  ]
  for bytes in sources {
    let input = source(bytes)
    for preserve_parens in [false, true] {
      let result = @parser.parse(input, lang=JavaScript, preserve_parens~)
      assert_false(
        result.has_errors(),
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      for compact in [false, true] {
        let output = @codegen.print(result.tree, compact~)
        let again = @parser.parse(
          input.revise(output).unwrap(),
          lang=JavaScript,
          preserve_parens~,
        )
        assert_false(
          again.has_errors(),
          msg="\{Repr(bytes)} output=\{Repr(output)} \{Repr(again.diagnostics())}",
        )
        assert_eq(again.tree.node_count(), result.tree.node_count())
        assert_eq(@codegen.print(again.tree, compact~), output)
      }
    }
  }
}
