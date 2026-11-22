///|
test "complete ordinary pattern heads and permitted for await preserve fields and policies" {
  let sources : Array[Bytes] = [
    b"for(let [a,,...r] of xs){}", b"for(const {[k]:a} in src){}", b"for(var [a]=source;a;a++){break;}",
    b"for([a,...r] of xs){}", b"for({x:a} in src){}", b"for(let {[(a,b)]:x} of src){}",
    b"for(var {a=1,...r} in src){}", b"for(const [a]=src;;){break;}",
  ]
  let mut checks = 0
  for bytes in sources {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_false(
        result.has_errors(),
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      checks += verify_expression_modes(bytes, source_type~)
    }
  }
  let awaited : Array[Bytes] = [
    b"async function f(){for await(let [a] of xs){return a;}}", b"const f=async()=>{for await(async of xs){}};",
    b"const o={async m(){for await({x:a} of super.values){return a;}}};", b"async function* f(){for await(const {x} of xs){yield x;}}",
  ]
  for bytes in awaited {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_false(
        result.has_errors(),
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      checks += verify_expression_modes(bytes, source_type~)
    }
  }
  assert_eq(checks, 288)
}

///|
test "for await rejects wrong function goal in classic and escaped await while patterns require correct head" {
  let invalid : Array[Bytes] = [
    b"for await(x of xs){}", b"function f(){for await(x of xs){}}", b"const f=()=>{for await(x of xs){}};",
    b"const o={m(){for await(x of xs){}}};", b"async function f(){for await(x in xs){}}",
    b"async function f(){for await(;;){}}", b"async function f(){for \\u0061wait(x of xs){}}",
    b"for(let [a];;);", b"for(var {x};;);", b"for(const [a];;);", b"for(([a]) of xs);",
    b"for(({a}) in xs);", b"for(var [a]=src in xs);", b"for(let {a}=src of xs);",
  ]
  for bytes in invalid {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_true(result.has_errors(), msg="\{Repr(bytes)}")
    ignore(verify_expression_modes(bytes, source_type=Script))
  }
  let bytes = b"for await(const [a] of xs){}"
  let result = @parser.parse(input(bytes), lang=JavaScript, source_type=Module)
  assert_false(result.has_errors())
  assert_true(
    result.tree.data(result.tree.child_at(result.tree.root(), 0))
    is ForOfStatement(_, _, _, true),
  )
}
