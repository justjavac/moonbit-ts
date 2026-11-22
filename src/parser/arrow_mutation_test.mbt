///|
test "mutated arrow covers stop with owning valid results and bounded tables" {
  let seeds : Array[Bytes] = [
    b"const f=(a=1,{x:b},...rest)=>{return b;};", b"const f=async(a=()=>({x:1}))=>a;",
    b"async({x:a=1},[b,...rest]);", b"const f=(a=`x${/a/.test(x)?y:z}`)=>a;",
  ]
  let mutations : Array[Byte] = [0x00, 0x28, 0x29, 0x2f, 0x3d, 0x3e, 0xff]
  let mut checks = 0
  for seed in seeds {
    for offset in 0..<seed.length() {
      for byte in mutations {
        let changed = seed.to_array()
        changed[offset] = byte
        let source = input(Bytes::from_array(changed))
        for preserve_parens in [false, true] {
          let result = @parser.parse(
            source,
            lang=JavaScript,
            source_type=Script,
            preserve_parens~,
            tokens=true,
            max_nodes=512,
            max_work=4096,
            max_depth=48,
          )
          assert_false(
            result.diagnostics().any(d => d.code == InvalidAst),
            msg="seed=\{Repr(seed)} offset=\{offset} byte=\{byte} \{Repr(result.diagnostics())}",
          )
          result.tree.validate()
          assert_true(
            result.diagnostics().all(d => source.slice(d.span) is Some(_)),
          )
          assert_eq(result.source().bytes(), source.bytes())
          assert_true(result.tokens().length() <= source.length() + 1)
          checks += 1
        }
      }
    }
  }
  assert_eq(checks, 1918)
}
