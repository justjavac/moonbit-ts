///|
fn nullable_node(
  result : @parser.ParseResult,
  actual : @ast.NodeId?,
  expected : Json,
) -> Unit raise {
  match actual {
    Some(id) => verify_node(result, id, expected)
    None => assert_true(expected is Null)
  }
}

///|
/// Verify ordinary statement fields against independent ESTree expectations.
fn verify_statement_node(
  result : @parser.ParseResult,
  id : @ast.NodeId,
  expected : Json,
) -> Unit raise {
  let tree = result.tree
  let span = tree.span(id)
  match tree.data(id) {
    VariableDeclarator(binding, initializer) => {
      let value = fields(expected, ["type", "start", "end", "id", "init"])
      same_span(expected, span, "VariableDeclarator")
      verify_node(result, binding, value["id"])
      nullable_node(result, initializer, value["init"])
    }
    VariableStatement(kind, declarations) => {
      let value = fields(expected, [
        "type", "start", "end", "kind", "declarations",
      ])
      same_span(expected, span, "VariableDeclaration")
      assert_eq(
        text(value["kind"]),
        match kind {
          Var => "var"
          Let => "let"
          Const => "const"
          Using => "using"
          AwaitUsing => "await using"
        },
      )
      list_nodes(result, declarations, value["declarations"])
    }
    Block(body) => {
      let value = fields(expected, ["type", "start", "end", "body"])
      same_span(expected, span, "BlockStatement")
      list_nodes(result, body, value["body"])
    }
    FunctionDeclaration(name, types, parameters, return_type, body) => {
      let value = fields(expected, [
        "type", "start", "end", "id", "generator", "async", "params", "body", "expression",
      ])
      same_span(expected, span, "FunctionDeclaration")
      assert_eq(types.length(), 0)
      assert_true(return_type is None)
      nullable_node(result, name, value["id"])
      list_nodes(result, parameters, value["params"])
      verify_node(result, body, value["body"])
      bool_field(false, value["generator"])
      bool_field(false, value["async"])
      bool_field(false, value["expression"])
    }
    EmptyStatement | DebuggerStatement => {
      ignore(fields(expected, ["type", "start", "end"]))
      same_span(
        expected,
        span,
        if tree.kind(id) == EmptyStatement {
          "EmptyStatement"
        } else {
          "DebuggerStatement"
        },
      )
    }
    IfStatement(condition, consequent, alternate) => {
      let value = fields(expected, [
        "type", "start", "end", "test", "consequent", "alternate",
      ])
      same_span(expected, span, "IfStatement")
      verify_node(result, condition, value["test"])
      verify_node(result, consequent, value["consequent"])
      nullable_node(result, alternate, value["alternate"])
    }
    WhileStatement(condition, body) | DoWhileStatement(body, condition) => {
      let value = fields(expected, ["type", "start", "end", "test", "body"])
      same_span(
        expected,
        span,
        if tree.kind(id) == WhileStatement {
          "WhileStatement"
        } else {
          "DoWhileStatement"
        },
      )
      verify_node(result, condition, value["test"])
      verify_node(result, body, value["body"])
    }
    ForStatement(initializer, condition, update, body) => {
      let value = fields(expected, [
        "type", "start", "end", "init", "test", "update", "body",
      ])
      same_span(expected, span, "ForStatement")
      nullable_node(result, initializer, value["init"])
      nullable_node(result, condition, value["test"])
      nullable_node(result, update, value["update"])
      verify_node(result, body, value["body"])
    }
    ForInStatement(left, right, body) => {
      let value = fields(expected, [
        "type", "start", "end", "left", "right", "body",
      ])
      same_span(expected, span, "ForInStatement")
      verify_node(result, left, value["left"])
      verify_node(result, right, value["right"])
      verify_node(result, body, value["body"])
    }
    ForOfStatement(left, right, body, await_iteration) => {
      let value = fields(expected, [
        "type", "start", "end", "left", "right", "body", "await",
      ])
      same_span(expected, span, "ForOfStatement")
      verify_node(result, left, value["left"])
      verify_node(result, right, value["right"])
      verify_node(result, body, value["body"])
      bool_field(await_iteration, value["await"])
    }
    SwitchStatement(condition, cases) => {
      let value = fields(expected, [
        "type", "start", "end", "discriminant", "cases",
      ])
      same_span(expected, span, "SwitchStatement")
      verify_node(result, condition, value["discriminant"])
      list_nodes(result, cases, value["cases"])
    }
    SwitchCase(condition, consequent) => {
      let value = fields(expected, [
        "type", "start", "end", "test", "consequent",
      ])
      same_span(expected, span, "SwitchCase")
      nullable_node(result, condition, value["test"])
      list_nodes(result, consequent, value["consequent"])
    }
    TryStatement(block, handler, finalizer) => {
      let value = fields(expected, [
        "type", "start", "end", "block", "handler", "finalizer",
      ])
      same_span(expected, span, "TryStatement")
      verify_node(result, block, value["block"])
      nullable_node(result, handler, value["handler"])
      nullable_node(result, finalizer, value["finalizer"])
    }
    CatchClause(parameter, body) => {
      let value = fields(expected, ["type", "start", "end", "param", "body"])
      same_span(expected, span, "CatchClause")
      nullable_node(result, parameter, value["param"])
      verify_node(result, body, value["body"])
    }
    WithStatement(object_node, body) => {
      let value = fields(expected, ["type", "start", "end", "object", "body"])
      same_span(expected, span, "WithStatement")
      verify_node(result, object_node, value["object"])
      verify_node(result, body, value["body"])
    }
    ThrowStatement(argument) => {
      let value = fields(expected, ["type", "start", "end", "argument"])
      same_span(expected, span, "ThrowStatement")
      verify_node(result, argument, value["argument"])
    }
    BreakStatement(label) | ContinueStatement(label) => {
      let value = fields(expected, ["type", "start", "end", "label"])
      same_span(
        expected,
        span,
        if tree.kind(id) == BreakStatement {
          "BreakStatement"
        } else {
          "ContinueStatement"
        },
      )
      nullable_node(result, label, value["label"])
    }
    LabeledStatement(label, body) => {
      let value = fields(expected, ["type", "start", "end", "label", "body"])
      same_span(expected, span, "LabeledStatement")
      verify_node(result, label, value["label"])
      verify_node(result, body, value["body"])
    }
    ObjectExpression(properties) => {
      let value = fields(expected, ["type", "start", "end", "properties"])
      same_span(expected, span, "ObjectExpression")
      list_nodes(result, properties, value["properties"])
    }
    UpdateExpression(argument, operator, prefix) => {
      let value = fields(expected, [
        "type", "start", "end", "argument", "operator", "prefix",
      ])
      same_span(expected, span, "UpdateExpression")
      verify_node(result, argument, value["argument"])
      assert_eq(text(value["operator"]), operator.spelling())
      bool_field(prefix, value["prefix"])
    }
    BooleanLiteral(value) => {
      let reference = fields(expected, ["type", "start", "end", "value", "raw"])
      same_span(expected, span, "Literal")
      bool_field(value, reference["value"])
      assert_eq(tree.raw_text(id), @utf8.encode(text(reference["raw"]))[:])
    }
    NullLiteral => {
      let reference = fields(expected, ["type", "start", "end", "value", "raw"])
      same_span(expected, span, "Literal")
      assert_true(reference["value"] is Null)
      assert_eq(tree.raw_text(id), @utf8.encode(text(reference["raw"]))[:])
    }
    _ => fail("node kind is outside the locked reference adapter")
  }
}
