///|
/// Emit elisions explicitly, including the final comma for a last hole.
fn Printer::array(
  self : Printer,
  elements : @ast.IndexRange,
  end : Int32,
) -> Unit raise @ast.AstError {
  self.write(b"[")
  for i in 0..<elements.length() {
    let element = self.tree.list_at(elements, i)
    if i > 0 {
      self.write(b",")
    }
    if self.tree.kind(element) != ArrayHole {
      if i > 0 && !self.compact {
        self.write(b" ")
      }
      self.expression(element, 2)
    }
  }
  if elements.length() > 0 &&
    self.tree.kind(self.tree.list_at(elements, elements.length() - 1)) ==
    ArrayHole {
    self.write(b",")
  }
  self.comments_before(end)
  self.write(b"]")
}

///|
/// Emit data/method/accessor properties from their independent schema facts.
fn Printer::property(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  let span = self.tree.span(id)
  self.comments_before(span.start)
  guard self.tree.data(id)
    is ObjectProperty(key, value, kind, is_method, shorthand, computed) else {
    raise InvalidPayload
  }
  if is_method || kind != Init {
    if shorthand || (is_method && kind != Init) {
      raise InvalidPayload
    }
    self.object_method(key, value, kind, computed)
    return
  }
  if shorthand {
    if computed ||
      self.tree.kind(key) != Identifier ||
      self.tree.kind(value) != Identifier ||
      self.tree.raw_text(key) != self.tree.raw_text(value) {
      raise InvalidPayload
    }
    self.expression(key, 0)
  } else {
    if computed {
      self.write(b"[")
      self.expression(key, 2)
      self.comments_before(self.tree.span(value).start)
      self.write(b"]")
    } else {
      if !(self.tree.kind(key)
        is (Identifier | StringLiteral | NumericLiteral | BigIntLiteral)) {
        raise InvalidPayload
      }
      self.expression(key, 0)
    }
    self.write(if self.compact { b":" } else { b": " })
    self.expression(value, 2)
  }
}

///|
/// Emit the shared property range without temporary projection/child arrays.
fn Printer::object(
  self : Printer,
  properties : @ast.IndexRange,
  end : Int32,
) -> Unit raise @ast.AstError {
  self.write(b"{")
  if properties.length() > 0 && !self.compact {
    self.write(b" ")
  }
  for i in 0..<properties.length() {
    if i > 0 {
      self.write(if self.compact { b"," } else { b", " })
    }
    let property = self.tree.list_at(properties, i)
    if self.tree.kind(property) == SpreadElement {
      self.expression(property, 2)
    } else {
      self.property(property)
    }
  }
  if properties.length() > 0 && !self.compact {
    self.write(b" ")
  }
  self.comments_before(end)
  self.write(b"}")
}
