///|
test "suspension output round trips nullable delegate unary assignment NoIn comments and roles" {
  let sources : Array[Bytes] = [
    b"async function f(a){return await a;}", b"const f=async function g(a){return await a;};",
    b"function* f(a){yield;yield a;return yield* values;}", b"const f=function* g(){yield 1;};",
    b"async function* f(a){yield await a;yield* values;}", b"const f=async function*(){return await (yield 1);};",
    b"const f=async a=>await a;", b"const f=async ()=>{return await value;};", b"function* f(){yield\nx;yield* values;}",
    b"function* f(){yield/* newline\n*/x;yield*\nvalues;}", b"async function f(){return await/* line\n*/x;}",
    b"function/* line\n*/* f(){yield 1;}", b"async\nfunction f(){return 1;}", b"function* f(a=1,{x},...[r]){yield a;yield r;return x;}",
    b"async function f(a=1,{x},...[r]){return await x;}", b"async function* f(a=1,[b=2],{x},...r){yield await b;return await x;}",
    b"async function f(){const a=(await v)**2;return 2**await v;}", b"function* f(){const a=(yield x)**2;return 2**(yield x);}",
    b"function* f(){(yield x).a;(yield x)(1);(yield x)?.a;(yield x)`t`;new (yield x)();}",
    b"async function f(){(await x).a;(await x)(1);(await x)?.a;(await x)`t`;new (await x)();}",
    b"function* f(){for(let a=(yield x in y);;){break;}}", b"function* f(){for(yield (x in y);;){break;}}",
    b"async function f(){for(let a=await (x in y);;){break;}}", b"const f=function*(){const a=yield 1?2:3;yield* (a,b);return (yield,1);};",
    b"function* f(){yield yield yield* values;}", b"async function* f(){yield* await (yield value);}",
    b"const f=(x=async ()=>await value)=>x;", b"function* f(){async(a=(yield 1));}",
    b"async function f(){async(a=await x);}", b"function* f(){yield;yield,1;(yield)?x:y;}",
    b"function* f(){yield [1];yield\n[2];yield {x:1};yield\n{x:1;}}", b"/* lead */async/*a*/function* f(/*b*/x){yield/*c*/await/*d*/x;yield*/*e*/values;yield;//tail\n}",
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
            msg="\{Repr(bytes)} output=\{Repr(output)}",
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
            match result.tree.data(id) {
              Identifier(_) => {
                assert_eq(
                  again.tree.identifier_role(id),
                  result.tree.identifier_role(id),
                )
                assert_eq(again.tree.raw_text(id), result.tree.raw_text(id))
              }
              AwaitExpression(argument) =>
                assert_eq(again.tree.data(id), AwaitExpression(argument))
              YieldExpression(argument, delegate) =>
                assert_eq(
                  again.tree.data(id),
                  YieldExpression(argument, delegate),
                )
              BinaryExpression(_, _, operator)
              | LogicalExpression(_, _, operator)
              | AssignmentExpression(_, _, operator)
              | UnaryExpression(_, operator) => {
                let other = match again.tree.data(id) {
                  BinaryExpression(_, _, value)
                  | LogicalExpression(_, _, value)
                  | AssignmentExpression(_, _, value)
                  | UnaryExpression(_, value) => value
                  _ => fail("operator shape changed")
                }
                assert_eq(other, operator)
              }
              _ => ()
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
test "printer restores an await exponentiation base for direct builder AST" {
  let input = source(b"f")
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(input)
  let name = builder.identifier(span, role=Binding)
  let value = builder.identifier(span)
  let awaited = builder.await_expression(value, span)
  let power = builder.binary(awaited, value, Exponent, span)
  let returned = builder.return_statement(Some(power), span)
  let body = builder.block(builder.list([returned]), span)
  let function = builder.function_declaration(
    Some(name),
    builder.list([]),
    body,
    span,
    flags=@ast.ASYNC,
  )
  let tree = builder.finish(builder.program(builder.list([function]), span))
  tree.validate()
  let output = @codegen.print(tree, compact=true)
  assert_eq(output, b"async function f(){return (await f)**f;}")
  let result = @parser.parse(input.revise(output).unwrap(), lang=JavaScript)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  result.tree.validate()
}
