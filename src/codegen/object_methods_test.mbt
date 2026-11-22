///|
test "method output round trips prefixes accessors super comments computed groups and roles" {
  let sources : Array[Bytes] = [
    b"const o={m(a){return a;}};", b"const o={get x(){return super.x;},set x(v){super.x=v;}};",
    b"const o={set x(v=1){this.x=v;},set y({x}){this.x=x;},set z([x]=[1]){this.x=x;}};",
    b"const o={async m(a){return await super.m(a);}};", b"const o={*m(a){yield;yield super.x;yield* super.values;}};",
    b"const o={async *m(a){yield await super.m(a);yield* values;}};", b"const o={async(){},get(){},set(){},async get(){},*set(){}};",
    b"const o={async async(){},*async(){},get async(){},set async(v){}};", b"const o={async [key](){},*[key](){},async *[key](){}};",
    b"const o={'m'(){},1(){},1n(){},if(){},super(){},await(){},yield(){}};", b"const o={[(a,b)](){return 1;},[(a,b)]:2};",
    b"const o={[x in y](){return x;}};", b"const o={m(a=super.x){return ()=>super.x;}};",
    b"const o={m({[super.x]:a}=super.x){return a;}};", b"const o={m(){return new super.Factory();}};",
    b"const o={m(){return new super[key]();}};", b"const o={m(){return super.m?.(1);}};",
    b"const o={m(){return super[key]?.();}};", b"const o={m(){return super.x?.y;}};",
    b"const o={m(){return super.m`tag`;}};", b"const o={m(){super.x=1;super.x++;--super[key];delete super.x;}};",
    b"const o={m(){return async()=>await super.x;}};", b"const o={m(a=()=>super.x){return a;}};",
    b"const o={m(){return { [super.x](){return super.y;} };}};", b"const o={m(){function f(){return new.target;}return ()=>super.x;}};",
    b"const o={m(a=new.target){return ()=>new.target;}};", b"const o={m(a=1){('use strict');return a;}};",
    b"const o={__proto__(){},get __proto__(){},set __proto__(v){},__proto__:null};",
    b"const o={async \\u006d(){return await 1;},get \\u0078(){}};", b"const o={\\u0061sync(){},g\\u0065t(){},s\\u0065t(){}};",
    b"const o={get\nx(){},set/* line\n*/x(v){}};", b"const o={*/* line\n*/m(){yield 1;}};",
    b"async function f(){return {[await x](){return super.x;}};}", b"function* f(){return {[yield x](){return super.x;}};}",
    b"const f=(a={m(){return super.x;}})=>a;", b"const o={m(){async(a={m(){return super.x;}});return super.x;}};",
    b"/*lead*/const o={async/*a*/ * /*b*/ m/*c*/(/*d*/a=super.x){/*e*/return await super.m(a);},get//g\nx(){return super.x;},set/*s*/x(v){super.x=v;}};//tail\n",
    b"const o={m(){return super[super.x];}};",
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
            msg="\{Repr(output)}",
          )
          assert_eq(again.comments().length(), result.comments().length())
          assert_eq(
            @codegen.print(again.tree, comments=again.comments(), compact~),
            output,
          )
          for index in 0..<result.tree.node_count() {
            let id = @ast.NodeId::from_index(index).unwrap()
            assert_eq(again.tree.kind(id), result.tree.kind(id))
            assert_eq(again.tree.flags(id), result.tree.flags(id))
            assert_eq(again.tree.child_count(id), result.tree.child_count(id))
            match result.tree.data(id) {
              Identifier(_) => {
                assert_eq(
                  again.tree.identifier_role(id),
                  result.tree.identifier_role(id),
                )
                assert_eq(again.tree.raw_text(id), result.tree.raw_text(id))
              }
              ObjectProperty(_, _, kind, is_method, shorthand, computed) => {
                guard again.tree.data(id)
                  is ObjectProperty(
                    _,
                    _,
                    other_kind,
                    other_method,
                    other_shorthand,
                    other_computed,
                  ) else {
                  fail("property kind changed")
                }
                assert_eq(
                  (other_kind, other_method, other_shorthand, other_computed),
                  (kind, is_method, shorthand, computed),
                )
              }
              _ => ()
            }
          }
          round_trips += 1
        }
      }
    }
  }
  assert_eq(round_trips, sources.length() * 12)
  println(
    "object-method-printer sources=\{sources.length()} round-trips=\{round_trips}",
  )
}

///|
test "method printer rejects inconsistent builder accessor function and shorthand roles" {
  for mode in 0..<9 {
    let input = source(b"x v")
    let span : @source.Span = { start: 0, end: 3, }
    let builder = @ast.Builder(input)
    let key = builder.identifier({ start: 0, end: 1, }, role=Name)
    let parameter = builder.identifier({ start: 2, end: 3, }, role=Binding)
    let empty = builder.list([])
    let parameters = match mode {
      1 => builder.list([parameter])
      2 => builder.list([builder.rest_element(parameter, span)])
      _ => empty
    }
    let body = builder.block(empty, span)
    let value = builder.function_expression(
      if mode == 4 {
        Some(key)
      } else {
        None
      },
      parameters,
      body,
      span,
      flags=if mode == 5 { @ast.ASYNC } else { 0U },
      type_parameters=if mode == 6 { builder.list([key]) } else { empty },
      return_type?=if mode == 7 { Some(key) } else { None },
    )
    let property = builder.property(
      key,
      value,
      span,
      kind=if mode is (0 | 1 | 3 | 5) {
        Get
      } else if mode == 2 {
        Set
      } else {
        Init
      },
      is_method=mode is (0 | 4 | 6 | 7 | 8),
      shorthand=mode is (3 | 8),
    )
    let object_node = builder.object_expression(builder.list([property]), span)
    let statement = builder.expression_statement(object_node, span)
    let tree = builder.finish(
      builder.program(builder.statement_list([statement]), span),
    )
    tree.validate()
    expect_print_error(tree)
  }
}
