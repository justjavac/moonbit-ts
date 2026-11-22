///|
test "dynamic native corpus constructs all promised nodes and output" {
  for groups in [1, 17, 128] {
    let bytes = @frontend.corpus(groups).unwrap()
    let source = @ts.SourceText(
      bytes,
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let result = @ts.parse(source, lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    result.tree.validate()
    assert_eq(result.tree.node_count(), groups * 23 + 1)
    assert_eq(result.comments().length(), groups + 1)
    let output = @ts.print(result.tree, comments=result.comments())
    let printed_source = source.revise(output).unwrap()
    let reparsed = @ts.parse(printed_source, lang=JavaScript)
    assert_false(reparsed.has_errors())
    assert_eq(@ts.print(reparsed.tree, comments=reparsed.comments()), output)
    let no_tokens = @ts.parse(source, lang=JavaScript)
    assert_false(@frontend.checksum(result) == @frontend.checksum(no_tokens))
  }
  assert_true(@frontend.corpus(0) is None)
  assert_true(@frontend.corpus(65537) is None)
}

///|
test "native parser memory owner actually releases its snapshot" {
  let bytes = @frontend.corpus(17).unwrap()
  let source = @ts.SourceText(bytes, file_id=@ts.FileId::from_index(0).unwrap())
  let owner = @frontend.Retained(source)
  assert_true(owner.checksum() is None)
  owner.load()
  let expected = owner.checksum()
  assert_true(expected is Some(_))
  owner.release()
  assert_true(owner.checksum() is None)
  owner.load()
  assert_eq(owner.checksum(), expected)
}

///|
test "ordinary-primary native corpus constructs real literal fields and fixed-point output" {
  for groups in [1, 17, 128] {
    let source = @ts.SourceText(
      @frontend.primary_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let result = @ts.parse(source, lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    result.tree.validate()
    assert_eq(result.tree.node_count(), groups * 33 + 1)
    assert_eq(result.comments().length(), groups + 1)
    for compact in [false, true] {
      let output = @ts.print(result.tree, comments=result.comments(), compact~)
      let again = @ts.parse(source.revise(output).unwrap(), lang=JavaScript)
      assert_false(again.has_errors())
      assert_eq(
        @ts.print(again.tree, comments=again.comments(), compact~),
        output,
      )
      assert_eq(again.tree.node_count(), result.tree.node_count())
    }
    assert_true(@frontend.checksum(result) != 0UL)
  }
  assert_true(@frontend.primary_corpus(0) is None)
  assert_true(@frontend.primary_corpus(16385) is None)
}

///|
test "operator corpus contains all promised nodes and fixed-point semantic output" {
  for groups in [1, 17, 64] {
    let input = @ts.SourceText(
      @frontend.operator_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let result = @ts.parse(input, lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    result.tree.validate()
    assert_eq(result.tree.node_count(), groups * 167 + 1)
    for compact in [false, true] {
      let output = @ts.print(result.tree, comments=result.comments(), compact~)
      let again = @ts.parse(input.revise(output).unwrap(), lang=JavaScript)
      assert_false(again.has_errors())
      assert_eq(again.tree.node_count(), result.tree.node_count())
      assert_eq(
        @ts.print(again.tree, comments=again.comments(), compact~),
        output,
      )
    }
    assert_true(@frontend.checksum(result) != 0UL)
  }
  assert_true(@frontend.operator_corpus(0) is None)
  assert_true(@frontend.operator_corpus(4097) is None)
}

///|
test "postfix native corpus contains actual calls chain new and import metadata" {
  for groups in [1, 17, 64] {
    let input = @ts.SourceText(
      @frontend.postfix_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let result = @ts.parse(input, lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    result.tree.validate()
    assert_eq(result.tree.node_count(), groups * 95 + 1)
    assert_eq(result.comments().length(), groups + 1)
    for compact in [false, true] {
      let output = @ts.print(result.tree, comments=result.comments(), compact~)
      let again = @ts.parse(input.revise(output).unwrap(), lang=JavaScript)
      assert_false(again.has_errors())
      assert_eq(again.tree.node_count(), result.tree.node_count())
      assert_eq(
        @ts.print(again.tree, comments=again.comments(), compact~),
        output,
      )
    }
    let owner = @frontend.Retained(input)
    owner.load()
    let expected = owner.checksum().unwrap()
    owner.release()
    assert_true(owner.checksum() is None)
    owner.load()
    assert_eq(owner.checksum(), Some(expected))
  }
  assert_true(@frontend.postfix_corpus(0) is None)
  assert_true(@frontend.postfix_corpus(4097) is None)
}

///|
test "collection corpus constructs real fields and stable canonical output" {
  for groups in [1, 17, 64] {
    let input = @ts.SourceText(
      @frontend.collection_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let result = @ts.parse(input, lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    assert_eq(result.tree.node_count(), groups * 84 + 1)
    result.tree.validate()
    for compact in [true, false] {
      let output = @ts.print(result.tree, comments=result.comments(), compact~)
      let again = @ts.parse(input.revise(output).unwrap(), lang=JavaScript)
      assert_false(again.has_errors())
      assert_eq(again.tree.node_count(), result.tree.node_count())
      assert_eq(
        @ts.print(again.tree, comments=again.comments(), compact~),
        output,
      )
    }
  }
  assert_true(@frontend.collection_corpus(0) is None)
  assert_true(@frontend.collection_corpus(4097) is None)
}
