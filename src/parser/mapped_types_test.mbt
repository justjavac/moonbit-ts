///|
test "mapped types retain all sixteen modifier pairs and ordered type edges" {
  let readonly_options : Array[(String, @ast.MappedModifier)] = [
    ("", Absent),
    ("readonly ", Bare),
    ("+readonly ", Add),
    ("-readonly ", Remove),
  ]
  let optional_options : Array[(String, @ast.MappedModifier)] = [
    ("", Absent),
    ("?", Bare),
    ("+?", Add),
    ("-?", Remove),
  ]
  for (prefix, prefix_modifier) in readonly_options {
    for (suffix, suffix_modifier) in optional_options {
      let bytes = @utf8.encode(
        "let v: { \{prefix}[K in keyof Ω as Name<K>]\{suffix}: Ω[K] };",
      )
      let parsed = @parser.parse(input(bytes), lang=TypeScript, tokens=true)
      assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
      let tree = parsed.tree
      tree.validate()
      let declaration = tree.child_at(tree.child_at(tree.root(), 0), 0)
      let mapped = tree.child_at(declaration, 1)
      guard tree.data(mapped)
        is MappedType(
          parameter,
          Some(name),
          Some(value),
          members,
          readonly_modifier,
          optional,
        ) else {
        fail("mapped type required")
      }
      assert_eq(readonly_modifier, prefix_modifier)
      assert_eq(optional, suffix_modifier)
      assert_eq(members.length(), 0)
      assert_eq(tree.child_count(mapped), 3)
      for i, child in [parameter, name, value] {
        assert_eq(tree.child_at(mapped, i), child)
      }
      assert_eq(
        complex_type_text(tree, parameter),
        @utf8.encode("K in keyof Ω"),
      )
      assert_eq(complex_type_text(tree, name), b"Name<K>")
      assert_eq(complex_type_text(tree, value), @utf8.encode("Ω[K]"))
    }
  }
}

///|
test "mapped lookahead leaves ordinary index signatures and comments intact" {
  let bytes = b"let x: { readonly [key: string]: number; readonly: boolean; }; let y: { readonly /* first */\n[K /* second */ in Keys]?: V; extra?: string; };"
  let parsed = @parser.parse(input(bytes), lang=TypeScript, tokens=true)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let ordinary = tree.child_at(
    tree.child_at(tree.child_at(tree.root(), 0), 0),
    1,
  )
  let mapped = tree.child_at(tree.child_at(tree.child_at(tree.root(), 1), 0), 1)
  assert_eq(tree.kind(ordinary), TypeLiteral)
  assert_eq(tree.kind(tree.child_at(ordinary, 0)), IndexSignature)
  guard tree.data(mapped) is MappedType(_, None, Some(_), members, Bare, Bare) else {
    fail("mapped type with member tail required")
  }
  assert_eq(members.length(), 1)
  assert_eq(tree.kind(tree.child_at(mapped, 2)), PropertySignature)
  assert_eq(parsed.comments().length(), 2)
  let tokens = parsed.tokens()
  for i in 1..<tokens.length() {
    assert_true(tokens[i - 1].span.end <= tokens[i].span.start)
  }
}

///|
test "mapped recovery retains the following declaration and reports the delimiter" {
  let cases = [
    (b"let x:{[K in Keys as ]: V}; let tail: number;", b"]"),
    (b"let x:{[K in Keys: V}; let tail: number;", b":"),
    (b"let x:{[K in Keys]+: V}; let tail: number;", b":"),
  ]
  for (bytes, at) in cases {
    let parsed = @parser.parse(input(bytes), lang=TypeScript)
    let tree = parsed.tree
    tree.validate()
    assert_eq(
      parsed.diagnostics().length(),
      1,
      msg="\{Repr(parsed.diagnostics())}",
    )
    assert_eq(parsed.source().slice(parsed.diagnostics()[0].span).unwrap(), at)
    let mapped = tree.child_at(
      tree.child_at(tree.child_at(tree.root(), 0), 0),
      1,
    )
    assert_eq(tree.kind(mapped), MappedType)
    assert_true((tree.flags(mapped) & @ast.RECOVERED) != 0U)
    let next = tree.child_at(tree.child_at(tree.root(), 1), 0)
    assert_eq(tree.raw_text(tree.child_at(next, 0)), b"tail")
  }
}

///|
test "mapped type records respect the extras budget" {
  let parsed = @parser.parse(
    input(b"let x:{[K in Keys]};"),
    lang=TypeScript,
    max_extras=3,
  )
  assert_eq(parsed.diagnostics()[0].code, NodeBudgetExceeded)
  parsed.tree.validate()
}
