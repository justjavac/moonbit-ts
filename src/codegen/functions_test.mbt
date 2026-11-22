///|
test "function output keeps postfix constructor directive parameter and comment grammar" {
  let sources : Array[Bytes] = [
    b"function f(a=1,b=a+1){return b;}", b"function f([a,,b=seed],{x:c},...rest){return c;}",
    b"function f(...[a=1,...tail]){return tail;}", b"function f(...{length}){return length;}",
    b"function f({a=1,[key]:value,...rest}={}){return value;}", b"function f(a=b in c){return a;}",
    b"function f(a=(b,c)){return a;}", b"function f(a=new.target){return a;}", b"const f=function(){};",
    b"const f=function named(a){return a;};", b"const f=function a(a=1){return a;};",
    b"const f=function(){}();", b"const f=function(){}.x;", b"const f=function(){}[key];",
    b"const f=function(){}`x${value}`;", b"const f=new function(a){return a;}(1);",
    b"const f=new function(){}.x(1);", b"const f=function(a=function(b=1){return b;}){return a();};",
    b"(function(){return 1;})();", b"(function(){}).x;", b"(function(){}`x`);", b"(function(){}()+value);",
    b"function f(a){('use strict');return a;}", b"/* lead */function f(/* p */a,{x}/* q */)/* body */{'use\\x20strict';return x;}// end\n",
  ]
  assert_eq(sources.length(), 24)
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
            assert_eq(again.tree.kind(id), result.tree.kind(id))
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
  assert_eq(round_trips, 288)
}

///|
test "bare function expression postfix output preserves existing parenthesis node counts" {
  let result = @parser.parse(
    source(b"const f=function(){}();"),
    lang=JavaScript,
  )
  assert_false(result.has_errors())
  let output = @codegen.print(result.tree, compact=true)
  assert_eq(output, b"const f=function(){}();")
  let again = @parser.parse(source(output), lang=JavaScript)
  assert_false(again.has_errors())
  assert_eq(again.tree.node_count(), result.tree.node_count())
  assert_false(@codegen.print(result.tree).is_empty())
}

///|
test "function expressions emit schema flags and reject invalid formal fragments" {
  for mode in 0..<6 {
    let builder = @ast.Builder(source(b"a 1"))
    let span : @source.Span = { start: 0, end: 3, }
    let name = builder.identifier({ start: 0, end: 1, }, role=Binding)
    let number = builder.number({ start: 2, end: 3, })
    let body = builder.block(builder.list([]), span)
    let rest = builder.rest_element(name, span)
    let member_target = builder.member_access(name, name, span)
    let bad_default = builder.assignment_pattern(member_target, number, span)
    let parameters = builder.list(
      match mode {
        1 => [rest, name]
        2 => [bad_default]
        3 => [number]
        _ => []
      },
    )
    let function = builder.function_expression(
      if mode == 4 {
        Some(number)
      } else {
        None
      },
      parameters,
      body,
      span,
      flags=@ast.ASYNC | @ast.GENERATOR,
      type_parameters=builder.list(if mode == 5 { [name] } else { [] }),
    )
    let statement = builder.expression_statement(function, span)
    let tree = builder.finish(
      builder.program(builder.statement_list([statement]), span),
    )
    tree.validate()
    if mode == 0 {
      assert_eq(@codegen.print(tree, compact=true), b"(async function*(){});")
    } else {
      expect_print_error(tree)
    }
  }
}
