///|
/// Share source-order with/assert printing, keeping empty clauses and raw syntax.
fn Printer::module_attributes(
  self : Printer,
  attributes : @ast.ImportAttributes,
  end : Int32,
) -> Unit raise @ast.AstError {
  if attributes is (Present(entries) | LegacyAssert(entries)) {
    let offset = if entries.length() > 0 {
      self.tree.span(self.tree.list_at(entries, 0)).start
    } else {
      end
    }
    if attributes is LegacyAssert(_) {
      // A retained line comment inside the clause must stay after the keyword:
      // moving it before assert would violate the legacy NoLineTerminator rule.
      self.write(b" assert")
      self.comments_before(offset)
      self.write(if self.compact { b"{" } else { b" {" })
    } else {
      self.comments_before(offset)
      self.write(if self.compact { b" with{" } else { b" with {" })
    }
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
