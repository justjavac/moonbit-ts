///|
test "resource-management remains disabled for ordinary contextual using names" {
  let goals : Array[@parser.SourceType] = [Script, Module, CommonJs]
  for source_type in goals {
    for
      bytes in [
        b"using;using=1;using.x;({using:1});", b"var using=1;function using(using){return using;}",
        b"using\nvalue;for(using of values);", b"\\u0075sing=1;using(1);",
      ] {
      let source = input(bytes)
      let implicit = @parser.parse(source, lang=JavaScript, source_type~)
      let explicit = @parser.parse(
        source,
        lang=JavaScript,
        source_type~,
        resource_management=Disabled,
      )
      assert_false(implicit.has_errors(), msg="\{Repr(bytes)}")
      assert_false(explicit.has_errors())
      assert_eq(implicit.resource_management, Disabled)
      assert_eq(implicit.tree.node_count(), explicit.tree.node_count())
      implicit.tree.validate()
    }
    for
      bytes in [
        b"using x=resource;", b"{using x=resource;}", b"await using x=resource;",
      ] {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_true(result.has_errors(), msg="extension must not enter ES2025")
      assert_eq(result.resource_management, Disabled)
      result.tree.validate()
    }
  }
}

///|
test "TC39 v1 grammar preserves its option source and retained scanner tables" {
  let goals : Array[@parser.SourceType] = [Script, Module, CommonJs]
  for source_type in goals {
    let source = input(b"/* retained */using x=resource;")
    let result = @parser.parse(
      source,
      lang=JavaScript,
      source_type~,
      resource_management=Tc39V1,
      tokens=true,
    )
    assert_eq(result.resource_management, Tc39V1)
    assert_eq(result.source_type, source_type)
    assert_eq(result.source().bytes(), source.bytes())
    result.tree.validate()
    assert_true(result.tree.node_count() > 1)
    assert_true(result.tokens().length() > 0)
    assert_eq(result.comments().length(), 1)
    if source_type == Script {
      assert_eq(result.diagnostics().length(), 1)
      assert_eq(result.diagnostics()[0].code, InvalidResourceScope)
      assert_eq(source.slice(result.diagnostics()[0].span), Some(b"using"[:]))
    } else {
      assert_false(result.has_errors())
    }
  }
}

///|
test "externally constructed result preserves the selected extension contract" {
  let baseline = @parser.parse(input(b"using;"), lang=JavaScript)
  let copy = @parser.ParseResult::from_tree(
    baseline.tree,
    lang=JavaScript,
    resource_management=Tc39V1,
  )
  assert_eq(copy.resource_management, Tc39V1)
  assert_eq(baseline.resource_management, Disabled)
  assert_eq(copy.source().bytes(), baseline.source().bytes())
}
