///|
test "switch and try catch finally accept clauses and ordinary jump statements" {
  let result = @parser.parse(
    input(
      b"switch(x){case 0:break;default:debugger;}try{x;}catch(e){throw e;}finally{debugger;}",
    ),
    lang=JavaScript,
  )
  assert_false(result.has_errors())
  assert_eq(result.tree.child_count(result.tree.root()), 2)
  result.tree.validate()
}

///|
test "chained iteration labels and plain block labels resolve local jumps" {
  let result = @parser.parse(
    input(
      b"outer:inner:while(x){continue outer;break inner;}block:{break block;}",
    ),
    lang=JavaScript,
  )
  assert_false(result.has_errors())
  assert_eq(result.tree.child_count(result.tree.root()), 2)
  result.tree.validate()
}

///|
test "sloppy with accepts a single statement and its nearest else" {
  let result = @parser.parse(
    input(b"with(obj)if(x)y;else z;"),
    lang=JavaScript,
    source_type=Script,
  )
  assert_false(result.has_errors())
  assert_eq(result.tree.child_count(result.tree.root()), 1)
  result.tree.validate()
}
