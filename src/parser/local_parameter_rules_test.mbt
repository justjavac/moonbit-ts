///|
test "sloppy simple duplicate parameters are allowed for all function flavors" {
  for flavor in ["function", "async function", "function*", "async function*"] {
    for expression in [false, true] {
      let body = if expression {
        "const fn=" + flavor + " inner(a,\\u0061){};"
      } else {
        flavor + " f(a,\\u0061){}"
      }
      let source = input(@utf8.encode("/*π😀*/" + body + "let tail=1;"))
      for source_type in [@parser.SourceType::Script, CommonJs] {
        for collect in [false, true] {
          let result = @parser.parse(
            source,
            lang=JavaScript,
            source_type~,
            comments=if collect { @lexer.CommentPolicy::Collect } else { Skip },
            tokens=collect,
          )
          assert_false(
            result.has_errors(),
            msg=body + " " + "\{Repr(result.diagnostics())}",
          )
          result.tree.validate()
          let statement = result.tree.child_at(result.tree.root(), 0)
          let function = if expression {
            guard result.tree.data(statement)
              is VariableStatement(Const, declarations) else {
              fail("declaration missing")
            }
            guard result.tree.data(result.tree.list_at(declarations, 0))
              is VariableDeclarator(_, Some(value)) else {
              fail("initializer missing")
            }
            value
          } else {
            statement
          }
          let parameters = match result.tree.data(function) {
            FunctionDeclaration(_, _, parameters, _, _)
            | FunctionExpression(_, _, parameters, _, _) => parameters
            _ => fail("function payload missing")
          }
          assert_eq(parameters.length(), 2)
          assert_eq(
            result.tree.raw_text(result.tree.list_at(parameters, 0)),
            b"a"[:],
          )
          assert_eq(
            result.tree.raw_text(result.tree.list_at(parameters, 1)),
            b"\\u0061"[:],
          )
          for index in 0..<2 {
            assert_eq(
              result.tree.identifier_role(
                result.tree.list_at(parameters, index),
              ),
              Binding,
            )
          }
          let revision = source.revise(b"let replacement=1;").unwrap()
          assert_false(
            @parser.parse(revision, lang=JavaScript, source_type~).has_errors(),
          )
          assert_eq(result.source().bytes(), source.bytes())
          result.tree.validate()
        }
      }
    }
  }
}

///|
test "strict non-simple method and arrow duplicate restrictions remain local" {
  for flavor in ["function", "async function", "function*", "async function*"] {
    for
      (parameters, directive) in [
        ("a,a", "'use strict';"),
        ("a=1,a", ""),
        ("[a],a", ""),
        ("a,...a", ""),
      ] {
      let body = flavor + " f(" + parameters + "){" + directive + "}let tail=1;"
      for source_type in [@parser.SourceType::Script, Module, CommonJs] {
        let result = @parser.parse(
          input(@utf8.encode(body)),
          lang=JavaScript,
          source_type~,
        )
        assert_true(result.has_errors(), msg=body)
        assert_true(
          result.diagnostics().any(issue => issue.code == DuplicateParameter),
          msg=body,
        )
        assert_false(
          result.diagnostics().any(issue => issue.code == InvalidAst),
        )
        result.tree.validate()
      }
    }
    let module_result = @parser.parse(
      input(@utf8.encode(flavor + " f(a,a){}")),
      lang=JavaScript,
      source_type=Module,
    )
    assert_true(
      module_result.diagnostics().any(issue => issue.code == DuplicateParameter),
    )
  }
  for
    body in [
      "(a,a)=>0;", "async(a,a)=>0;", "({m(a,a){}});", "({*m(a,a){}});", "({async m(a,a){}});",
      "class C{m(a,a){}}",
    ] {
    let result = @parser.parse(
      input(@utf8.encode(body)),
      lang=JavaScript,
      source_type=Script,
    )
    assert_true(
      result.diagnostics().any(issue => issue.code == DuplicateParameter),
      msg=body,
    )
    result.tree.validate()
  }
}
