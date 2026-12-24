///|
/// Check a pinned ordinary-expression snapshot without dropping unknown fields.
pub fn verify_snapshot(
  result : @parser.ParseResult,
  expected : Json,
) -> Unit raise {
  result.tree.validate()
  assert_false(result.has_errors())
  let root = fields(expected, ["program", "comments", "diagnostics"])
  verify_node(result, result.tree.root(), root["program"])
  guard root["comments"] is Array(comments) &&
    root["diagnostics"] is Array(diagnostics) else {
    fail("reference comments/diagnostics missing")
  }
  assert_eq(comments.length(), 0)
  assert_eq(diagnostics.length(), 0)
  assert_eq(result.comments().length(), 0)
  assert_eq(result.diagnostics().length(), 0)
}

///|
fn verify_node(
  result : @parser.ParseResult,
  id : @ast.NodeId,
  expected : Json,
) -> Unit raise {
  let tree = result.tree
  let span = tree.span(id)
  match tree.data(id) {
    Program(body, lang, source_type) => {
      assert_eq(lang, result.lang)
      assert_eq(source_type, result.source_type)
      let value = fields(expected, [
        "type", "start", "end", "sourceType", "hashbang", "body",
      ])
      same_span(expected, span, "Program")
      assert_eq(
        value["sourceType"],
        @json.to_json(if source_type == Module { "module" } else { "script" }),
      )
      assert_true(value["hashbang"] is Null)
      list_nodes(result, body, value["body"])
    }
    ExpressionStatement(expression) => {
      let value = match expected {
        { "directive": String(directive), .. } => {
          let flags = tree.flags(id)
          assert_true((flags & @ast.DIRECTIVE) != 0U)
          assert_eq(
            (flags & @ast.USE_STRICT_DIRECTIVE) != 0U,
            directive == "use strict",
          )
          let raw = @utf8.decode(tree.raw_text(expression))
          assert_eq(raw[1:raw.length() - 1].to_owned(), directive)
          fields(expected, ["type", "start", "end", "expression", "directive"])
        }
        _ => fields(expected, ["type", "start", "end", "expression"])
      }
      same_span(expected, span, "ExpressionStatement")
      verify_node(result, expression, value["expression"])
    }
    ReturnStatement(argument) => {
      let value = fields(expected, ["type", "start", "end", "argument"])
      same_span(expected, span, "ReturnStatement")
      match argument {
        Some(argument) => verify_node(result, argument, value["argument"])
        None => assert_true(value["argument"] is Null)
      }
    }
    Identifier(_) => {
      let value = fields(expected, ["type", "start", "end", "name"])
      same_span(expected, span, "Identifier")
      identifier(result, id, value["name"])
    }
    NumericLiteral(_) => {
      let value = fields(expected, ["type", "start", "end", "value", "raw"])
      same_span(expected, span, "Literal")
      let raw = @utf8.decode(tree.raw_text(id))
      assert_eq(raw, text(value["raw"]))
      let number = reference_number(raw)
      assert_eq(@json.to_json(number), value["value"])
    }
    PrivateIdentifier(_) => {
      let value = fields(expected, ["type", "start", "end", "name"])
      same_span(expected, span, "PrivateIdentifier")
      let raw = tree.raw_text(id)
      let mut flags = 0U
      for byte in raw {
        if byte == b'\\' {
          flags = @lexer.HAS_ESCAPE
        }
      }
      let token : @lexer.Token = { kind: PrivateIdentifier, span, flags, }
      assert_eq(
        token.identifier_text(result.source()),
        @utf8.encode(text(value["name"]))[:],
      )
    }
    BigIntLiteral(_) => {
      let value = fields(expected, [
        "type", "start", "end", "value", "raw", "bigint",
      ])
      same_span(expected, span, "Literal")
      let raw = @utf8.decode(tree.raw_text(id))
      assert_eq(raw, text(value["raw"]))
      // These complete pinned inputs use decimal BigInts. Radix/separator
      // spellings retain their separate native lexical/raw tests.
      assert_true(raw.length() >= 2 && raw.has_suffix("n"))
      let digits = raw[:raw.length() - 1].to_owned()
      assert_true(digits.iter().all(c => c is ('0'..<='9')))
      assert_eq(digits, text(value["bigint"]))
      assert_eq("(BigInt) " + raw, text(value["value"]))
    }
    StringLiteral(_) => {
      let value = fields(expected, ["type", "start", "end", "value", "raw"])
      same_span(expected, span, "Literal")
      assert_eq(tree.raw_text(id), @utf8.encode(text(value["raw"]))[:])
      let token : @lexer.Token = { kind: StringLiteral, span, flags: 0U, }
      units(token.string_text(result.source()), value["value"])
    }
    BinaryExpression(left, right, operator)
    | LogicalExpression(left, right, operator)
    | AssignmentExpression(left, right, operator) => {
      let value = fields(expected, [
        "type", "start", "end", "left", "right", "operator",
      ])
      same_span(
        expected,
        span,
        match tree.kind(id) {
          BinaryExpression => "BinaryExpression"
          LogicalExpression => "LogicalExpression"
          _ => "AssignmentExpression"
        },
      )
      verify_node(result, left, value["left"])
      verify_node(result, right, value["right"])
      assert_eq(text(value["operator"]), operator.spelling())
    }
    ParenthesizedExpression(expression) => {
      let value = fields(expected, ["type", "start", "end", "expression"])
      same_span(expected, span, "ParenthesizedExpression")
      verify_node(result, expression, value["expression"])
    }
    ConditionalExpression(condition, consequent, alternate) => {
      let value = fields(expected, [
        "type", "start", "end", "test", "consequent", "alternate",
      ])
      same_span(expected, span, "ConditionalExpression")
      verify_node(result, condition, value["test"])
      verify_node(result, consequent, value["consequent"])
      verify_node(result, alternate, value["alternate"])
    }
    SequenceExpression(expressions) => {
      let value = fields(expected, ["type", "start", "end", "expressions"])
      same_span(expected, span, "SequenceExpression")
      list_nodes(result, expressions, value["expressions"])
    }
    CallExpression(callee, arguments, optional) => {
      let value = fields(expected, [
        "type", "start", "end", "callee", "arguments", "optional",
      ])
      same_span(expected, span, "CallExpression")
      verify_node(result, callee, value["callee"])
      list_nodes(result, arguments, value["arguments"])
      bool_field(optional, value["optional"])
    }
    MemberExpression(object_node, property, computed, optional) => {
      let value = fields(expected, [
        "type", "start", "end", "object", "property", "computed", "optional",
      ])
      same_span(expected, span, "MemberExpression")
      verify_node(result, object_node, value["object"])
      verify_node(result, property, value["property"])
      bool_field(computed, value["computed"])
      bool_field(optional, value["optional"])
    }
    ChainExpression(expression) => {
      let value = fields(expected, ["type", "start", "end", "expression"])
      same_span(expected, span, "ChainExpression")
      verify_node(result, expression, value["expression"])
    }
    ImportExpression(source, options) => {
      let value = fields(expected, [
        "type", "start", "end", "source", "options", "phase",
      ])
      same_span(expected, span, "ImportExpression")
      verify_node(result, source, value["source"])
      match options {
        Some(options) => verify_node(result, options, value["options"])
        None => assert_true(value["options"] is Null)
      }
      verify_import_phase(tree, id, value["phase"])
    }
    TaggedTemplateExpression(tag, quasi) => {
      let value = fields(expected, ["type", "start", "end", "tag", "quasi"])
      same_span(expected, span, "TaggedTemplateExpression")
      verify_node(result, tag, value["tag"])
      verify_node(result, quasi, value["quasi"])
    }
    TemplateLiteral(quasis, expressions) => {
      let value = fields(expected, [
        "type", "start", "end", "quasis", "expressions",
      ])
      same_span(expected, span, "TemplateLiteral")
      list_nodes(result, quasis, value["quasis"])
      list_nodes(result, expressions, value["expressions"])
    }
    TemplateElement(raw, role, invalid) => {
      let value = fields(expected, ["type", "start", "end", "value", "tail"])
      // ESTree gives a quasi's content span; MoonBit also retains the whole
      // lexical token span, so this explicit adapter compares its raw span.
      same_span(expected, raw, "TemplateElement")
      bool_field(role is (NoSubstitution | Tail), value["tail"])
      let strings = fields(value["value"], ["raw", "cooked"])
      let kind : @lexer.TokenKind = match role {
        NoSubstitution => NoSubstitutionTemplate
        Head => TemplateHead
        Middle => TemplateMiddle
        Tail => TemplateTail
      }
      let token : @lexer.Token = {
        kind,
        span,
        flags: if invalid {
          @lexer.INVALID_ESCAPE
        } else {
          0U
        },
      }
      units(token.template_raw_text(result.source()), strings["raw"])
      match token.template_text(result.source()) {
        Some(cooked) => units(cooked, strings["cooked"])
        None => assert_true(strings["cooked"] is Null)
      }
    }
    ClassDeclaration(_, _, _)
    | ClassExpression(_, _, _)
    | ClassBody(_)
    | StaticBlock(_)
    | PropertyDefinition(_, _, _, _)
    | MethodDefinition(_, _, _, _, _) =>
      verify_class_field_node(result, id, expected)
    ImportDeclaration(_, _, _)
    | ImportDefaultSpecifier(_)
    | ImportNamespaceSpecifier(_)
    | ImportSpecifier(_, _)
    | ImportAttribute(_, _) => verify_import_node(result, id, expected)
    ExportNamedDeclaration(_, _, _, _)
    | ExportDefaultDeclaration(_)
    | ExportAllDeclaration(_, _, _)
    | ExportSpecifier(_, _) => verify_export_node(result, id, expected)
    _ => verify_statement_node(result, id, expected)
  }
}
