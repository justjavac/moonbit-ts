///|
test "resource and complete head printing preserves all direct fields and lookahead" {
  let sources : Array[(Bytes, @parser.SourceType)] = [
    (b"{using x=src;}", Script),
    (b"{using x=src,y=f(x);}", Script),
    (b"using x=src;", Module),
    (b"using x=src;", CommonJs),
    (b"await using x=src;", Module),
    (b"async function f(){await using x=src;return x;}", Script),
    (b"const f=async()=>{await using x=src;return x;};", Script),
    (
      b"async function* f(){using x=src;yield x;await using y=src;yield y;}",
      Module,
    ),
    (b"for(using x=src;test;){break;}", Script),
    (b"for(using of=src;test;){break;}", Script),
    (b"for(using x of xs){}", Script),
    (b"for(await using x of xs){}", Module),
    (b"for await(using x of xs){}", Module),
    (b"for await(await using x of xs){}", Module),
    (b"for(using \\u006ff of xs){}", Script),
    (b"for(await using of of xs){}", Module),
    (b"for(using of xs){}", Script),
    (b"for((using) of xs){}", Script),
    (b"for((let)[0] in xs){}", Script),
    (b"for((let)[0].x in xs){}", Script),
    (b"for((let).x[0] in xs){}", Script),
    (b"for((let)[0] of xs){}", Script),
    (b"for await(async of xs){}", Module),
    (b"for((async) of xs){}", Script),
    (b"for(let {[(a,b)]:x} of xs){}", Script),
    (b"for([{x:a=1},...r] of xs){}", Script),
    (b"for(using x=(key in src);test;){break;}", Script),
    (b"for(using x=()=> (key in src);test;){break;}", Script),
    (b"switch(x){case 0:using y=src;break;default:using z=src;}", Script),
    (b"await using\nx=1;using\nx=2;await \\u0075sing;", Module),
    (
      b"/*lead*/async function f(){await/*a*/using/*b*/x=src;//line\nfor/*c*/await/*d*/(using/*e*/y of xs){/*f*/return y;}}//tail\n",
      Script,
    ),
    (
      b"const o={async m(){await using x=super.x;for await(using y of super.values){return ()=>super.x;}}};",
      Module,
    ),
  ]
  let mut round_trips = 0
  for (bytes, source_type) in sources {
    let input = source(bytes)
    for preserve_parens in [false, true] {
      for comments in [@lexer.CommentPolicy::Collect, Skip] {
        let result = @parser.parse(
          input,
          lang=JavaScript,
          source_type~,
          resource_management=Tc39V1,
          preserve_parens~,
          comments~,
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
            resource_management=Tc39V1,
            preserve_parens~,
            comments~,
          )
          assert_false(
            again.has_errors(),
            msg="\{Repr(bytes)} output=\{Repr(output)} \{Repr(again.diagnostics())}",
          )
          again.tree.validate()
          assert_postfix_tree(result.tree, again.tree)
          assert_eq(again.comments().length(), result.comments().length())
          assert_eq(
            @codegen.print(again.tree, comments=again.comments(), compact~),
            output,
          )
          round_trips += 1
        }
      }
    }
  }
  assert_eq(round_trips, 256)
  println(
    "heads-resource-printer sources=\{sources.length()} round-trips=\{round_trips}",
  )
}

///|
test "printer rejects structurally stored resource declarations in forbidden for heads" {
  let input = source(b"of xs{}")
  for is_in in [false, true] {
    let builder = @ast.Builder(input)
    let binding = builder.identifier({ start: 0, end: 2, }, role=Binding)
    let declaration = builder.declarator(binding, None, { start: 0, end: 2, })
    let left = builder.variables(Using, builder.list([declaration]), {
      start: 0,
      end: 2,
    })
    let right = builder.identifier({ start: 3, end: 5, })
    let body = builder.block(builder.list([]), { start: 5, end: 7, })
    let loop_node = if is_in {
      builder.for_in_statement(left, right, body, { start: 0, end: 7, })
    } else {
      builder.for_of_statement(left, right, body, { start: 0, end: 7, })
    }
    let tree = builder.finish(
      builder.program(builder.list([loop_node]), { start: 0, end: 7, }),
    )
    tree.validate()
    expect_print_error(tree)
  }
}
