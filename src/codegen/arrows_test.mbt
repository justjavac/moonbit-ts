///|
test "arrow output preserves precedence bodies parameter roles comments and NoIn" {
  let sources : Array[Bytes] = [
    b"const f=x=>x;", b"const f=()=>{};", b"const f=()=>({x:1});", b"const f=()=>({x:1})+value;",
    b"const f=()=>({x:1})?yes:no;", b"const f=()=>({x:1}).x;", b"const f=()=>function(){};",
    b"const f=(a,b=1,...rest)=>{return a;};", b"const f=([a,,b=1],{x:y})=>y;", b"const f=(...[a=1,...tail])=>tail;",
    b"const f=({a=1,[key]:value,...rest}={})=>value;", b"const f=a=>b=>a+b;", b"const f=async x=>x;",
    b"const f=async (a,b=1)=>{return a;};", b"function f(){return (a=new.target)=>()=>new.target;}",
    b"const f=(a=()=>({x:1}))=>a;", b"const f=(a)=>{'use strict';return a;};", b"const f=(a=1)=>{('use strict');return a;};",
    b"(x=>x)(1);", b"(x=>x).name;", b"(x=>x)`text`;", b"new(x=>x)();", b"(x=>x)+value;",
    b"flag?(x=>x):(y=>y);", b"left=(x=>x),right=async y=>y;", b"for(let f=(a=1 in {})=>a;;)break;",
    b"for(let f=a=>(a in {});;)break;", b"for(f=(a=1 in {})=>a;;)break;", b"async\nx=>x;",
    b"/* lead */async /* a */(/* b */x,/* c */y)/* d */=>/* body */{return x;}// end\n",
    b"const f=()=>// body\nx;", b"const f=(/* newline\n*/x)=>x;",
  ]
  let mut round_trips = 0
  for bytes in sources {
    let input = source(bytes)
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      for preserve_parens in [false, true] {
        let result = @parser.parse(
          input,
          lang=JavaScript,
          source_type~,
          preserve_parens~,
        )
        assert_false(
          result.has_errors(),
          msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
        )
        for compact in [false, true] {
          let output = @codegen.print(
            result.tree,
            comments=result.comments(),
            compact~,
          )
          let again = @parser.parse(
            input.revise(output).unwrap(),
            lang=JavaScript,
            source_type~,
            preserve_parens~,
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
            assert_eq(
              again.tree.kind(id),
              result.tree.kind(id),
              msg="\{Repr(bytes)}",
            )
            assert_eq(again.tree.flags(id), result.tree.flags(id))
            assert_eq(again.tree.child_count(id), result.tree.child_count(id))
            if result.tree.kind(id) == Identifier {
              assert_eq(
                again.tree.identifier_role(id),
                result.tree.identifier_role(id),
              )
              assert_eq(again.tree.raw_text(id), result.tree.raw_text(id))
            }
          }
          round_trips += 1
        }
      }
    }
  }
  assert_eq(round_trips, 384)
}

///|
test "arrow printer validates reserved type fields and formal target classes" {
  for mode in 0..<4 {
    let builder = @ast.Builder(source(b"a{}"))
    let span : @source.Span = { start: 0, end: 3, }
    let name = builder.identifier({ start: 0, end: 1, }, role=Binding)
    let body = builder.block(builder.list([]), { start: 1, end: 3, })
    let return_type = if mode == 3 { Some(name) } else { None }
    let arrow = builder.arrow_function(
      builder.list(if mode == 1 { [body] } else { [name] }),
      body,
      span,
      expression_body=false,
      flags=@ast.ASYNC,
      type_parameters=builder.list(if mode == 2 { [name] } else { [] }),
      return_type?,
    )
    let tree = builder.finish(
      builder.program(
        builder.list([builder.expression_statement(arrow, span)]),
        span,
      ),
    )
    tree.validate()
    if mode == 0 {
      assert_eq(@codegen.print(tree, compact=true), b"async (a)=>{};")
    } else {
      expect_print_error(tree)
    }
  }
}
