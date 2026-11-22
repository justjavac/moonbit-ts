///|
/// Await shares unary binding strength, including grouped constructor/postfix bases.
fn Printer::await_expression(
  self : Printer,
  argument : @ast.NodeId,
  end : Int32,
  parent : Int32,
) -> Unit raise @ast.AstError {
  let parens = parent > 15
  if parens {
    self.write(b"(")
  }
  self.write(b"await ")
  self.expression(argument, 15)
  if parens {
    self.comments_before(end)
    self.write(b")")
  }
}

///|
/// Bare/delegated yield preserves its nullable operand at assignment precedence.
fn Printer::yield_expression(
  self : Printer,
  argument : @ast.NodeId?,
  delegate : Bool,
  end : Int32,
  parent : Int32,
) -> Unit raise @ast.AstError {
  if delegate && argument is None {
    raise InvalidPayload
  }
  let parens = parent > 2
  if parens {
    self.write(b"(")
  }
  self.write(b"yield")
  if delegate {
    self.write(b"*")
  }
  if argument is Some(argument) {
    self.write(b" ")
    self.expression(argument, 2)
  }
  if parens {
    self.comments_before(end)
    self.write(b")")
  }
}
