///|
/// Compare each field of an undecorated ES class snapshot; unknown fields fail.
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
    _ => fail("outside the complete class/field reference adapter")
  }
}
