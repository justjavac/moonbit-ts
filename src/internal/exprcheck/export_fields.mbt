///|
fn export_slot(
  result : @parser.ParseResult,
  slot : @ast.NodeSlot,
  expected : Json,
) -> Unit raise {
  match slot {
    Absent => assert_true(expected is Null)
    Present(child) => verify_node(result, child, expected)
  }
}

///|
fn export_attributes(
  result : @parser.ParseResult,
  attributes : @ast.ImportAttributes,
  expected : Json,
) -> Unit raise {
  match attributes {
    Absent => assert_true(expected is Array(items) && items.is_empty())
    Present(items) | LegacyAssert(items) => list_nodes(result, items, expected)
  }
}

///|
/// Verify complete standard export fields, byte spans and source-dependent roles.
fn verify_export_node(
  result : @parser.ParseResult,
  id : @ast.NodeId,
  expected : Json,
) -> Unit raise {
  let tree = result.tree
  match tree.data(id) {
    ExportNamedDeclaration(declaration, specifiers, source, attributes) => {
      let value = fields(expected, [
        "type", "start", "end", "declaration", "specifiers", "source", "attributes",
      ])
      same_span(expected, tree.span(id), "ExportNamedDeclaration")
      export_slot(result, declaration, value["declaration"])
      list_nodes(result, specifiers, value["specifiers"])
      export_slot(result, source, value["source"])
      export_attributes(result, attributes, value["attributes"])
      for index in 0..<specifiers.length() {
        guard tree.data(tree.list_at(specifiers, index))
          is ExportSpecifier(origin, _) else {
          fail("export child kind changed")
        }
        if tree.kind(origin) == Identifier {
          assert_eq(
            tree.identifier_role(origin),
            if source is Present(_) {
              Name
            } else {
              Reference
            },
          )
        }
      }
    }
    ExportDefaultDeclaration(child) => {
      let value = fields(expected, ["type", "start", "end", "declaration"])
      same_span(expected, tree.span(id), "ExportDefaultDeclaration")
      verify_node(result, child, value["declaration"])
    }
    ExportAllDeclaration(exported, source, attributes) => {
      let value = fields(expected, [
        "type", "start", "end", "exported", "source", "attributes",
      ])
      same_span(expected, tree.span(id), "ExportAllDeclaration")
      export_slot(result, exported, value["exported"])
      if exported is Present(name) && tree.kind(name) == Identifier {
        assert_eq(tree.identifier_role(name), Name)
      }
      verify_node(result, source, value["source"])
      export_attributes(result, attributes, value["attributes"])
    }
    ExportSpecifier(origin, exported) => {
      let value = fields(expected, ["type", "start", "end", "local", "exported"])
      same_span(expected, tree.span(id), "ExportSpecifier")
      if tree.kind(exported) == Identifier {
        assert_eq(tree.identifier_role(exported), Name)
      }
      verify_node(result, origin, value["local"])
      verify_node(result, exported, value["exported"])
    }
    _ => fail("outside standard export reference adapter")
  }
}
