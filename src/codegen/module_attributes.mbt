///|
/// Share source-order standard with-clause printing across imports and reexports.
fn Printer::module_attributes(
  self : Printer,
  attributes : @ast.ImportAttributes,
  end : Int32,
) -> Unit raise @ast.AstError {
  if attributes is Present(entries) {
    let offset = if entries.length() > 0 {
      self.tree.span(self.tree.list_at(entries, 0)).start
    } else {
      end
    }
    self.comments_before(offset)
    self.write(if self.compact { b" with{" } else { b" with {" })
    if entries.length() > 0 && !self.compact {
      self.write(b" ")
    }
    for index in 0..<entries.length() {
      let attribute = self.tree.list_at(entries, index)
      if (self.tree.flags(attribute) & @ast.RECOVERED) != 0U {
        raise InvalidPayload
      }
      guard self.tree.data(attribute) is ImportAttribute(key, value) else {
        raise InvalidPayload
      }
      if self.tree.kind(value) != StringLiteral {
        raise InvalidPayload
      }
      if index > 0 {
        self.write(if self.compact { b"," } else { b", " })
      }
      self.import_name(key, false)
      self.write(if self.compact { b":" } else { b": " })
      self.expression(value, 0)
    }
    self.comments_before(end)
    if entries.length() > 0 && !self.compact {
      self.write(b" ")
    }
    self.write(b"}")
  }
}
