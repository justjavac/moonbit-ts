///|
/// Append an attribute of the compile-time import type syntax.
///
/// The value is an expression. TypeScript semantic rules for attribute names
/// and values are separate from this source-ordered syntax projection.
pub fn Builder::import_type_attribute(
  self : Builder,
  key : NodeId,
  value : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.import_name(key, (flags & RECOVERED) != 0U)
  self.two_children(ImportTypeAttribute, key, value, span, 0U, flags)
}

///|
/// Append an import type with optional attributes, qualifier and arguments.
///
/// `TYPE_ARGUMENTS_PRESENT` distinguishes an explicit empty argument list.
/// `TYPEOF_IMPORT_TYPE` distinguishes the value query form of the syntax.
pub fn Builder::import_type(
  self : Builder,
  argument : NodeId,
  qualifier : NodeId?,
  arguments : IndexRange,
  attributes : ImportAttributes,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ImportType, flags, span)
  let offset = self.extras.length()
  if 4 > self.max_extras - offset {
    raise CapacityLimit
  }
  let recovered = (flags & RECOVERED) != 0U
  if !self.kind(argument).is_type_child(recovered) {
    raise InvalidPayload
  }
  let qualifier_word = if qualifier is Some(qualifier) {
    let kind = self.kind(qualifier)
    if !kind.is_type_name() && !(recovered && kind == ErrorNode) {
      raise InvalidPayload
    }
    qualifier.raw()
  } else {
    NULL_NODE
  }
  self.check_type_arguments(arguments, flags)
  let entries = match attributes {
    Absent => { start: 0, len: 0, }
    Present(entries) | LegacyAssert(entries) => {
      self.check_list(entries)
      for i in 0..<entries.length() {
        if self.kind(self.list_at(entries, i)) != ImportTypeAttribute {
          raise InvalidPayload
        }
      }
      entries
    }
  }
  self.extras.push(arguments.start().reinterpret_as_uint())
  self.extras.push(arguments.length().reinterpret_as_uint())
  self.extras.push(entries.start().reinterpret_as_uint())
  self.extras.push(entries.length().reinterpret_as_uint())
  let metadata = (offset.reinterpret_as_uint() << 2) | attributes.id()
  let flags = flags |
    (if arguments.length() > 0 { TYPE_ARGUMENTS_PRESENT } else { 0U })
  self.append(ImportType, argument.raw(), qualifier_word, metadata, span, flags)
}

///|
fn project_import_type(
  node : HotNode,
  extras : Array[UInt32],
) -> NodeData raise AstError {
  let offset = payload_range(extras, node.p2 >> 2, 4U).start()
  let arguments = payload_range(extras, extras[offset], extras[offset + 1])
  let attributes = export_attributes(
    extras,
    node.p2 & 3U,
    extras[offset + 2],
    extras[offset + 3],
  )
  ImportType(NodeId(node.p0), attributes, optional_node(node.p1), arguments)
}

///|
fn Tree::validate_import_type(self : Tree, id : NodeId) -> Unit raise AstError {
  let flags = self.flags(id)
  let recovered = (flags & RECOVERED) != 0U
  match self.data(id) {
    ImportTypeAttribute(key, _) => self.import_name(key, recovered)
    ImportType(argument, attributes, qualifier, arguments) => {
      if !self.kind(argument).is_type_child(recovered) {
        raise InvalidPayload
      }
      if qualifier is Some(qualifier) {
        let kind = self.kind(qualifier)
        if !kind.is_type_name() && !(recovered && kind == ErrorNode) {
          raise InvalidPayload
        }
      }
      if arguments.length() > 0 && (flags & TYPE_ARGUMENTS_PRESENT) == 0U {
        raise InvalidPayload
      }
      for i in 0..<arguments.length() {
        if !self.kind(self.list_at(arguments, i)).is_type_child(recovered) {
          raise InvalidPayload
        }
      }
      if attributes is (Present(entries) | LegacyAssert(entries)) {
        for i in 0..<entries.length() {
          if self.kind(self.list_at(entries, i)) != ImportTypeAttribute {
            raise InvalidPayload
          }
        }
      }
    }
    _ => raise InvalidPayload
  }
}
