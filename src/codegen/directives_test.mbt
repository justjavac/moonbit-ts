///|
test "printing omitted parentheses cannot turn a grouped string into use strict" {
  let source = @source.SourceText(
    b"(\"use strict\");with(obj);",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(
    source,
    lang=JavaScript,
    source_type=Script,
    preserve_parens=false,
  )
  assert_false(result.has_errors())
  let output = @codegen.print(result.tree, compact=true)
  let again = @parser.parse(
    source.revise(output).unwrap(),
    lang=JavaScript,
    source_type=Script,
    preserve_parens=false,
  )
  assert_false(again.has_errors())
  assert_postfix_tree(result.tree, again.tree)
}

///|
test "directive printer keeps raw escape and prologue termination in root and functions" {
  for
    bytes in [
      b"'a';('b');'use strict';with(obj);", b"'use\\x20strict';with(obj);", b";'use strict';with(obj);",
      b"{'use strict';with(obj);}", b"function f(){('use strict');with(obj);}", b"function f(){'use strict';return x;}",
      b"if(x)function f(){}else function g(){}L:function h(){}",
    ] {
    let source = @source.SourceText(
      bytes,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    for preserve_parens in [false, true] {
      let result = @parser.parse(
        source,
        lang=JavaScript,
        source_type=Script,
        preserve_parens~,
      )
      assert_false(result.has_errors())
      for compact in [false, true] {
        let output = @codegen.print(result.tree, compact~)
        let again = @parser.parse(
          source.revise(output).unwrap(),
          lang=JavaScript,
          source_type=Script,
          preserve_parens~,
        )
        assert_false(again.has_errors(), msg="\{Repr(output)}")
        assert_postfix_tree(result.tree, again.tree)
        assert_eq(@codegen.print(again.tree, compact~), output)
      }
    }
  }
}
