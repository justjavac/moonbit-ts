///|
test "sloppy contextual let retains expression roles instead of forcing a declaration" {
  let cases = [
    b"let;", b"let=1;", b"let.x;", b"let(x);", b"let?.(x);", b"let in obj;", b"let++",
    b"let??=x;", b"let`x${a}`;", b"let,a;", b"l\\u0065t;",
  ]
  let goals : Array[@parser.SourceType] = [Script, CommonJs]
  for source_type in goals {
    for bytes in cases {
      for tokens in [false, true] {
        let result = @parser.parse(
          input(bytes),
          lang=JavaScript,
          source_type~,
          tokens~,
        )
        assert_false(
          result.has_errors(),
          msg="let expression was treated as a declaration",
        )
        assert_eq(result.tree.child_count(result.tree.root()), 1)
        assert_eq(
          result.tree.kind(result.tree.child_at(result.tree.root(), 0)),
          ExpressionStatement,
        )
        result.tree.validate()
      }
    }
  }
}

///|
test "module binding identifiers reject eval and arguments including Unicode escapes" {
  for
    bytes in [
      b"var eval;", b"let arguments;", b"const eval=0;", b"var e\\u0076al;", b"let argum\\u0065nts=0;",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(
      result.has_errors(),
      msg="strict binding identifier was accepted",
    )
    result.tree.validate()
  }
}

///|
test "lexical declarations reject a binding named let while sloppy var permits it" {
  for bytes in [b"let let=0;", b"const let=0;", b"let l\\u0065t=0;"] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_true(
      result.has_errors(),
      msg="lexical binding named let was accepted",
    )
    result.tree.validate()
  }
  let ordinary = @parser.parse(
    input(b"var let=0;"),
    lang=JavaScript,
    source_type=Script,
  )
  assert_false(ordinary.has_errors())
}

///|
test "missing declaration binding leaves the comma and preserves the next declarator" {
  let result = @parser.parse(input(b"var ,a;"), lang=JavaScript)
  assert_eq(result.diagnostics().length(), 1)
  let tree = result.tree
  assert_eq(tree.child_count(tree.root()), 1)
  guard tree.data(tree.child_at(tree.root(), 0))
    is VariableStatement(Var, declarations) else {
    fail("expected variable statement")
  }
  assert_eq(declarations.length(), 2)
  guard tree.data(tree.list_at(declarations, 0))
    is VariableDeclarator(missing, None) else {
    fail("expected missing binding")
  }
  assert_eq(tree.kind(missing), ErrorNode)
  assert_eq(tree.span(missing), { start: 4, end: 4, })
  guard tree.data(tree.list_at(declarations, 1))
    is VariableDeclarator(binding, None) else {
    fail("expected next declarator")
  }
  assert_eq(tree.identifier_role(binding), Binding)
  assert_eq(tree.raw_text(binding), b"a"[:])
  tree.validate()
}

///|
test "ordinary declaration kind binding role span and initializer fields agree with source goals" {
  let names : Array[(String, Bool, Bool, Bool)] = [
    ("x", true, true, false),
    ("of", true, true, false),
    ("async", true, true, false),
    ("get", true, true, false),
    ("await", true, false, false),
    ("yield", true, false, false),
    ("public", true, false, false),
    ("static", true, false, false),
    ("let", true, false, true),
    ("l\\u0065t", true, false, true),
    ("eval", true, false, false),
    ("e\\u0076al", true, false, false),
    ("arguments", true, false, false),
    ("enum", false, false, false),
    ("if", false, false, false),
    ("true", false, false, false),
    ("中", true, true, false),
    ("𐐀", true, true, false),
  ]
  let forms : Array[(String, @ast.VariableKind)] = [
    ("var", Var),
    ("let", Let),
    ("const", Const),
  ]
  let goals : Array[@parser.SourceType] = [Script, CommonJs, Module]
  for (keyword, kind) in forms {
    for (name, sloppy, strict, lexical_restricted) in names {
      let bytes = @utf8.encode("\{keyword} \{name}=0;")
      for source_type in goals {
        for tokens in [false, true] {
          let result = @parser.parse(
            input(bytes),
            lang=JavaScript,
            source_type~,
            tokens~,
          )
          let allowed = (if source_type == Module { strict } else { sloppy }) &&
            !(kind != Var && lexical_restricted)
          assert_eq(result.has_errors(), !allowed, msg="binding name matrix")
          let tree = result.tree
          tree.validate()
          if allowed {
            assert_eq(tree.child_count(tree.root()), 1)
            guard tree.data(tree.child_at(tree.root(), 0))
              is VariableStatement(actual_kind, declarations) else {
              fail("expected declaration")
            }
            assert_eq(actual_kind, kind)
            assert_eq(declarations.length(), 1)
            guard tree.data(tree.list_at(declarations, 0))
              is VariableDeclarator(binding, Some(initializer)) else {
              fail("expected initialized binding")
            }
            assert_eq(tree.identifier_role(binding), Binding)
            assert_eq(tree.raw_text(binding), @utf8.encode(name)[:])
            assert_eq(tree.span(binding), {
              start: keyword.length() + 1,
              end: keyword.length() + 1 + @utf8.encode(name).length(),
            })
            assert_eq(tree.kind(initializer), NumericLiteral)
          }
        }
      }
    }
  }
}

///|
test "declaration initializer commas and lexical let lookahead preserve exact AST lists and token trivia" {
  for
    bytes in [
      b"let a,b=0,c=(d,e);", b"let\na,b=0,c=(d,e);", b"let/*\n*/a,b=0,c=(d,e);",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    let tree = result.tree
    guard tree.data(tree.child_at(tree.root(), 0))
      is VariableStatement(Let, declarations) else {
      fail("expected lexical declaration")
    }
    assert_eq(declarations.length(), 3)
    guard tree.data(tree.list_at(declarations, 0))
      is VariableDeclarator(_, None) else {
      fail("unexpected initializer")
    }
    guard tree.data(tree.list_at(declarations, 2))
      is VariableDeclarator(_, Some(grouped)) else {
      fail("expected grouped initializer")
    }
    guard tree.data(grouped) is ParenthesizedExpression(sequence) else {
      fail("expected grouping")
    }
    assert_eq(tree.kind(sequence), SequenceExpression)
    assert_eq(result.tokens().length(), 16)
    assert_eq(
      result.comments().length(),
      if bytes == b"let/*\n*/a,b=0,c=(d,e);" {
        1
      } else {
        0
      },
    )
    tree.validate()
  }
  let reference = @parser.parse(
    input(b"let/*\n*/ in obj;"),
    lang=JavaScript,
    source_type=Script,
    tokens=true,
  )
  assert_false(reference.has_errors())
  assert_eq(reference.comments().length(), 1)
  assert_eq(reference.tokens().length(), 5)
  assert_eq(reference.tree.kind(primary(reference)), BinaryExpression)
}

///|
test "const initializer and missing-binding diagnostics retain local source spans without cascades" {
  for
    (bytes, start, end) in [
      (b"const x;", 6, 7),
      (b"const x,y=0;", 6, 7),
      (b"{const x}", 7, 8),
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_eq(result.diagnostics().length(), 1)
    let diagnostic = result.diagnostics()[0]
    assert_eq(diagnostic.code, MissingInitializer)
    assert_eq(diagnostic.span, { start, end, })
    result.tree.validate()
  }
  for bytes in [b"var ;", b"var a,;", b"var =0;", b"{var }", b"const ;"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_eq(result.diagnostics().length(), 1)
    assert_eq(result.diagnostics()[0].code, InvalidBindingIdentifier)
    result.tree.validate()
  }
}

///|
test "declaration binding hooks now publish actual array and object patterns" {
  for bytes in [b"let [a]=xs;", b"const {a}=obj;", b"var {a:b}=obj;"] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      max_work=1024,
      max_nodes=128,
    )
    assert_false(result.has_errors())
    guard result.tree.data(result.tree.child_at(result.tree.root(), 0))
      is VariableStatement(_, declarations) else {
      fail("expected variable statement")
    }
    guard result.tree.data(result.tree.list_at(declarations, 0))
      is VariableDeclarator(binding, Some(_)) else {
      fail("expected initialized pattern")
    }
    assert_true(result.tree.kind(binding) is (ArrayPattern | ObjectPattern))
    assert_false(
      result.diagnostics().any(diagnostic => diagnostic.code == InvalidAst),
    )
    result.tree.validate()
  }
}

///|
test "lexical declaration lookahead is included in the public work budget" {
  let source = input(b"let x;")
  let complete = @parser.parse(
    source,
    lang=JavaScript,
    max_work=source.length() + 4,
  )
  assert_false(complete.has_errors())
  let stopped = @parser.parse(
    source,
    lang=JavaScript,
    max_work=source.length() + 3,
  )
  assert_eq(stopped.diagnostics().length(), 1)
  assert_eq(stopped.diagnostics()[0].code, WorkBudgetExceeded)
  assert_eq(stopped.tree.node_count(), 1)
  assert_eq(stopped.tree.child_count(stopped.tree.root()), 0)
  stopped.tree.validate()
}
