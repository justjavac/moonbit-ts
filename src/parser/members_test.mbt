///|
/// Structural notation for fixed ECMA cases; parentheses are grammar boundaries.
fn lhs_shape(tree : @ast.Tree, id : @ast.NodeId) -> String raise {
  match tree.data(id) {
    Identifier(_)
    | PrivateIdentifier(_)
    | NumericLiteral(_)
    | StringLiteral(_)
    | BigIntLiteral(_)
    | RegExpLiteral(_, _) => @utf8.decode(tree.raw_text(id), ignore_bom=true)
    ThisExpression => "this"
    ParenthesizedExpression(inner) => lhs_shape(tree, inner)
    MemberExpression(object_node, property, computed, optional) => {
      let tag = if computed { "get" } else { "dot" }
      "\{tag}\{if optional { "?" } else { "" }}(\{lhs_shape(tree, object_node)},\{lhs_shape(tree, property)})"
    }
    CallExpression(callee, arguments, optional)
    | NewExpression(callee, arguments, optional) => {
      let tag = if tree.kind(id) == CallExpression {
        if optional {
          "call?"
        } else {
          "call"
        }
      } else if optional {
        "new1"
      } else {
        "new0"
      }
      let output = StringBuilder()
      output.write_string("\{tag}(\{lhs_shape(tree, callee)}")
      for i in 0..<arguments.length() {
        output.write_string(",\{lhs_shape(tree, tree.list_at(arguments, i))}")
      }
      output.write_string(")")
      output.to_string()
    }
    ChainExpression(inner) => "chain(\{lhs_shape(tree, inner)})"
    SpreadElement(inner) => "spread(\{lhs_shape(tree, inner)})"
    BinaryExpression(left, right, operator) =>
      "bin(\{operator.spelling()},\{lhs_shape(tree, left)},\{lhs_shape(tree, right)})"
    MetaProperty(meta, property) =>
      "meta(\{lhs_shape(tree, meta)},\{lhs_shape(tree, property)})"
    ImportExpression(source, options) => {
      let suffix = match options {
        Some(id) => ",\{lhs_shape(tree, id)}"
        None => ""
      }
      "import(\{lhs_shape(tree, source)}\{suffix})"
    }
    _ => fail("unexpected node in fixed left-hand-side oracle")
  }
}

///|
test "fixed member call spread and new precedence oracle in both paren modes" {
  let cases : Array[(Bytes, String)] = [
    (b"a.b;", "dot(a,b)"),
    (b"a['b'];", "get(a,'b')"),
    (b"a.b[c](d).e;", "dot(call(get(dot(a,b),c),d),e)"),
    (b"f(a,...b,c,);", "call(f,a,spread(b),c)"),
    (b"f(g(a),h(...b)).x;", "dot(call(f,call(g,a),call(h,spread(b))),x)"),
    (b"(a+b).c;", "dot(bin(+,a,b),c)"),
    (b"(a+b)[c];", "get(bin(+,a,b),c)"),
    (b"(42).x;", "dot(42,x)"),
    (b"/x/.test(a);", "call(dot(/x/,test),a)"),
    (b"a.#x;", "dot(a,#x)"),
    (b"#x in a;", "bin(in,#x,a)"),
    (b"new C;", "new0(C)"),
    (b"new C();", "new1(C)"),
    (b"new C.x;", "new0(dot(C,x))"),
    (b"new C.x(a);", "new1(dot(C,x),a)"),
    (b"new C(a).x;", "dot(new1(C,a),x)"),
    (b"new C(a)(b);", "call(new1(C,a),b)"),
    (b"new new C;", "new0(new0(C))"),
    (b"new new C();", "new0(new1(C))"),
    (b"new new C()(a);", "new1(new1(C),a)"),
    (b"new (new C)(a);", "new1(new0(C),a)"),
    (b"(new C).x(a);", "call(dot(new0(C),x),a)"),
    (b"new (f().x)(a);", "new1(dot(call(f),x),a)"),
    (b"new (f())(a);", "new1(call(f),a)"),
    (b"new new C().x(a);", "new1(dot(new1(C),x),a)"),
    (b"new C().x(a);", "call(dot(new1(C),x),a)"),
    (b"new C(...a,b,);", "new1(C,spread(a),b)"),
  ]
  for (bytes, expected) in cases {
    for preserve_parens in [false, true] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        preserve_parens~,
      )
      assert_false(result.has_errors(), msg=expected)
      result.tree.validate()
      assert_eq(lhs_shape(result.tree, primary(result)), expected)
      assert_eq(result.tree.span(primary(result)), {
        start: 0,
        end: bytes.length() - 1,
      })
    }
  }
}

///|
test "continuous optional chain ends at grouping and preserves each optional link" {
  let cases : Array[(Bytes, String)] = [
    (b"a?.b;", "chain(dot?(a,b))"),
    (b"a?.[b](c).d;", "chain(dot(call(get?(a,b),c),d))"),
    (b"a.b?.(c).d;", "chain(dot(call?(dot(a,b),c),d))"),
    (b"a?.b?.c;", "chain(dot?(dot?(a,b),c))"),
    (b"(a?.b).c;", "dot(chain(dot?(a,b)),c)"),
    (b"(a?.b)?.c;", "chain(dot?(chain(dot?(a,b)),c))"),
    (b"(a?.b)();", "call(chain(dot?(a,b)))"),
    (b"a?.b(c)?.[d].e;", "chain(dot(get?(call(dot?(a,b),c),d),e))"),
    (b"a?.#x;", "chain(dot?(a,#x))"),
    (b"new C()?.x;", "chain(dot?(new1(C),x))"),
    (b"new (a?.b)(c);", "new1(chain(dot?(a,b)),c)"),
    (b"new (a?.b).c(d);", "new1(dot(chain(dot?(a,b)),c),d)"),
    (b"a\n?.\nb;", "chain(dot?(a,b))"),
  ]
  for (bytes, expected) in cases {
    for preserve_parens in [true, false] {
      for tokens in [false, true] {
        let result = @parser.parse(
          input(bytes),
          lang=JavaScript,
          preserve_parens~,
          tokens~,
        )
        assert_false(result.has_errors(), msg=expected)
        assert_eq(lhs_shape(result.tree, primary(result)), expected)
        result.tree.validate()
        assert_eq(result.tokens().length() > 0, tokens)
      }
    }
  }
}

///|
test "dynamic import and meta framework retain argument roles and call continuation" {
  let cases : Array[(Bytes, String)] = [
    (b"import('x');", "import('x')"),
    (b"import('x',opts,).then(f);", "call(dot(import('x',opts),then),f)"),
    (b"import('x')(a);", "call(import('x'),a)"),
    (b"import('x')?.then(f);", "chain(call(dot?(import('x'),then),f))"),
    (b"new (import('x'))(a);", "new1(import('x'),a)"),
    (b"import.meta;", "meta(import,meta)"),
    (b"new import.meta.url;", "new0(dot(meta(import,meta),url))"),
  ]
  for (bytes, expected) in cases {
    for preserve_parens in [true, false] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        preserve_parens~,
      )
      assert_false(result.has_errors(), msg=expected)
      assert_eq(lhs_shape(result.tree, primary(result)), expected)
      result.tree.validate()
    }
  }
  let lean = @parser.parse(input(b"import('x',opts);"), lang=JavaScript)
  assert_false(lean.has_errors())
  assert_eq(lean.tree.extras_count(), 1)
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    let meta = @parser.parse(
      input(b"new.target;"),
      lang=JavaScript,
      source_type~,
    )
    assert_eq(meta.has_errors(), source_type != CommonJs)
    assert_eq(lhs_shape(meta.tree, primary(meta)), "meta(new,target)")
    let imported = @parser.parse(
      input(b"import.meta;"),
      lang=JavaScript,
      source_type~,
    )
    assert_eq(imported.has_errors(), source_type != Module)
    let body = @parser.parse(
      input(b"function f(){return new.target;}"),
      lang=JavaScript,
      source_type~,
    )
    assert_false(body.has_errors())
    body.tree.validate()
  }
}

///|
test "all keyword IdentifierName properties and escaped raw names remain Name roles" {
  for id in 0..<@lexer.TOKEN_KIND_COUNT {
    let kind = @lexer.TokenKind::from_id(id.reinterpret_as_uint()).unwrap()
    if kind.is_keyword() {
      let spelling = @utf8.decode(kind.spelling().unwrap())
      let result = @parser.parse(
        input(@utf8.encode("a.\{spelling};")),
        lang=JavaScript,
      )
      assert_false(result.has_errors())
      let property = result.tree.child_at(primary(result), 1)
      assert_eq(result.tree.identifier_role(property), Name)
      assert_eq(@utf8.decode(result.tree.raw_text(property)), spelling)
      result.tree.validate()
    }
  }
  for
    bytes in [b"a.\\u0069f;", b"a.\\u4E2D;", b"a.\xe4\xb8\xad;", b"a.#\\u0078;"] {
    let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    let property = result.tree.child_at(primary(result), 1)
    assert_eq(result.tree.raw_text(property), bytes[2:bytes.length() - 1])
    if result.tree.kind(property) == Identifier {
      assert_eq(result.tree.identifier_role(property), Name)
    }
    result.tree.validate()
  }
}

///|
test "member targets group boundaries and private deletion have stable rejection" {
  for preserve_parens in [true, false] {
    for
      bytes in [
        b"a.b=1;", b"++a[b];", b"eval.x++;", b"arguments.x=1;", b"(a?.b).c=1;", b"(a?.b).c++;",
        b"delete a?.b;",
      ] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        preserve_parens~,
      )
      assert_false(result.has_errors())
      result.tree.validate()
    }
    for
      bytes in [b"a?.b=1;", b"a?.b.c++;", b"++a?.[b];", b"(a?.b)++;", b"f()=1;"] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        preserve_parens~,
      )
      assert_true(
        result.diagnostics().any(item => item.code == InvalidAssignmentTarget),
      )
      assert_false(result.diagnostics().any(item => item.code == InvalidAst))
      result.tree.validate()
    }
    for source_type in [@parser.SourceType::Script, Module] {
      for
        bytes in [
          b"delete a.#x;", b"delete (a.#x);", b"delete a?.#x;", b"delete (a?.#x);",
        ] {
        let result = @parser.parse(
          input(bytes),
          lang=JavaScript,
          source_type~,
          preserve_parens~,
        )
        assert_true(
          result.diagnostics().any(item => item.code == InvalidDelete),
        )
        result.tree.validate()
      }
      let public_tail = @parser.parse(
        input(b"delete a.#x.y;"),
        lang=JavaScript,
        source_type~,
        preserve_parens~,
      )
      assert_false(public_tail.has_errors())
    }
  }
}

///|
test "invalid new import meta and bare private productions retain stable diagnostics" {
  let cases : Array[(Bytes, @diagnostics.Code)] = [
    (b"new C?.x;", InvalidNewCallee),
    (b"new C?.();", InvalidNewCallee),
    (b"new import('x');", InvalidNewCallee),
    (b"new import('x').x;", InvalidNewCallee),
    (b"import();", InvalidImportCall),
    (b"import('x',a,b);", InvalidImportCall),
    (b"import(...x);", InvalidImportCall),
    (b"import('x',...a);", InvalidImportCall),
    (b"im\\u0070ort('x');", InvalidImportCall),
    (b"new.foo;", InvalidMetaProperty),
    (b"new.t\\u0061rget;", InvalidMetaProperty),
    (b"import.m\\u0065ta;", InvalidMetaProperty),
    (b"im\\u0070ort.meta;", InvalidMetaProperty),
    (b"#x;", InvalidPrivateName),
    (b"#x.foo in a;", InvalidPrivateName),
    (b"#x + a;", InvalidPrivateName),
    (b"new #x;", InvalidPrivateName),
    (b"a + #x in b;", InvalidPrivateName),
    (b"a?.;", InvalidOptionalChain),
  ]
  for (bytes, code) in cases {
    for preserve_parens in [false, true] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        preserve_parens~,
      )
      assert_true(result.diagnostics().any(item => item.code == code))
      assert_false(result.diagnostics().any(item => item.code == InvalidAst))
      result.tree.validate()
    }
  }
}

///|
test "216 ordered postfix triples match a fixed grammar algebra for five heads" {
  let suffixes = [".x", "[k]", "(v)", "?.x", "?.[k]", "?.(v)"]
  let heads = [
    ("a", "a"),
    ("f()", "call(f)"),
    ("new C()", "new1(C)"),
    ("(new C)", "new0(C)"),
    ("(a?.b)", "chain(dot?(a,b))"),
  ]
  let mut checked = 0
  for (head, shape) in heads {
    for code in 0..<216 {
      let mut digits = code
      let mut bytes = head
      let mut expected = shape
      let mut chain = false
      for _ in 0..<3 {
        let suffix = digits % 6
        digits /= 6
        bytes += suffixes[suffix]
        chain = chain || suffix >= 3
        expected = match suffix {
          0 => "dot(\{expected},x)"
          1 => "get(\{expected},k)"
          2 => "call(\{expected},v)"
          3 => "dot?(\{expected},x)"
          4 => "get?(\{expected},k)"
          _ => "call?(\{expected},v)"
        }
      }
      if chain {
        expected = "chain(\{expected})"
      }
      for preserve_parens in [false, true] {
        let result = @parser.parse(
          input(@utf8.encode(bytes + ";")),
          lang=JavaScript,
          preserve_parens~,
          tokens=code % 2 == 0,
        )
        assert_false(result.has_errors())
        assert_eq(lhs_shape(result.tree, primary(result)), expected)
        result.tree.validate()
        checked += 1
      }
    }
  }
  assert_eq(checked, 2160)
}

///|
test "postfix recovery progresses and nested new flat members respect budgets" {
  for
    bytes in [
      b"a.;b.c;", b"a?.;b();", b"a[b;c();", b"f(a;b();", b"f(,a,,);b.c;", b"new;",
      b"import(;", b"a.\x80;b.c;",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript, max_depth=16)
    assert_true(result.has_errors())
    assert_false(result.diagnostics().any(item => item.code == InvalidAst))
    result.tree.validate()
  }
  let deep = input(@utf8.encode([ for _ in 0..<512 => "new " ].join("") + "C;"))
  let limited = @parser.parse(deep, lang=JavaScript, max_depth=16)
  assert_true(
    limited.diagnostics().any(item => item.code == WorkBudgetExceeded),
  )
  assert_eq(limited.tree.node_count(), 1)
  let flat = input(
    @utf8.encode("a" + [ for _ in 0..<512 => ".b" ].join("") + ";"),
  )
  let nodes = @parser.parse(flat, lang=JavaScript, max_nodes=64)
  assert_true(nodes.diagnostics().any(item => item.code == NodeBudgetExceeded))
  assert_eq(nodes.tree.node_count(), 1)
  let work = @parser.parse(flat, lang=JavaScript, max_work=flat.length() + 4)
  assert_true(work.diagnostics().any(item => item.code == WorkBudgetExceeded))
  work.tree.validate()
}
