///|
fn jsx_name_kind(kind : NodeKind, flags : UInt32) -> Bool {
  kind is (Identifier | JsxQualifiedName) ||
  (kind == ErrorNode && (flags & RECOVERED) != 0U)
}

///|
/// Store one opening tag, its children in source order, and the optional closing tag.
pub fn Builder::jsx_element(
  self : Builder,
  opening : NodeId,
  children : IndexRange,
  closing : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(JsxElement, flags, span)
  self.check_list(children)
  if self.kind(opening) != JsxOpening {
    raise InvalidPayload
  }
  let self_closing = (self.flags(opening) & JSX_SELF_CLOSING) != 0U
  if self_closing && (children.length() != 0 || closing is Some(_)) {
    raise InvalidPayload
  }
  if closing is Some(closing) {
    if self.kind(closing) != JsxClosing {
      raise InvalidPayload
    }
  } else if !self_closing && (flags & RECOVERED) == 0U {
    raise InvalidPayload
  }
  for i in 0..<children.length() {
    if !(self.kind(self.list_at(children, i))
      is (JsxElement | JsxText | JsxExpression | ErrorNode)) {
      raise InvalidPayload
    }
  }
  let offset = self.extras.length()
  if 2 > self.max_extras - offset {
    raise CapacityLimit
  }
  self.extras.push(children.start().reinterpret_as_uint())
  self.extras.push(children.length().reinterpret_as_uint())
  self.append(
    JsxElement,
    opening.raw(),
    closing.map_or(NULL_NODE, id => id.raw()),
    offset.reinterpret_as_uint(),
    span,
    flags,
  )
}

///|
/// Store an opening tag and its optional TSX type arguments. A nameless tag is a fragment.
pub fn Builder::jsx_opening(
  self : Builder,
  name : NodeId?,
  attributes : IndexRange,
  span : @source.Span,
  type_arguments? : IndexRange,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if (flags & TYPE_ARGUMENTS_PRESENT) != 0U {
    raise InvalidPayload
  }
  let flags = flags |
    (if type_arguments is Some(_) { TYPE_ARGUMENTS_PRESENT } else { 0U })
  self.check_room(JsxOpening, flags, span)
  self.check_list(attributes)
  if name is Some(name) {
    if !jsx_name_kind(self.kind(name), flags) {
      raise InvalidPayload
    }
  } else if attributes.length() != 0 ||
    type_arguments is Some(_) ||
    (flags & JSX_SELF_CLOSING) != 0U {
    raise InvalidPayload
  }
  for i in 0..<attributes.length() {
    if !(self.kind(self.list_at(attributes, i))
      is (JsxAttribute | JsxSpreadAttribute)) {
      raise InvalidPayload
    }
  }
  let tail = if type_arguments is Some(types) {
    self.invocation_types(types, attributes.length(), flags)
  } else {
    attributes.length().reinterpret_as_uint()
  }
  self.append(
    JsxOpening,
    name.map_or(NULL_NODE, id => id.raw()),
    attributes.start().reinterpret_as_uint(),
    tail,
    span,
    flags,
  )
}

///|
/// Return the explicit type arguments of a TSX opening tag, if present.
pub fn Tree::jsx_type_arguments(
  self : Tree,
  id : NodeId,
) -> IndexRange? raise AstError {
  if self.kind(id) != JsxOpening {
    return None
  }
  recorded_type_arguments(self.extras, self.record(id))
}

///|
/// Keep the closing tag name, or no name for a fragment.
pub fn Builder::jsx_closing(
  self : Builder,
  name : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if name is Some(name) && !jsx_name_kind(self.kind(name), flags) {
    raise InvalidPayload
  }
  self.append(
    JsxClosing,
    name.map_or(NULL_NODE, id => id.raw()),
    0U,
    0U,
    span,
    flags,
  )
}

///|
/// Join a member or namespace prefix to its final JSX name.
pub fn Builder::jsx_qualified_name(
  self : Builder,
  left : NodeId,
  right : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if !jsx_name_kind(self.kind(left), flags) {
    raise InvalidPayload
  }
  self.import_identifier(right, Name, (flags & RECOVERED) != 0U)
  self.two_children(JsxQualifiedName, left, right, span, 0U, flags)
}

///|
/// Preserve an attribute name and its optional quoted or expression value.
pub fn Builder::jsx_attribute(
  self : Builder,
  name : NodeId,
  value : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if !jsx_name_kind(self.kind(name), flags) {
    raise InvalidPayload
  }
  if value is Some(value) &&
    !(self.kind(value) is (JsxString | JsxExpression | JsxElement | ErrorNode)) {
    raise InvalidPayload
  }
  self.append(
    JsxAttribute,
    name.raw(),
    value.map_or(NULL_NODE, id => id.raw()),
    0U,
    span,
    flags,
  )
}

///|
/// Preserve the expression operand of a JSX spread attribute.
pub fn Builder::jsx_spread_attribute(
  self : Builder,
  value : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.one_child(JsxSpreadAttribute, value, span, 0U, 0U, flags)
}

///|
/// Preserve a brace expression, including an empty or comment-only child.
pub fn Builder::jsx_expression(
  self : Builder,
  value : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if value is Some(value) {
    self.check_child(value)
  }
  self.append(
    JsxExpression,
    value.map_or(NULL_NODE, id => id.raw()),
    0U,
    0U,
    span,
    flags,
  )
}

///|
/// Store raw JSX text or a quoted JSX attribute in source-backed form.
pub fn Builder::jsx_text(
  self : Builder,
  span : @source.Span,
  quoted~ : Bool = false,
) -> NodeId raise AstError {
  if span.start >= span.end {
    raise InvalidSpan(span)
  }
  self.append(if quoted { JsxString } else { JsxText }, 0U, 0U, 0U, span, 0U)
}

///|
fn Tree::validate_jsx(
  self : Tree,
  id : NodeId,
  node : HotNode,
) -> Unit raise AstError {
  let flags = self.flags(id)
  match self.data(id) {
    JsxElement(opening, children, closing) => {
      if self.kind(opening) != JsxOpening {
        raise InvalidPayload
      }
      let self_closing = (self.flags(opening) & JSX_SELF_CLOSING) != 0U
      if self_closing && (children.length() != 0 || closing is Some(_)) {
        raise InvalidPayload
      }
      if closing is Some(tag) {
        if self.kind(tag) != JsxClosing {
          raise InvalidPayload
        }
      } else if !self_closing && (flags & RECOVERED) == 0U {
        raise InvalidPayload
      }
      for i in 0..<children.length() {
        if !(self.kind(self.list_at(children, i))
          is (JsxElement | JsxText | JsxExpression | ErrorNode)) {
          raise InvalidPayload
        }
      }
    }
    JsxOpening(name, attributes) => {
      if name is Some(name) {
        if !jsx_name_kind(self.kind(name), flags) {
          raise InvalidPayload
        }
      } else if attributes.length() != 0 ||
        (flags & (JSX_SELF_CLOSING | TYPE_ARGUMENTS_PRESENT)) != 0U {
        raise InvalidPayload
      }
      for i in 0..<attributes.length() {
        if !(self.kind(self.list_at(attributes, i))
          is (JsxAttribute | JsxSpreadAttribute)) {
          raise InvalidPayload
        }
      }
      if self.jsx_type_arguments(id) is Some(types) {
        for i in 0..<types.length() {
          if !self
            .kind(self.list_at(types, i))
            .is_type_child((flags & RECOVERED) != 0U) {
            raise InvalidPayload
          }
        }
      }
    }
    JsxClosing(name) =>
      if node.p1 != 0U ||
        node.p2 != 0U ||
        (name is Some(name) && !jsx_name_kind(self.kind(name), flags)) {
        raise InvalidPayload
      }
    JsxQualifiedName(left, right) => {
      if node.p2 != 0U || !jsx_name_kind(self.kind(left), flags) {
        raise InvalidPayload
      }
      self.import_identifier(right, Name, (flags & RECOVERED) != 0U)
    }
    JsxAttribute(name, value) =>
      if node.p2 != 0U ||
        !jsx_name_kind(self.kind(name), flags) ||
        (
          value is Some(value) &&
          !(self.kind(value)
          is (JsxString | JsxExpression | JsxElement | ErrorNode))
        ) {
        raise InvalidPayload
      }
    JsxSpreadAttribute(_) | JsxExpression(_) =>
      if node.p1 != 0U || node.p2 != 0U {
        raise InvalidPayload
      }
    JsxText | JsxString => {
      let span = self.span(id)
      if node.p0 != 0U ||
        node.p1 != 0U ||
        node.p2 != 0U ||
        span.start >= span.end {
        raise InvalidPayload
      }
    }
    _ => raise InvalidPayload
  }
}
