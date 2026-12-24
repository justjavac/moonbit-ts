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
      Using => b"using"
      AwaitUsing => b"await using"
    },
  )
  self.write(b" ")
  for index in 0..<declarations.length() {
    if index > 0 {
      self.write(if self.compact { b"," } else { b", " })
    }
    self.declaration(
      self.tree.list_at(declarations, index),
      require_initializer && kind is (Const | Using | AwaitUsing),
      no_in~,
      allow_missing_pattern=!require_initializer,
      resource=kind is (Using | AwaitUsing),
    )
  }
}

///|
/// Restore let-bracket in-heads, let of-heads and ordinary async-of grouping.
fn Printer::for_of_group(
  self : Printer,
  id : @ast.NodeId,
  is_await~ : Bool = false,
  is_in~ : Bool = false,
) -> Bool raise @ast.AstError {
  if !is_in &&
    !is_await &&
    self.tree.kind(id) == Identifier &&
    self.tree.raw_text(id) == b"async" {
    return true
  }
  for current = id, bracket = false {
    match self.tree.data(current) {
      Identifier(_) =>
        break self.tree.raw_text(current) == b"let" && (!is_in || bracket)
      MemberExpression(object_node, _, computed, _) => {
        if self.tree.kind(object_node)
          is (ParenthesizedExpression | ChainExpression | ObjectExpression) {
          break false
        }
        continue object_node, computed
      }
      CallExpression(object_node, _, _)
      | TaggedTemplateExpression(object_node, _) => {
        if self.tree.kind(object_node)
          is (ParenthesizedExpression | ChainExpression | ObjectExpression) {
          break false
        }
        continue object_node, false
      }
      _ => break false
    }
  }
}

///|
/// Print an in/of target or validate its ordinary/resource declaration shape.
fn Printer::for_left(
  self : Printer,
  id : @ast.NodeId,
  is_in~ : Bool,
  is_await~ : Bool = false,
) -> Unit raise @ast.AstError {
  if self.tree.data(id) is VariableStatement(kind, declarations) {
    if declarations.length() != 1 {
      raise InvalidPayload
    }
    guard self.tree.data(self.tree.list_at(declarations, 0))
      is (VariableDeclarator(binding, initializer)
      | TypedVariableDeclarator(binding, _, initializer)) else {
      raise InvalidPayload
    }
    if (is_in && kind is (Using | AwaitUsing)) ||
      (kind is (Using | AwaitUsing) && self.tree.kind(binding) != Identifier) ||
      (kind == Using && self.tree.raw_text(binding) == b"of") ||
      (
        initializer is Some(_) &&
        !(is_in && kind == Var && self.tree.kind(binding) == Identifier)
      ) {
      raise InvalidPayload
    }
    self.variable_header(id, require_initializer=false, no_in=true)
  } else {
    if !self.assignment_target(id) &&
      !(self.tree.kind(id) is (ArrayPattern | ObjectPattern)) {
      raise InvalidPayload
    }
    if (self.typescript && self.type_target_needs_group(id)) ||
      self.for_of_group(id, is_await~, is_in~) {
      self.grouped(id)
    } else {
      self.expression(id, 1)
    }
  }
}
