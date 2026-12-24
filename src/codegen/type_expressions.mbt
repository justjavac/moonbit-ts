///|
/// Keep typed dispatch outside the recursive JavaScript expression frame.
#inline(never)
fn Printer::type_expression(
  self : Printer,
  data : @ast.NodeData,
  end : Int32,
  parent : Int32,
  leading : Bool,
) -> Unit raise @ast.AstError {
  let precedence = match data {
    AsExpression(_, _) | SatisfiesExpression(_, _) =>
      @ast.Operator::LessThan.precedence()
    TypeAssertionExpression(_, _) => @ast.Operator::Negate.precedence()
    _ => 17
  }
  let parens = precedence < parent
  if parens {
    self.write(b"(")
  }
  match data {
    AsExpression(operand, annotation)
    | SatisfiesExpression(operand, annotation) => {
      self.expression(operand, precedence, leading=leading && !parens)
      self.write(
        if data is AsExpression(_, _) {
          b" as "
        } else {
          b" satisfies "
        },
      )
      self.type_node(annotation)
      if parens {
        self.comments_before(end)
      }
    }
    TypeAssertionExpression(operand, annotation) => {
      if self.tree.lang() != TypeScript {
        raise InvalidPayload
      }
      if self.output.length() > 0 &&
        self.output.view()[self.output.length() - 1] == b'<' {
        self.write(b" ")
      }
      if self.tree.data(annotation)
        is TypeSignature(FunctionType, _, types, _, _) &&
        types.length() > 0 {
        self.write(b"< ")
      } else {
        self.write(b"<")
      }
      self.type_node(annotation)
      self.comments_before(self.tree.span(operand).start)
      self.write(b">")
      self.expression(operand, precedence)
    }
    NonNullExpression(operand) => {
      self.postfix_base(operand, leading=leading && !parens)
      self.comments_before(end)
      self.write(b"!")
    }
    InstantiationExpression(operand, arguments) => {
      self.postfix_base(operand, leading=leading && !parens)
      self.type_arguments(arguments, end~)
    }
    _ => raise InvalidPayload
  }
  if parens {
    self.write(b")")
  }
}

///|
fn Printer::invocation_type_arguments(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  if self.tree.expression_type_arguments(id) is Some(types) {
    self.type_arguments(types)
  }
}

///|
fn Printer::type_target_needs_group(
  self : Printer,
  id : @ast.NodeId,
) -> Bool raise @ast.AstError {
  self.tree.kind(id)
  is (AsExpression | SatisfiesExpression | TypeAssertionExpression)
}
