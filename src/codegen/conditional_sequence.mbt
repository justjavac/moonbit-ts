///|
/// Keep the test above conditional precedence and both branches at assignment.
fn Printer::conditional(
  self : Printer,
  condition : @ast.NodeId,
  consequent : @ast.NodeId,
  alternate : @ast.NodeId,
  end : Int32,
  parent : Int32,
  leading~ : Bool = false,
) -> Unit raise @ast.AstError {
  let parens = 3 < parent
  if parens {
    self.write(b"(")
  }
  self.expression(condition, 4, leading=leading && !parens)
  self.write(if self.compact { b"?" } else { b" ? " })
  self.expression(consequent, 2)
  self.write(if self.compact { b":" } else { b" : " })
  self.expression(alternate, 2)
  if parens {
    self.comments_before(end)
    self.write(b")")
  }
}

///|
/// Commas inside an item require grouping independently of the enclosing list.
fn Printer::sequence(
  self : Printer,
  expressions : @ast.IndexRange,
  end : Int32,
  parent : Int32,
  leading~ : Bool = false,
) -> Unit raise @ast.AstError {
  let parens = 1 < parent
  if parens {
    self.write(b"(")
  }
  for i in 0..<expressions.length() {
    if i > 0 {
      self.write(if self.compact { b"," } else { b", " })
    }
    self.expression(
      self.tree.list_at(expressions, i),
      2,
      leading=leading && !parens && i == 0,
    )
  }
  if parens {
    self.comments_before(end)
    self.write(b")")
  }
}
