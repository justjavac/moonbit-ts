///|
test "complete head cross products preserve patterns labels NoIn and function boundaries" {
  let sources : Array[Bytes] = [
    b"outer:for(let [a,,...rest] of xs){continue outer;}", b"for(var {x:a=1,...rest} in xs){break;}",
    b"for(let [a=(b in c)]=src;test;){break;}", b"for(const {[(a,b)]:x}=src;;){}",
    b"for(let [a=b in c] of xs){}", b"for([a=b in c] of xs){}", b"for({[a in b]:x=(()=>({y:1}))()} in xs){}",
    b"function f({x},[a,,...r]){try{}catch({y:[b=1]}){for(let [v] of xs){return ()=>new.target;}}}",
    b"async function f(){outer:for await({x:a} of xs){try{}catch([v]){continue outer;}}}",
    b"async function* f(){for await(let [v] of xs){yield v;}for(var [v]=src;;){break;}}",
    b"const o={async m(a=super.x){for await({x:a} of super.values){return ()=>super.x;}},*n(){for(var [a=yield x] of xs){yield a;}}};",
    b"function outer(){try{}catch({[key in keys]:x=(()=>{return new.target;})()}){for(let [v] of xs){break;}}}",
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
        checks += verify_expression_modes(
          bytes,
          source_type~,
          resource_management~,
        )
      }
    }
  }
  assert_eq(checks, 576)
  println("complete-head-matrix sources=\{sources.length()} policies=\{checks}")
}

///|
test "Annex B head and function relaxations remain limited to sloppy ordinary forms" {
  let sloppy : Array[Bytes] = [
    b"if(x)function f({a},...r){for(let [v] of xs){return v;}}", b"label:function f({x}){try{}catch([v]){return v;}}",
    b"for(var value=()=>({x:1}) in values){if(x)function f([a]){return a;}}",
  ]
  let mut checks = 0
  for bytes in sloppy {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      for resource_management in [@parser.ResourceManagement::Disabled, Tc39V1] {
        let result = @parser.parse(
          input(bytes),
          lang=JavaScript,
          source_type~,
          resource_management~,
        )
        assert_eq(
          result.has_errors(),
          source_type == Module,
          msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
        )
        checks += verify_expression_modes(
          bytes,
          source_type~,
          resource_management~,
        )
      }
    }
  }
  for
    bytes in [
      b"if(x)async function f({a}){}", b"label:function* f([a]){}", b"while(x)function f({a}){}",
      b"if(x)using r=src;", b"label:using r=src;", b"for(var [a]=src in xs){}", b"for(let a=src in xs){}",
      b"for(var a=src of xs){}",
    ] {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        source_type~,
        resource_management=Tc39V1,
      )
      assert_true(result.has_errors(), msg="\{Repr(bytes)}")
      checks += verify_expression_modes(
        bytes,
        source_type~,
        resource_management=Tc39V1,
      )
    }
  }
  assert_eq(checks, 336)
}
