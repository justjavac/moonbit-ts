///|
/// Check an import binding/name edge before modifying any builder buffer.
fn Builder::import_identifier(
  self : Builder,
  child : NodeId,
  role : IdentifierRole,
  recovered : Bool,
) -> Unit raise AstError {
  self.check_child(child)
  let kind = self.kind(child)
  if kind == ErrorNode && recovered {
    return
  }
  if kind != Identifier ||
    self.hot[child.raw().reinterpret_as_int()].p2 != role.id() {
    raise InvalidPayload
  }
}

///|
fn Builder::import_name(
  self : Builder,
  child : NodeId,
  recovered : Bool,
) -> Unit raise AstError {
  self.check_child(child)
  if self.kind(child) != StringLiteral {
    self.import_identifier(child, Name, recovered)
  }
}

///|
/// Append a default import's BindingIdentifier using one direct hot child slot.
pub fn Builder::import_default_specifier(
  self : Builder,
  binding : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ImportDefaultSpecifier, flags, span)
  self.import_identifier(binding, Binding, (flags & RECOVERED) != 0U)
  self.append(ImportDefaultSpecifier, binding.raw(), 0U, 0U, span, flags)
}

///|
/// Append a star/as namespace import, retaining the required local binding child.
pub fn Builder::import_namespace_specifier(
  self : Builder,
  binding : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ImportNamespaceSpecifier, flags, span)
  self.import_identifier(binding, Binding, (flags & RECOVERED) != 0U)
  self.append(ImportNamespaceSpecifier, binding.raw(), 0U, 0U, span, flags)
}

///|
/// Append a named import with Name/StringLiteral and BindingIdentifier children.
///
/// Unaliased identifiers retain two role-specific nodes at the same raw span;
/// the parser reuses the scanned token. String export names require aliases in
/// grammar, while this constructor checks structural roles and postorder edges.
pub fn Builder::import_specifier(
  self : Builder,
  imported : NodeId,
  binding : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ImportSpecifier, flags, span)
  let recovered = (flags & RECOVERED) != 0U
  self.import_name(imported, recovered)
  self.import_identifier(binding, Binding, recovered)
  self.append(ImportSpecifier, imported.raw(), binding.raw(), 0U, span, flags)
}

///|
/// Append an ordered standard import attribute with a name/string key and string value.
///
/// Raw spans and cooked UTF-16 values belong to the owning source and lexer
/// value API. Canonical duplicate keys are a parser-local early error. Explicit
/// recovered nodes may use ErrorNode children and remain printer-rejected.
pub fn Builder::import_attribute(
  self : Builder,
  key : NodeId,
  value : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ImportAttribute, flags, span)
  let recovered = (flags & RECOVERED) != 0U
  self.import_name(key, recovered)
  self.check_child(value)
  let kind = self.kind(value)
  if kind != StringLiteral && !(recovered && kind == ErrorNode) {
    raise InvalidPayload
  }
  self.append(ImportAttribute, key.raw(), value.raw(), 0U, span, flags)
}

///|
/// Append a static import using one five-word shared extras record.
///
/// Fields are specifier start/length, source ID, attribute start/length. The
/// second hot word records absent/with/assert; the third records import phase.
/// Absent and explicit empty clauses differ. Source has one default binding;
/// Defer has one namespace binding; explicit RECOVERED nodes retain bad clauses.
/// Clause order, child kinds/roles, flags,
/// ranges and capacity are checked before any buffer changes. Top-level Module
/// placement and source-value semantics belong to the parser and printer.
pub fn Builder::import_declaration(
  self : Builder,
  specifiers : IndexRange,
  source : NodeId,
  span : @source.Span,
  attributes~ : ImportAttributes = Absent,
  phase~ : ImportPhase = Evaluate,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ImportDeclaration, flags, span)
  self.check_list(specifiers)
  self.check_child(source)
  let recovered = (flags & RECOVERED) != 0U
  let kind = self.kind(source)
  if kind != StringLiteral && !(recovered && kind == ErrorNode) {
    raise InvalidPayload
  }
  let mut has_namespace = false
  for index in 0..<specifiers.length() {
    let kind = self.kind(self.list_at(specifiers, index))
    match kind {
      ImportDefaultSpecifier => if index != 0 { raise InvalidPayload }
      ImportNamespaceSpecifier => {
        if has_namespace ||
          index > 1 ||
          (
            index == 1 &&
            self.kind(self.list_at(specifiers, 0)) != ImportDefaultSpecifier
          ) ||
          index + 1 != specifiers.length() {
          raise InvalidPayload
        }
        has_namespace = true
      }
      ImportSpecifier => if has_namespace { raise InvalidPayload }
      ErrorNode => if !recovered { raise InvalidPayload }
      _ => raise InvalidPayload
    }
  }
  if !recovered &&
    phase != Evaluate &&
    (
      (flags & TYPE_ONLY_MODULE) != 0U ||
      specifiers.length() != 1 ||
      self.kind(self.list_at(specifiers, 0)) !=
      (if phase == Source {
        ImportDefaultSpecifier
      } else {
        ImportNamespaceSpecifier
      })
    ) {
    raise InvalidPayload
  }
  let mut attribute_start = 0U
  let mut attribute_length = 0U
  let presence = if attributes is (Present(entries) | LegacyAssert(entries)) {
    self.check_list(entries)
    for index in 0..<entries.length() {
      let kind = self.kind(self.list_at(entries, index))
      if kind != ImportAttribute && !(recovered && kind == ErrorNode) {
        raise InvalidPayload
      }
    }
    attribute_start = entries.start().reinterpret_as_uint()
    attribute_length = entries.length().reinterpret_as_uint()
    attributes.id()
  } else {
    0U
  }
  if 5 > self.max_extras - self.extras.length() {
    raise CapacityLimit
  }
  let first = self.extras.length().reinterpret_as_uint()
  self.extras.push(specifiers.start().reinterpret_as_uint())
  self.extras.push(specifiers.length().reinterpret_as_uint())
  self.extras.push(source.raw())
  self.extras.push(attribute_start)
  self.extras.push(attribute_length)
  self.append(ImportDeclaration, first, presence, phase.id(), span, flags)
}
