///|
/// Compare all fields of an undecorated class/member snapshot; unknown fields fail.
fn verify_class_field_node(
  result : @parser.ParseResult,
  id : @ast.NodeId,
  expected : Json,
) -> Unit raise {
  let tree = result.tree
  match tree.data(id) {
    ClassDeclaration(name, super_class, body)
    | ClassExpression(name, super_class, body) => {
      let value = fields(expected, [
        "type", "start", "end", "decorators", "id", "superClass", "body",
      ])
      same_span(
        expected,
        tree.span(id),
        if tree.kind(id) == ClassDeclaration {
          "ClassDeclaration"
        } else {
          "ClassExpression"
        },
      )
      assert_true(
        value["decorators"] is Array(decorators) && decorators.is_empty(),
      )
      nullable_node(result, name, value["id"])
      nullable_node(result, super_class, value["superClass"])
      verify_node(result, body, value["body"])
    }
    ClassBody(members) => {
      let value = fields(expected, ["type", "start", "end", "body"])
      same_span(expected, tree.span(id), "ClassBody")
      list_nodes(result, members, value["body"])
    }
    StaticBlock(body) => {
      let value = fields(expected, ["type", "start", "end", "body"])
      same_span(expected, tree.span(id), "StaticBlock")
      list_nodes(result, body, value["body"])
    }
    PropertyDefinition(key, initializer, computed, is_static) => {
      let value = fields(expected, [
        "type", "start", "end", "decorators", "key", "value", "computed", "static",
      ])
      same_span(expected, tree.span(id), "PropertyDefinition")
      assert_true(
        value["decorators"] is Array(decorators) && decorators.is_empty(),
      )
      verify_node(result, key, value["key"])
      nullable_node(result, initializer, value["value"])
      bool_field(computed, value["computed"])
      bool_field(is_static, value["static"])
      if !computed && tree.kind(key) == Identifier {
        assert_eq(tree.identifier_role(key), Name)
      }
    }
    MethodDefinition(key, function, kind, computed, is_static) => {
      let value = fields(expected, [
        "type", "start", "end", "decorators", "key", "value", "kind", "computed",
        "static",
      ])
      same_span(expected, tree.span(id), "MethodDefinition")
      assert_true(
        value["decorators"] is Array(decorators) && decorators.is_empty(),
      )
      assert_eq(
        text(value["kind"]),
        match kind {
          Method => "method"
          Get => "get"
          Set => "set"
          Constructor => "constructor"
        },
      )
      verify_node(result, key, value["key"])
      verify_node(result, function, value["value"])
      bool_field(computed, value["computed"])
      bool_field(is_static, value["static"])
      if !computed && tree.kind(key) == Identifier {
        assert_eq(tree.identifier_role(key), Name)
      }
    }
    _ => fail("outside the complete class/member reference adapter")
  }
}
