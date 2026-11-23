///|
/// Exact source-order signature, omitting only explicit parenthesis records.
fn mode_signature(tree : @ast.Tree) -> Array[UInt64] raise {
  let signature : Array[UInt64] = []
  let pending = [tree.root()]
  for ;; {
    guard pending.pop() is Some(id) else { break }
    let data = tree.data(id)
    if data is ParenthesizedExpression(inner) {
      pending.push(inner)
      continue
    }
    let span = tree.span(id)
    signature.push(tree.kind(id).id().to_uint64())
    signature.push(tree.flags(id).to_uint64())
    signature.push(span.start.to_uint64())
    signature.push(span.end.to_uint64())
    let children = tree.child_count(id)
    signature.push(children.to_uint64())
    for child in 0..<children {
      pending.push(tree.child_at(id, children - child - 1))
    }
    match data {
      Identifier(_) => {
        signature.push(
          match tree.identifier_role(id) {
            Reference => 0UL
            Binding => 1UL
            Name => 2UL
          },
        )
        mode_bytes(signature, tree.raw_text(id))
      }
      NumericLiteral(_)
      | StringLiteral(_)
      | BigIntLiteral(_)
      | PrivateIdentifier(_) => mode_bytes(signature, tree.raw_text(id))
      RegExpLiteral(pattern, mask) => {
        signature.push(pattern.start.to_uint64())
        signature.push(pattern.end.to_uint64())
        signature.push(mask.to_uint64())
        mode_bytes(signature, tree.raw_text(id))
      }
      BooleanLiteral(value) => signature.push(if value { 1UL } else { 0UL })
      BinaryExpression(_, _, operator)
      | LogicalExpression(_, _, operator)
      | AssignmentExpression(_, _, operator)
      | UnaryExpression(_, operator) =>
        signature.push(operator.id().to_uint64())
      UpdateExpression(_, operator, prefix) => {
        signature.push(operator.id().to_uint64())
        signature.push(if prefix { 1UL } else { 0UL })
      }
      MemberExpression(_, _, computed, optional) => {
        signature.push(if computed { 1UL } else { 0UL })
        signature.push(if optional { 1UL } else { 0UL })
      }
      ObjectProperty(_, _, form, is_method, shorthand, computed) => {
        signature.push(
          match form {
            Init => 0UL
            Get => 1UL
            Set => 2UL
          },
        )
        signature.push(if is_method { 1UL } else { 0UL })
        signature.push(if shorthand { 1UL } else { 0UL })
        signature.push(if computed { 1UL } else { 0UL })
      }
      TemplateElement(raw, role, invalid) => {
        signature.push(role.id().to_uint64())
        signature.push(if invalid { 1UL } else { 0UL })
        mode_bytes(signature, tree.source().slice(raw).unwrap())
      }
      VariableStatement(kind, _) => signature.push(kind.id().to_uint64())
      FunctionDeclaration(name, types, parameters, return_type, _)
      | FunctionExpression(name, types, parameters, return_type, _) => {
        signature.push(if name is Some(_) { 1UL } else { 0UL })
        signature.push(types.length().to_uint64())
        signature.push(parameters.length().to_uint64())
        signature.push(if return_type is Some(_) { 1UL } else { 0UL })
      }
      ArrowFunctionExpression(types, parameters, return_type, _, expression) => {
        signature.push(types.length().to_uint64())
        signature.push(parameters.length().to_uint64())
        signature.push(if return_type is Some(_) { 1UL } else { 0UL })
        signature.push(if expression { 1UL } else { 0UL })
      }
      YieldExpression(argument, delegate) => {
        signature.push(if argument is Some(_) { 1UL } else { 0UL })
        signature.push(if delegate { 1UL } else { 0UL })
      }
      ClassDeclaration(name, super_class, _)
      | ClassExpression(name, super_class, _) => {
        signature.push(if name is Some(_) { 1UL } else { 0UL })
        signature.push(if super_class is Some(_) { 1UL } else { 0UL })
      }
      PropertyDefinition(_, value, computed, is_static) => {
        signature.push(if value is Some(_) { 1UL } else { 0UL })
        signature.push(if computed { 1UL } else { 0UL })
        signature.push(if is_static { 1UL } else { 0UL })
      }
      MethodDefinition(_, _, kind, computed, is_static) => {
        signature.push(kind.id().to_uint64())
        signature.push(if computed { 1UL } else { 0UL })
        signature.push(if is_static { 1UL } else { 0UL })
      }
      PatternProperty(_, _, shorthand, computed) => {
        signature.push(if shorthand { 1UL } else { 0UL })
        signature.push(if computed { 1UL } else { 0UL })
      }
      _ => ()
    }
  }
  signature
}

///|
fn mode_bytes(signature : Array[UInt64], bytes : BytesView) -> Unit {
  signature.push(bytes.length().to_uint64())
  for byte in bytes {
    signature.push(byte.to_uint64())
  }
}

///|
fn mode_diagnostics(
  first : @parser.ParseResult,
  second : @parser.ParseResult,
) -> Unit raise {
  assert_eq(first.has_errors(), second.has_errors())
  assert_eq(first.diagnostics().length(), second.diagnostics().length())
  for index in 0..<first.diagnostics().length() {
    let left = first.diagnostics()[index]
    let right = second.diagnostics()[index]
    assert_eq(left.code, right.code)
    assert_eq(left.span, right.span)
    assert_eq(left.severity, right.severity)
    assert_eq(left.parameters().length(), right.parameters().length())
    for parameter in 0..<left.parameters().length() {
      assert_eq(left.parameters()[parameter], right.parameters()[parameter])
    }
  }
}

///|
/// Compare grammar, every semantic field, diagnostics and exact token tables.
fn verify_expression_modes(
  bytes : BytesView,
  source_type~ : @parser.SourceType = Module,
  resource_management~ : @parser.ResourceManagement = Disabled,
) -> Int32 raise {
  let source = input(bytes)
  let baseline = @parser.parse(
    source,
    lang=JavaScript,
    source_type~,
    resource_management~,
    tokens=true,
    preserve_parens=false,
    max_nodes=4096,
    max_work=20000,
    max_depth=64,
  )
  baseline.tree.validate()
  assert_false(baseline.diagnostics().any(item => item.code == InvalidAst))
  let expected = mode_signature(baseline.tree)
  let policies : Array[@lexer.CommentPolicy] = [Collect, Skip]
  let mut checks = 0
  for preserve_parens in [false, true] {
    for tokens in [false, true] {
      for comments in policies {
        let result = @parser.parse(
          source,
          lang=JavaScript,
          source_type~,
          resource_management~,
          tokens~,
          comments~,
          preserve_parens~,
          max_nodes=4096,
          max_work=20000,
          max_depth=64,
        )
        result.tree.validate()
        assert_false(result.diagnostics().any(item => item.code == InvalidAst))
        mode_diagnostics(baseline, result)
        assert_eq(mode_signature(result.tree), expected)
        for diagnostic in result.diagnostics() {
          assert_true(source.slice(diagnostic.span) is Some(_))
        }
        if tokens {
          assert_eq(result.tokens().length(), baseline.tokens().length())
          for index in 0..<result.tokens().length() {
            assert_eq(
              result.tokens()[index].kind,
              baseline.tokens()[index].kind,
            )
            assert_eq(
              result.tokens()[index].span,
              baseline.tokens()[index].span,
            )
            assert_eq(
              result.tokens()[index].flags,
              baseline.tokens()[index].flags,
            )
          }
        } else {
          assert_eq(result.tokens().length(), 0)
        }
        assert_eq(
          result.comments().length(),
          if comments == Collect {
            baseline.comments().length()
          } else {
            0
          },
        )
        checks += 1
      }
    }
  }
  checks
}

///|
test "expression acceptance semantics diagnostics and goals ignore retention options" {
  let good : Array[Bytes] = [
    b"a;", b"(-a)**b;", b"a**(-b);", b"(a??b)||c;", b"a??(b&&c);", b"(a?.b).c+=d;",
    b"new (a?.b)();", b"[a,,...(b,c=d)];", b"({x:a?b:c,[x in y]:z,...(a,b)});", b"(a,b)?c:(d,e);",
    b"tag`\\x${a,b}`;", b"`a${({x:/r/}).x?b:c=d}e${a,b}`;", b"((eval)).x+=1;", b"function f(a){return (new.target),a?b:c;}",
    b"/*a*/a?b//c\n:c,d;",
  ]
  let bad : Array[Bytes] = [
    b"a?.b=1;", b"-a**b;", b"a??b||c;", b"delete(a.#x);", b"eval+=1;", b"1++;", b"n\\u0075ll;",
    b"a?b.:c;", b"a?b,c:d;", b"a?b:", b"f(a;b);", b"[...];", b"({a=1});", b"a?.b`x`;",
    b"`\\x`;", b"`a${(b}tail`;", b"new import('x');", b"#x;", b"a.\xff;",
  ]
  let mut checks = 0
  for bytes in good {
    assert_false(@parser.parse(input(bytes), lang=JavaScript).has_errors())
    checks += verify_expression_modes(bytes)
  }
  for bytes in bad {
    assert_true(@parser.parse(input(bytes), lang=JavaScript).has_errors())
    checks += verify_expression_modes(bytes)
  }
  assert_eq(checks, 272)
}

///|
test "source goal obligations and error recovery remain stable across all collection modes" {
  let types : Array[@parser.SourceType] = [Module, Script, CommonJs]
  for source_type in types {
    for
      bytes in [
        b"eval=1;", b"delete a;", b"077;", b"'\\8';", b"return a,b;", b"new.target;",
        b"import.meta;", b"a?b.:c;",
      ] {
      ignore(verify_expression_modes(bytes, source_type~))
    }
  }
}

///|
test "3072 deterministic raw expressions preserve normalized storage diagnostics and token goals" {
  let alphabet = b"abc0123=?+-*/%|&^!~<>.,;:()[]{}'\"`#\\ \r\n\x00\x80\xff"
  let buffer = FixedArray::make(96, b'\x00')
  let mut checks = 0
  for seed in [1U, 0x5eed1234U, 0xdeadbeefU] {
    let mut state = seed
    for index in 0..<1024 {
      let length = index % 96 + 1
      for offset in 0..<length {
        state = state * 1664525U + 1013904223U
        buffer[offset] = alphabet[(state >> 16).reinterpret_as_int() %
          alphabet.length()]
      }
      let bytes = Bytes::from_array(buffer[:length])
      checks += verify_expression_modes(bytes)
    }
  }
  assert_eq(checks, 24576)
}
