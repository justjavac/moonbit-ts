///|
/// Detect a committed `type` modifier in a module declaration or specifier.
fn module_type_only(
  tree : @ast.Tree,
  id : @ast.NodeId,
) -> Bool raise @ast.AstError {
  (tree.flags(id) & @ast.TYPE_ONLY_MODULE) != 0U
}

///|
/// Erase adjacent marked named specifiers and one bordering comma per run.
/// The surrounding braces, module request and attributes keep their old spans.
fn RangePlanner::module_specifiers(
  self : RangePlanner,
  owner : @ast.NodeId,
  items : @ast.IndexRange,
) -> Unit raise {
  let mut i = 0
  while i < items.length() {
    let first = self.tree.list_at(items, i)
    if !module_type_only(self.tree, first) {
      i += 1
      continue
    }
    let mut start = self.tree.span(first).start
    let mut end = self.tree.span(first).end
    let follows_named = i > 0 &&
      self.tree.kind(self.tree.list_at(items, i - 1))
      is (ImportSpecifier | ExportSpecifier)
    i += 1
    while i < items.length() {
      let next = self.tree.list_at(items, i)
      if !module_type_only(self.tree, next) {
        break
      }
      end = self.tree.span(next).end
      i += 1
    }
    if follows_named {
      start = self.mark(owner, self.token_at_or_after(start) - 1, Comma).start
    } else {
      let after = self.token_at_or_after(end)
      if self.tokens.get(after) is Some({ kind: Comma, span, .. }) {
        end = span.end
      }
    }
    self.add(owner, ModuleSpecifier, start, end)
  }
}

///|
fn runtime_specifier_count(
  tree : @ast.Tree,
  items : @ast.IndexRange,
) -> Int32 raise @ast.AstError {
  let mut count = items.length()
  for i in 0..<items.length() {
    if module_type_only(tree, tree.list_at(items, i)) {
      count -= 1
    }
  }
  count
}
