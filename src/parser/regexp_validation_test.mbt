///|
test "literal pattern errors are diagnosed and retain a recovered regexp before the next statement" {
  for
    bytes in [
      b"/a{2,1}/;let next=1;", b"/a{2,1}/u;let next=1;", b"/a{2,1}/v;let next=1;",
      b"/(?<n>a)\\k<missing>/u;let next=1;", b"/\\p{NotAProperty}/u;let next=1;",
      b"/[a--]/v;let next=1;", b"/[^\\q{ab}]/v;let next=1;",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
    assert_true(result.has_errors(), msg="pattern grammar was ignored")
    assert_true(result.diagnostics().any(issue => issue.code.id() == 1072U))
    assert_false(result.diagnostics().any(issue => issue.code == InvalidAst))
    result.tree.validate()
    let statement = result.tree.child_at(result.tree.root(), 0)
    let literal = result.tree.child_at(statement, 0)
    assert_eq(result.tree.kind(literal), RegExpLiteral)
    assert_eq(result.tree.flags(literal) & @ast.RECOVERED, @ast.RECOVERED)
    assert_eq(result.tokens()[0].kind, RegExpLiteral)
    let last = result.tree.child_at(
      result.tree.root(),
      result.tree.child_count(result.tree.root()) - 1,
    )
    assert_eq(result.tree.kind(last), VariableStatement)
  }
}

///|
test "complete literal grammar and exact raw fields agree across source goals and collectors" {
  let examples : Array[(String, String, UInt32)] = [
    ("(?<x>a)|(?<x>b)", "", 0U),
    ("\\1(a)", "u", 32U),
    ("(?i-m:a)", "v", 64U),
    ("\\p{Script=Tai_Yo}", "u", 32U),
    ("[[a-z]--[aeiou]]", "v", 64U),
    ("[^\\q{ab}&&a]", "v", 64U),
    ("\\p{RGI_Emoji}", "v", 64U),
    ("[\\q{a|b}]", "v", 64U),
    ("\\uD800\\uDC00", "u", 32U),
    ("(?:a){18446744073709551616,18446744073709551617}", "u", 32U),
  ]
  for (body, flags, mask) in examples {
    let bytes = @utf8.encode("/*π😀*/ /" + body + "/" + flags + ";")
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      for comments in [@lexer.CommentPolicy::Collect, Skip] {
        for tokens in [false, true] {
          for preserve_parens in [false, true] {
            let result = @parser.parse(
              input(bytes),
              lang=JavaScript,
              source_type~,
              comments~,
              tokens~,
              preserve_parens~,
            )
            assert_false(result.has_errors(), msg=body)
            result.tree.validate()
            let statement = result.tree.child_at(result.tree.root(), 0)
            let node = result.tree.child_at(statement, 0)
            guard result.tree.data(node) is RegExpLiteral(pattern, actual_mask) else {
              fail("literal data missing")
            }
            assert_eq(pattern.start, 12)
            assert_eq(pattern.end, 12 + @utf8.encode(body).length())
            assert_eq(actual_mask, mask)
            assert_eq(
              result.source().slice(pattern).unwrap(),
              @utf8.encode(body)[:],
            )
            assert_eq(result.tree.flags(node), 0U)
            assert_eq(
              result.comments().length(),
              if comments == Collect {
                1
              } else {
                0
              },
            )
            if tokens {
              assert_eq(result.tokens()[0].kind, RegExpLiteral)
            } else {
              assert_eq(result.tokens().length(), 0)
            }
          }
        }
      }
    }
  }
}

///|
test "literal validation retains the exact old source and structural cause after revision" {
  let body = "(?<n>a)\\k<bad>"
  let source = @source.SourceText(
    @utf8.encode("/*π😀*/ /" + body + "/u;let next=1;"),
    file_id=@source.FileId::from_index(17).unwrap(),
    generation=@source.Generation::from_raw(81UL),
  )
  let result = @parser.parse(source, lang=JavaScript, tokens=true)
  assert_true(result.has_errors())
  assert_eq(result.diagnostics().length(), 1)
  let issue = result.diagnostics()[0]
  assert_eq(issue.code, InvalidRegExpPattern)
  assert_eq(issue.parameters()[0], Number(17))
  let pattern : @source.Span = {
    start: 12,
    end: 12 + @utf8.encode(body).length(),
  }
  let standalone = @regexp.validate(
    @regexp.RegExpInput(source, pattern, flags=32U),
    max_work=100000,
    max_depth=16,
    max_captures=4,
  )
  assert_eq(issue.span, standalone.diagnostics()[0].span)
  let text = result.source().slice(issue.span).unwrap()
  let tokens = result.tokens()
  let revised = source.revise(b"let replacement=1;").unwrap()
  let newer = @parser.parse(revised, lang=JavaScript)
  assert_false(newer.has_errors())
  assert_eq(result.source().generation().raw(), 81UL)
  assert_eq(newer.source().generation().raw(), 82UL)
  assert_eq(result.source().slice(issue.span).unwrap(), text)
  assert_eq(tokens[0].kind, RegExpLiteral)
  assert_eq(result.source().slice(pattern).unwrap(), @utf8.encode(body)[:])
  result.tree.validate()
}

///|
test "literal validation uses remaining parser work and total logical depth" {
  let source = input(b"/a/;")
  let mut saw_literal_limit = false
  let mut succeeded = false
  for extra in 0..<=96 {
    let result = @parser.parse(
      source,
      lang=JavaScript,
      max_work=source.length() + extra,
    )
    result.tree.validate()
    if result.has_errors() {
      assert_false(succeeded, msg="success was lost with increasing work")
      assert_eq(result.tree.node_count(), 1)
      assert_eq(result.diagnostics().length(), 1)
      let issue = result.diagnostics()[0]
      assert_eq(issue.code, WorkBudgetExceeded)
      if issue.parameters().length() > 0 {
        assert_eq(issue.parameters()[0], Number(13))
        assert_true(issue.span.start >= 1 && issue.span.end <= 2)
        saw_literal_limit = true
      }
    } else {
      succeeded = true
    }
  }
  assert_true(saw_literal_limit && succeeded)
  let text = StringBuilder()
  text.write_string("/")
  for _ in 0..<64 {
    text.write_string("(")
  }
  text.write_string("a")
  for _ in 0..<64 {
    text.write_string(")")
  }
  text.write_string("/v;let next=1;")
  let result = @parser.parse(
    input(@utf8.encode(text.to_string())),
    lang=JavaScript,
    max_depth=8,
    max_work=100000,
  )
  assert_eq(result.tree.node_count(), 1)
  assert_eq(result.diagnostics().length(), 1)
  assert_eq(result.diagnostics()[0].code, WorkBudgetExceeded)
  assert_eq(result.diagnostics()[0].parameters()[0], Number(14))
  result.tree.validate()
}

///|
test "pattern diagnostics survive each primary context and speculative async-call recovery" {
  let pattern = "/(?<n>a)\\k<bad>/u"
  let sources : Array[(String, Int32)] = [
    ("let f = (x=" + pattern + ")=>x;", 1),
    ("let x = async(" + pattern + ");", 1),
    ("function f(x=" + pattern + "){return " + pattern + ";}", 2),
    (
      "class C {f=" +
      pattern +
      ";m(x=" +
      pattern +
      "){return " +
      pattern +
      ";}}",
      3,
    ),
    (
      "const x={ [" +
      pattern +
      "]:" +
      pattern +
      ",m(){return " +
      pattern +
      ";}};",
      3,
    ),
    ("let x=`${" + pattern + "}`;", 1),
    ("let x=import('x',{with:{regex:" + pattern + "}});", 1),
    ("for(let x of [" + pattern + "]){" + pattern + ";}", 2),
    ("export const x=" + pattern + ";", 1),
  ]
  for (text, count) in sources {
    for tokens in [false, true] {
      for comments in [@lexer.CommentPolicy::Collect, Skip] {
        let result = @parser.parse(
          input(@utf8.encode("/*π😀*/ " + text + "let tail=1;")),
          lang=JavaScript,
          comments~,
          tokens~,
        )
        assert_true(result.has_errors(), msg=text)
        assert_eq(
          result
          .diagnostics()
          .filter(issue => issue.code == InvalidRegExpPattern)
          .length(),
          count,
          msg=text,
        )
        assert_false(
          result.diagnostics().any(issue => issue.code == InvalidAst),
          msg=text,
        )
        for issue in result.diagnostics() {
          assert_eq(issue.code, InvalidRegExpPattern, msg=text)
          assert_eq(issue.parameters()[0], Number(17))
          ignore(result.source().slice(issue.span).unwrap())
        }
        result.tree.validate()
        let last = result.tree.child_at(
          result.tree.root(),
          result.tree.child_count(result.tree.root()) - 1,
        )
        assert_eq(result.tree.kind(last), VariableStatement, msg=text)
      }
    }
  }
}

///|
test "regexp resource stops retain cause and source span across speculation and function frames" {
  let body = StringBuilder()
  for _ in 0..<64 {
    body.write_string("(")
  }
  body.write_string("a")
  for _ in 0..<64 {
    body.write_string(")")
  }
  let literal = "/" + body.to_string() + "/u"
  for
    text in [
      "let x=async(" + literal + ");",
      "let f=(x=" + literal + ")=>x;",
      "function f(x=" + literal + "){return x;}",
      "class C {f=" + literal + ";}",
      "let x=`${" + literal + "}`;",
    ] {
    let result = @parser.parse(
      input(@utf8.encode(text)),
      lang=JavaScript,
      max_work=100000,
      max_depth=8,
      tokens=true,
    )
    result.tree.validate()
    assert_eq(result.tree.node_count(), 1)
    assert_eq(result.diagnostics().length(), 1, msg=text)
    let issue = result.diagnostics()[0]
    assert_eq(issue.code, WorkBudgetExceeded, msg=text)
    assert_eq(issue.parameters()[0], Number(14), msg=text)
    assert_eq(issue.span.start, issue.span.end, msg=text)
    assert_eq(result.source().bytes()[issue.span.start], b'(', msg=text)
  }
}
