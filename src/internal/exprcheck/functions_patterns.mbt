///|
fn element_nodes(
  result : @parser.ParseResult,
  range : @ast.IndexRange,
  expected : Json,
) -> Unit raise {
  guard expected is Array(values) else {
    fail("reference elements must be a list")
  }
  assert_eq(values.length(), range.length())
  for index in 0..<range.length() {
    let id = result.tree.list_at(range, index)
    if values[index] is Null {
      assert_eq(result.tree.kind(id), ArrayHole)
      let span = result.tree.span(id)
      assert_eq(span.start, span.end)
      assert_true(span.start < result.source().length())
      assert_eq(result.source().bytes()[span.start], b',')
      assert_eq(result.tree.flags(id), @ast.SYNTHETIC)
    } else {
      verify_node(result, id, values[index])
    }
  }
}

///|
/// Compare complete function, pattern and expression fields from independent JSON.
fn verify_function_pattern_node(
  result : @parser.ParseResult,
  id : @ast.NodeId,
  expected : Json,
) -> Unit raise {
  let tree = result.tree
  let span = tree.span(id)
  match tree.data(id) {
    FunctionDeclaration(name, types, parameters, return_type, body)
    | FunctionExpression(name, types, parameters, return_type, body) => {
      let value = fields(expected, [
        "type", "start", "end", "id", "generator", "async", "params", "body", "expression",
      ])
      same_span(
        expected,
        span,
        if tree.kind(id) == FunctionDeclaration {
          "FunctionDeclaration"
        } else {
          "FunctionExpression"
        },
      )
      assert_eq(types.length(), 0)
      assert_true(return_type is None)
      nullable_node(result, name, value["id"])
      list_nodes(result, parameters, value["params"])
      verify_node(result, body, value["body"])
      bool_field((tree.flags(id) & @ast.GENERATOR) != 0U, value["generator"])
      bool_field((tree.flags(id) & @ast.ASYNC) != 0U, value["async"])
      bool_field(false, value["expression"])
    }
    ArrowFunctionExpression(types, parameters, return_type, body, expression) => {
      let value = fields(expected, [
        "type", "start", "end", "id", "generator", "async", "params", "body", "expression",
      ])
      same_span(expected, span, "ArrowFunctionExpression")
      assert_eq(types.length(), 0)
      assert_true(return_type is None)
      assert_true(value["id"] is Null)
      bool_field(false, value["generator"])
      bool_field((tree.flags(id) & @ast.ASYNC) != 0U, value["async"])
      bool_field(expression, value["expression"])
      list_nodes(result, parameters, value["params"])
      verify_node(result, body, value["body"])
    }
    ArrayExpression(elements) | ArrayPattern(elements) => {
      let value = fields(expected, ["type", "start", "end", "elements"])
      same_span(
        expected,
        span,
        if tree.kind(id) == ArrayPattern {
          "ArrayPattern"
        } else {
          "ArrayExpression"
        },
      )
      element_nodes(result, elements, value["elements"])
    }
    ObjectPattern(properties) => {
      let value = fields(expected, ["type", "start", "end", "properties"])
      same_span(expected, span, "ObjectPattern")
      list_nodes(result, properties, value["properties"])
    }
    ObjectProperty(key, body, kind, is_method, shorthand, computed) => {
      let value = fields(expected, [
        "type", "start", "end", "kind", "key", "value", "method", "shorthand", "computed",
      ])
      same_span(expected, span, "Property")
      assert_eq(
        text(value["kind"]),
        match kind {
          Init => "init"
          Get => "get"
          Set => "set"
        },
      )
      verify_node(result, key, value["key"])
      verify_node(result, body, value["value"])
      bool_field(is_method, value["method"])
      bool_field(shorthand, value["shorthand"])
      bool_field(computed, value["computed"])
    }
    PatternProperty(key, body, shorthand, computed) => {
      let value = fields(expected, [
        "type", "start", "end", "kind", "key", "value", "method", "shorthand", "computed",
      ])
      same_span(expected, span, "Property")
      assert_eq(text(value["kind"]), "init")
      verify_node(result, key, value["key"])
      verify_node(result, body, value["value"])
      bool_field(false, value["method"])
      bool_field(shorthand, value["shorthand"])
      bool_field(computed, value["computed"])
    }
    AssignmentPattern(left, right) => {
      let value = fields(expected, ["type", "start", "end", "left", "right"])
      same_span(expected, span, "AssignmentPattern")
      verify_node(result, left, value["left"])
      verify_node(result, right, value["right"])
    }
    SpreadElement(argument)
    | RestElement(argument)
    | AwaitExpression(argument) => {
      let value = fields(expected, ["type", "start", "end", "argument"])
      same_span(
        expected,
        span,
        match tree.kind(id) {
          SpreadElement => "SpreadElement"
          RestElement => "RestElement"
          _ => "AwaitExpression"
        },
      )
      verify_node(result, argument, value["argument"])
    }
    YieldExpression(argument, delegate) => {
      let value = fields(expected, [
        "type", "start", "end", "argument", "delegate",
      ])
      same_span(expected, span, "YieldExpression")
      nullable_node(result, argument, value["argument"])
      bool_field(delegate, value["delegate"])
    }
    UnaryExpression(argument, operator) => {
      let value = fields(expected, [
        "type", "start", "end", "argument", "operator", "prefix",
      ])
      same_span(expected, span, "UnaryExpression")
      verify_node(result, argument, value["argument"])
      assert_eq(text(value["operator"]), operator.spelling())
      bool_field(true, value["prefix"])
    }
    NewExpression(callee, arguments, has_arguments) => {
      let value = fields(expected, [
        "type", "start", "end", "callee", "arguments",
      ])
      same_span(expected, span, "NewExpression")
      verify_node(result, callee, value["callee"])
      list_nodes(result, arguments, value["arguments"])
      assert_eq(has_arguments, span.end > tree.span(callee).end)
    }
    MetaProperty(meta, property) => {
      let value = fields(expected, ["type", "start", "end", "meta", "property"])
      same_span(expected, span, "MetaProperty")
      verify_node(result, meta, value["meta"])
      verify_node(result, property, value["property"])
    }
    ThisExpression | SuperExpression => {
      ignore(fields(expected, ["type", "start", "end"]))
      same_span(
        expected,
        span,
        if tree.kind(id) == SuperExpression {
          "Super"
        } else {
          "ThisExpression"
        },
      )
    }
    RegExpLiteral(pattern, mask) => {
      let value = fields(expected, [
        "type", "start", "end", "value", "raw", "regex",
      ])
      same_span(expected, span, "Literal")
      let raw = @utf8.decode(tree.raw_text(id))
      assert_eq(raw, text(value["raw"]))
      assert_eq(text(value["value"]), "(RegExp) " + raw)
      let parts = fields(value["regex"], ["pattern", "flags"])
      assert_eq(
        text(parts["pattern"]),
        @utf8.decode(result.source().slice(pattern).unwrap()),
      )
      let flags = result.source().bytes()[pattern.end + 1:span.end]
      assert_eq(text(parts["flags"]), @utf8.decode(flags))
      let mut actual_mask = 0U
      for byte in flags {
        let flag = @lexer.regexp_flag(byte)
        assert_true(flag != 0U && (actual_mask & flag) == 0U)
        actual_mask = actual_mask | flag
      }
      assert_eq(mask, actual_mask)
    }
    ErrorNode => {
      ignore(fields(expected, ["type", "start", "end"]))
      same_span(expected, span, "ErrorNode")
      assert_eq(tree.flags(id) & @ast.RECOVERED, @ast.RECOVERED)
    }
    _ =>
      fail(
        "node kind is outside the locked reference adapter: \{Repr(tree.kind(id))}",
      )
  }
}
