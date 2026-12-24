///|
/// Print a source-backed JSX name, preserving member and namespace punctuation.
fn Printer::jsx_name(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  self.enter()
  match self.tree.data(id) {
    Identifier(_) if self.tree.identifier_role(id) == Name =>
      self.write(self.tree.raw_text(id))
    JsxQualifiedName(left, right) => {
      self.jsx_name(left)
      self.write(
        if (self.tree.flags(id) & @ast.JSX_NAMESPACE_NAME) != 0U {
          b":"
        } else {
          b"."
        },
      )
      self.jsx_name(right)
    }
    _ => raise InvalidPayload
  }
  self.depth -= 1
}

///|
/// Emit JSX children without introducing indentation into their text.
fn Printer::jsx(self : Printer, id : @ast.NodeId) -> Unit raise @ast.AstError {
  self.enter()
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  self.comments_before(self.tree.span(id).start)
  match self.tree.data(id) {
    JsxElement(opening, children, closing) => {
      self.jsx(opening)
      for i in 0..<children.length() {
        self.jsx(self.tree.list_at(children, i))
      }
      if closing is Some(tag) {
        self.jsx(tag)
      }
    }
    JsxOpening(name, attributes) => {
      self.write(b"<")
      if name is Some(name) {
        self.jsx_name(name)
      }
      if self.tree.jsx_type_arguments(id) is Some(types) {
        if !self.typescript {
          raise InvalidPayload
        }
        let end = if attributes.length() == 0 {
          self.tree.span(id).end
        } else {
          self.tree.span(self.tree.list_at(attributes, 0)).start
        }
        self.type_arguments(types, end~)
      }
      for i in 0..<attributes.length() {
        self.write(b" ")
        self.jsx(self.tree.list_at(attributes, i))
      }
      if (self.tree.flags(id) & @ast.JSX_SELF_CLOSING) != 0U {
        self.write(if self.compact { b"/>" } else { b" />" })
      } else {
        self.write(b">")
      }
    }
    JsxClosing(name) => {
      self.write(b"</")
      if name is Some(name) {
        self.jsx_name(name)
      }
      self.write(b">")
    }
    JsxAttribute(name, value) => {
      self.jsx_name(name)
      if value is Some(value) {
        self.write(b"=")
        self.jsx(value)
      }
    }
    JsxSpreadAttribute(value) => {
      self.write(b"{...")
      self.expression(value, 2)
      self.comments_before(self.tree.span(id).end)
      self.write(b"}")
    }
    JsxExpression(value) => {
      self.write(b"{")
      if (self.tree.flags(id) & @ast.JSX_SPREAD) != 0U {
        self.write(b"...")
      }
      if value is Some(value) {
        self.expression(value, 1)
      }
      self.comments_before(self.tree.span(id).end)
      self.write(b"}")
    }
    JsxText | JsxString => self.write(self.tree.raw_text(id))
    _ => raise InvalidPayload
  }
  self.depth -= 1
}
