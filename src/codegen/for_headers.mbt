///|
/// Detect In only through the productions inheriting a for-init NoIn context.
fn Printer::outer_in(
  self : Printer,
  id : @ast.NodeId,
) -> Bool raise @ast.AstError {
  self.enter()
  let result = match self.tree.data(id) {
    BinaryExpression(_, _, In) => true
    BinaryExpression(left, right, _)
    | LogicalExpression(left, right, _)
    | AssignmentExpression(left, right, _) =>
      self.outer_in(left) || self.outer_in(right)
    ConditionalExpression(condition, _, alternate) =>
      self.outer_in(condition) || self.outer_in(alternate)
    SequenceExpression(items) => {
      let mut result = false
      for index in 0..<items.length() {
        if self.outer_in(self.tree.list_at(items, index)) {
          result = true
          break
        }
      }
      result
    }
    ChainExpression(inner) => self.outer_in(inner)
    YieldExpression(Some(argument), _) => self.outer_in(argument)
    ArrowFunctionExpression(_, _, _, body, true) => self.outer_in(body)
    _ => false
  }
  self.depth -= 1
  result
}

///|
/// Emit a classic-for expression with the required +In grouping island.
fn Printer::for_initializer(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  if self.outer_in(id) {
    self.grouped(id)
  } else {
    self.expression(id, 1)
  }
}

///|
/// Emit variable declarations without the statement's terminal semicolon.
fn Printer::variable_header(
  self : Printer,
  id : @ast.NodeId,
  require_initializer~ : Bool,
  no_in~ : Bool,
) -> Unit raise @ast.AstError {
  guard self.tree.data(id) is VariableStatement(kind, declarations) &&
    declarations.length() > 0 else {
    raise InvalidPayload
  }
  self.comments_before(self.tree.span(id).start)
  self.write(
    match kind {
      Var => b"var"
      Let => b"let"
      Const => b"const"
    },
  )
  self.write(b" ")
  for index in 0..<declarations.length() {
    if index > 0 {
      self.write(if self.compact { b"," } else { b", " })
    }
    self.declaration(
      self.tree.list_at(declarations, index),
      require_initializer && kind == Const,
      no_in~,
    )
  }
}

///|
/// Restore for-of lookahead grouping for literal let prefixes and bare async.
fn Printer::for_of_group(
  self : Printer,
  id : @ast.NodeId,
) -> Bool raise @ast.AstError {
  if self.tree.kind(id) == Identifier && self.tree.raw_text(id) == b"async" {
    return true
  }
  for current = id {
    match self.tree.data(current) {
      Identifier(_) => break self.tree.raw_text(current) == b"let"
      MemberExpression(object_node, _, _, _)
      | CallExpression(object_node, _, _)
      | TaggedTemplateExpression(object_node, _) => {
        if self.tree.kind(object_node)
          is (ParenthesizedExpression | ChainExpression | ObjectExpression) {
          break false
        }
        continue object_node
      }
      _ => break false
    }
  }
}

///|
/// Print a simple in/of left field while validating its declaration shape.
fn Printer::for_left(
  self : Printer,
  id : @ast.NodeId,
  is_in~ : Bool,
) -> Unit raise @ast.AstError {
  if self.tree.data(id) is VariableStatement(kind, declarations) {
    if declarations.length() != 1 {
      raise InvalidPayload
    }
    guard self.tree.data(self.tree.list_at(declarations, 0))
      is VariableDeclarator(_, initializer) else {
      raise InvalidPayload
    }
    if initializer is Some(_) && !(is_in && kind == Var) {
      raise InvalidPayload
    }
    self.variable_header(id, require_initializer=false, no_in=true)
  } else {
    if !self.assignment_target(id) {
      raise InvalidPayload
    }
    if !is_in && self.for_of_group(id) {
      self.grouped(id)
    } else {
      self.expression(id, 1)
    }
  }
}
