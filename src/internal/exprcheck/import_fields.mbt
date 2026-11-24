///|
/// Compare an independent phase value without interpreting the input source.
fn verify_import_phase(
  tree : @ast.Tree,
  id : @ast.NodeId,
  expected : Json,
) -> Unit raise {
  match tree.import_phase(id) {
    Evaluate => assert_true(expected is Null)
    Source => assert_eq(expected, @json.to_json("source"))
    Defer => assert_eq(expected, @json.to_json("defer"))
  }
}

///|
/// Compare complete JS import snapshots and the native role/phase distinctions.
fn verify_import_node(
  result : @parser.ParseResult,
  id : @ast.NodeId,
  expected : Json,
) -> Unit raise {
  let tree = result.tree
  match tree.data(id) {
    ImportDeclaration(specifiers, source, attributes) => {
      let value = fields(expected, [
        "type", "start", "end", "specifiers", "source", "attributes", "phase",
      ])
      same_span(expected, tree.span(id), "ImportDeclaration")
      verify_import_phase(tree, id, value["phase"])
      list_nodes(result, specifiers, value["specifiers"])
      verify_node(result, source, value["source"])
      match attributes {
        Absent =>
          assert_true(
            value["attributes"] is Array(entries) && entries.is_empty(),
          )
        Present(entries) | LegacyAssert(entries) =>
          list_nodes(result, entries, value["attributes"])
      }
    }
    ImportDefaultSpecifier(binding) | ImportNamespaceSpecifier(binding) => {
      let value = fields(expected, ["type", "start", "end", "local"])
      same_span(
        expected,
        tree.span(id),
        if tree.kind(id) == ImportDefaultSpecifier {
          "ImportDefaultSpecifier"
        } else {
          "ImportNamespaceSpecifier"
        },
      )
      assert_eq(tree.identifier_role(binding), Binding)
      verify_node(result, binding, value["local"])
    }
    ImportSpecifier(imported, binding) => {
      let value = fields(expected, ["type", "start", "end", "imported", "local"])
      same_span(expected, tree.span(id), "ImportSpecifier")
      if tree.kind(imported) == Identifier {
        assert_eq(tree.identifier_role(imported), Name)
      }
      assert_eq(tree.identifier_role(binding), Binding)
      verify_node(result, imported, value["imported"])
      verify_node(result, binding, value["local"])
    }
    ImportAttribute(key, value_node) => {
      let value = fields(expected, ["type", "start", "end", "key", "value"])
      same_span(expected, tree.span(id), "ImportAttribute")
      if tree.kind(key) == Identifier {
        assert_eq(tree.identifier_role(key), Name)
      }
      verify_node(result, key, value["key"])
      verify_node(result, value_node, value["value"])
    }
    _ => fail("outside the complete standard JS import adapter")
  }
}
