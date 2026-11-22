///|
test "primary regexp goal replaces slash and leaves later division and calls in Div" {
  let cases : Array[(Bytes, Bytes, UInt32)] = [
    (b"/a/;", b"a", 0U),
    (b"/=/.test;", b"=", 0U),
    (b"/=/g;", b"=", 2U),
    (b"/[/]/giu;", b"[/]", 38U),
    (b"/\xe4\xb8\xad\\//y;", b"\xe4\xb8\xad\\/", 128U),
  ]
  for (bytes, body, expected_mask) in cases {
    let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    let tree = result.tree
    let node = if bytes == b"/=/.test;" {
      let link = primary(result)
      guard tree.data(link)
        is MemberExpression(object_node, property, false, false) else {
        fail("expected regexp static member")
      }
      assert_eq(tree.raw_text(property), b"test")
      assert_eq(tree.identifier_role(property), Name)
      object_node
    } else {
      primary(result)
    }
    guard tree.data(node) is RegExpLiteral(pattern, mask) else {
      fail("expected regexp node")
    }
    assert_eq(tree.source().slice(pattern).unwrap(), body)
    assert_eq(mask, expected_mask)
    assert_eq(result.tokens()[0].kind, RegExpLiteral)
    assert_eq(
      result.tokens().filter(token => token.kind == RegExpLiteral).length(),
      1,
    )
    tree.validate()
  }
  let result = @parser.parse(
    input(b"f(/a/,/=/);/a/ / 2;6 / /b/;"),
    lang=JavaScript,
    tokens=true,
  )
  assert_false(result.has_errors())
  assert_eq(
    result.tokens().filter(token => token.kind == RegExpLiteral).length(),
    4,
  )
  assert_eq(result.tokens().filter(token => token.kind == Slash).length(), 2)
  result.tree.validate()
}

///|
test "all valid regexp flag subsets and reversed suffixes match independent mask facts" {
  let flags : Array[(Byte, UInt32)] = [
    (b'd', 1U),
    (b'g', 2U),
    (b'i', 4U),
    (b'm', 8U),
    (b's', 16U),
    (b'u', 32U),
    (b'v', 64U),
    (b'y', 128U),
  ]
  for raw_mask in 0..<256 {
    let expected = raw_mask.reinterpret_as_uint()
    if (expected & 96U) == 96U {
      continue
    }
    for reversed in [false, true] {
      let bytes : Array[Byte] = [b'/', b'a', b'/']
      for offset in 0..<8 {
        let index = if reversed { 7 - offset } else { offset }
        let (byte, bit) = flags[index]
        if (expected & bit) != 0U {
          bytes.push(byte)
        }
      }
      bytes.push(b';')
      let result = @parser.parse(
        input(Bytes::from_array(bytes)),
        lang=JavaScript,
        tokens=true,
      )
      assert_false(result.has_errors())
      let node = primary(result)
      assert_eq(
        result.tree.data(node),
        RegExpLiteral({ start: 1, end: 2, }, expected),
      )
      let parts = result.tokens()[0].regexp_parts(result.source())
      assert_eq(parts.mask, expected)
      assert_eq(parts.pattern, b"a")
      assert_eq(result.tokens().length(), 3)
      result.tree.validate()
    }
  }
}

///|
test "regexp rescan preserves preceding trivia and consumes malformed literal UTF8 regions" {
  let valid = @parser.parse(
    input(b"/*before*/ /a\\/b/g; //after\ntrue;"),
    lang=JavaScript,
    tokens=true,
  )
  assert_false(valid.has_errors())
  assert_eq(valid.comments().length(), 2)
  assert_eq(valid.tokens()[0].kind, RegExpLiteral)
  valid.tree.validate()
  for
    bytes in [
      b"/a/gg;let next=true;", b"/a/uv;let next=true;", b"/\xff/;let next=true;",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
    assert_true(result.has_errors())
    assert_false(result.diagnostics().any(item => item.code == InvalidAst))
    result.tree.validate()
    let last = result.tree.child_at(
      result.tree.root(),
      result.tree.child_count(result.tree.root()) - 1,
    )
    assert_eq(result.tree.kind(last), VariableStatement)
  }
}

///|
test "regexp extra work is bounded and resource failure preserves a structural result" {
  let source = input(b"/a/dgimsy;")
  for extra in [1, 2, 4, 7] {
    let result = @parser.parse(
      source,
      lang=JavaScript,
      max_work=source.length() + extra,
    )
    assert_true(
      result.diagnostics().any(item => item.code == WorkBudgetExceeded),
    )
    assert_eq(result.tree.node_count(), 1)
    result.tree.validate()
  }
  let enough = @parser.parse(
    source,
    lang=JavaScript,
    max_work=source.length() + 16,
  )
  assert_false(enough.has_errors())
  let limited = @parser.parse(source, lang=JavaScript, max_nodes=2)
  assert_true(
    limited.diagnostics().any(item => item.code == NodeBudgetExceeded),
  )
  limited.tree.validate()
}
