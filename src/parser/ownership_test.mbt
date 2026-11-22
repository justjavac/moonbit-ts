///|
/// Produce a source subview whose temporary mutable construction buffer dies.
fn temporary_result() -> @parser.ParseResult {
  let data : Array[Byte] = []
  for byte in b"junkconst x=1;tail" {
    data.push(byte)
  }
  let bytes = Bytes::from_array(data[:])
  @parser.parse(input(bytes[4:14]), lang=JavaScript)
}

///|
fn temporary_expression_snapshot() -> @parser.ParseResult {
  let buffer : Array[Byte] = []
  for byte in b"junkconst cache=tag`raw${a,b?c:d}tail`;tail" {
    buffer.push(byte)
  }
  let bytes = Bytes::from_array(buffer[:])
  @parser.parse(
    input(bytes[4:bytes.length() - 4]),
    lang=JavaScript,
    tokens=true,
    preserve_parens=false,
  )
}

///|
test "expression snapshots survive repeated aborted revisions and temporary buffers" {
  let original = temporary_expression_snapshot()
  assert_false(original.has_errors())
  let expected = mode_signature(original.tree)
  let original_bytes = original.source().bytes().to_owned()
  let declaration = original.tree.child_at(
    original.tree.child_at(original.tree.root(), 0),
    0,
  )
  let name = original.tree.child_at(declaration, 0)
  let reference = @ast.NodeRef(original.source(), name)
  let text = StringBuilder()
  for _ in 0..<128 {
    text.write_string("tag`x${")
  }
  text.write_string("a")
  for _ in 0..<128 {
    text.write_string("}`")
  }
  text.write_string(";")
  let hostile = @utf8.encode(text.to_string())
  for _ in 0..<16 {
    let revised = original.source().revise(hostile).unwrap()
    let limited = @parser.parse(revised, lang=JavaScript, max_depth=8)
    assert_eq(limited.tree.node_count(), 1)
    assert_true(
      limited.diagnostics().any(item => item.code == WorkBudgetExceeded),
    )
    assert_true(limited.tree.resolve(reference) is None)
    assert_eq(original.tree.resolve(reference), Some(name))
    assert_eq(original.tree.raw_text(name), b"cache"[:])
    assert_eq(original.source().bytes(), original_bytes)
    assert_eq(mode_signature(original.tree), expected)
    original.tree.validate()
    limited.tree.validate()
  }
}

///|
test "parsed snapshots retain temporary source and keep generations distinct" {
  let original = temporary_result()
  assert_false(original.has_errors())
  assert_eq(original.source().bytes().to_owned(), b"const x=1;")
  let tree = original.tree
  let statement = tree.child_at(tree.root(), 0)
  let declaration = tree.child_at(statement, 0)
  let name = tree.child_at(declaration, 0)
  let reference = @ast.NodeRef(original.source(), name)
  let revised = original.source().revise(b"const y=2;").unwrap()
  let replacement = @parser.parse(revised, lang=JavaScript)
  assert_false(replacement.has_errors())
  assert_true(replacement.tree.resolve(reference) is None)
  assert_eq(tree.resolve(reference), Some(name))
  assert_eq(tree.raw_text(name).to_owned(), b"x")
}
