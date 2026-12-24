///|
fn Builder::check_export_attributes(
  self : Builder,
  attributes : ImportAttributes,
  recovered : Bool,
) -> Unit raise AstError {
  if attributes is (Present(entries) | LegacyAssert(entries)) {
    self.check_list(entries)
    for index in 0..<entries.length() {
      let kind = self.kind(self.list_at(entries, index))
      if kind != ImportAttribute && !(recovered && kind == ErrorNode) {
        raise InvalidPayload
      }
    }
  }
}

///|
/// Append local/exported edges using two direct hot IDs and role checks.
///
/// Local may be Reference (local clause) or Name/StringLiteral (reexport).
/// The declaration constructor checks the role against source presence.
/// Exported is Name/StringLiteral; explicit recovery permits ErrorNode.
pub fn Builder::export_specifier(
  self : Builder,
  origin : NodeId,
  exported : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ExportSpecifier, flags, span)
  self.check_child(origin)
  let recovered = (flags & RECOVERED) != 0U
  self.import_name(exported, recovered)
  let kind = self.kind(origin)
  if kind == Identifier {
    let role = self.hot[origin.raw().reinterpret_as_int()].p2
    if role != IdentifierRole::Reference.id() &&
      role != IdentifierRole::Name.id() {
      raise InvalidPayload
    }
  } else if kind != StringLiteral && !(recovered && kind == ErrorNode) {
    raise InvalidPayload
  }
  self.append(ExportSpecifier, origin.raw(), exported.raw(), 0U, span, flags)
}

///|
/// Append a default expression or function/class declaration with one direct ID.
///
/// Anonymous declaration names are structurally legal for this production.
/// Context, ASI and necessary expression grouping belong to parser/printer.
pub fn Builder::export_default_declaration(
  self : Builder,
  declaration : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ExportDefaultDeclaration, flags, span)
  self.check_child(declaration)
  let kind = self.kind(declaration)
  if !export_default_kind(kind) &&
    !((flags & RECOVERED) != 0U && kind == ErrorNode) {
    raise InvalidPayload
  }
  self.append(ExportDefaultDeclaration, declaration.raw(), 0U, 0U, span, flags)
}

///|
/// Append a declaration or named clause using one checked six-word shared record.
///
/// A declaration requires empty specifiers and absent source/attributes. Clause
/// locals are Reference without source, Name/StringLiteral with source. All
/// coupled fields, ranges, kinds, roles and capacity are checked atomically.
/// NodeSlot preserves absent versus child zero; attributes preserve with {}.
pub fn Builder::export_named_declaration(
  self : Builder,
  specifiers : IndexRange,
  span : @source.Span,
  declaration~ : NodeSlot = Absent,
  source~ : NodeSlot = Absent,
  attributes~ : ImportAttributes = Absent,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ExportNamedDeclaration, flags, span)
  self.check_list(specifiers)
  let recovered = (flags & RECOVERED) != 0U
  if declaration is Present(child) {
    self.check_child(child)
    if specifiers.length() != 0 ||
      (flags & TYPE_ONLY_MODULE) != 0U ||
      source is Present(_) ||
      attributes is (Present(_) | LegacyAssert(_)) {
      raise InvalidPayload
    }
    let kind = self.kind(child)
    if !export_declaration_kind(kind) && !(recovered && kind == ErrorNode) {
      raise InvalidPayload
    }
    if kind == VariableStatement {
      let form = self.hot[child.raw().reinterpret_as_int()].p2
      if form < 1U || form > 3U {
        raise InvalidPayload
      }
    }
  } else {
    if source is Present(child) {
      self.check_child(child)
      let kind = self.kind(child)
      if kind != StringLiteral && !(recovered && kind == ErrorNode) {
        raise InvalidPayload
      }
    } else if attributes is (Present(_) | LegacyAssert(_)) {
      raise InvalidPayload
    }
    for index in 0..<specifiers.length() {
      let child = self.list_at(specifiers, index)
      if self.kind(child) == ErrorNode && recovered {
        continue
      }
      if self.kind(child) != ExportSpecifier {
        raise InvalidPayload
      }
      let record = self.hot[child.raw().reinterpret_as_int()]
      let origin = NodeId(record.p0)
      let recovery = ((record.kind_flags >> 16) & RECOVERED) != 0U
      if source is Present(_) {
        self.import_name(origin, recovery)
      } else if !recovery {
        self.import_identifier(origin, Reference, false)
      }
    }
  }
  self.check_export_attributes(attributes, recovered)
  let mut attribute_start = 0U
  let mut attribute_length = 0U
  let presence = if attributes is (Present(entries) | LegacyAssert(entries)) {
    attribute_start = entries.start().reinterpret_as_uint()
    attribute_length = entries.length().reinterpret_as_uint()
    attributes.id()
  } else {
    0U
  }
  if 6 > self.max_extras - self.extras.length() {
    raise CapacityLimit
  }
  let first = self.extras.length().reinterpret_as_uint()
  self.extras.push(declaration.raw())
  self.extras.push(specifiers.start().reinterpret_as_uint())
  self.extras.push(specifiers.length().reinterpret_as_uint())
  self.extras.push(source.raw())
  self.extras.push(attribute_start)
  self.extras.push(attribute_length)
  self.append(ExportNamedDeclaration, first, presence, 0U, span, flags)
}

///|
/// Append star/namespace reexports with required source and optional exported name.
///
/// A fixed four-word shared record stores name/source/attribute start/length.
/// Names use Name/StringLiteral roles, source is StringLiteral, and no separate
/// clause array or generic optional node is constructed by this API.
pub fn Builder::export_all_declaration(
  self : Builder,
  source : NodeId,
  span : @source.Span,
  exported~ : NodeSlot = Absent,
  attributes~ : ImportAttributes = Absent,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ExportAllDeclaration, flags, span)
  self.check_child(source)
  let recovered = (flags & RECOVERED) != 0U
  let kind = self.kind(source)
  if kind != StringLiteral && !(recovered && kind == ErrorNode) {
    raise InvalidPayload
  }
  if exported is Present(child) {
    self.import_name(child, recovered)
  }
  self.check_export_attributes(attributes, recovered)
  let mut attribute_start = 0U
  let mut attribute_length = 0U
  let presence = if attributes is (Present(entries) | LegacyAssert(entries)) {
    attribute_start = entries.start().reinterpret_as_uint()
    attribute_length = entries.length().reinterpret_as_uint()
    attributes.id()
  } else {
    0U
  }
  if 4 > self.max_extras - self.extras.length() {
    raise CapacityLimit
  }
  let first = self.extras.length().reinterpret_as_uint()
  self.extras.push(exported.raw())
  self.extras.push(source.raw())
  self.extras.push(attribute_start)
  self.extras.push(attribute_length)
  self.append(ExportAllDeclaration, first, presence, 0U, span, flags)
}
