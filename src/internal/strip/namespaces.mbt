///|
/// Test only explicit syntax when classifying a namespace as erasable.
fn type_only_namespace(
  tree : @ast.Tree,
  id : @ast.NodeId,
) -> Bool raise @ast.AstError {
  for id = id {
    match tree.data(id) {
      NamespaceDeclaration(_, _, Some(body)) => continue body
      NamespaceBody(items) => {
        for i in 0..<items.length() {
          let item = tree.list_at(items, i)
          if !erased_child(tree, item) {
            return false
          }
        }
        return true
      }
      _ => return false
    }
  }
}
