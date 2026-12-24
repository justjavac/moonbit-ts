///|
/// Store a binding followed by a qualified name or a source-backed require reference.
pub fn Builder::import_equals(
  self : Builder,
  binding : NodeId,
  target : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  let recovered = (flags & RECOVERED) != 0U
  self.import_identifier(binding, Binding, recovered)
  match self.kind(target) {
    Identifier => self.import_identifier(target, Reference, recovered)
    QualifiedTypeName | ExternalModuleReference => ()
    ErrorNode if recovered => ()
    _ => raise InvalidPayload
  }
  self.two_children(ImportEqualsDeclaration, binding, target, span, 0U, flags)
}

///|
/// Keep the string argument of a TypeScript require reference as its only child.
pub fn Builder::external_module_reference(
  self : Builder,
  source : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  let kind = self.kind(source)
  if kind != StringLiteral && !(kind == ErrorNode && (flags & RECOVERED) != 0U) {
    raise InvalidPayload
  }
  self.one_child(ExternalModuleReference, source, span, 0U, 0U, flags)
}

///|
/// Store the expression following an explicit export equals marker.
pub fn Builder::export_equals(
  self : Builder,
  value : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if self.kind(value) == ErrorNode && (flags & RECOVERED) == 0U {
    raise InvalidPayload
  }
  self.one_child(ExportEqualsDeclaration, value, span, 0U, 0U, flags)
}

///|
fn Tree::validate_module_assignment(
  self : Tree,
  id : NodeId,
  node : HotNode,
) -> Unit raise AstError {
  let recovered = (self.flags(id) & RECOVERED) != 0U
  if node.p2 != 0U {
    raise InvalidPayload
  }
  match self.data(id) {
    ImportEqualsDeclaration(binding, target) => {
      self.import_identifier(binding, Binding, recovered)
      match self.kind(target) {
        Identifier => self.import_identifier(target, Reference, recovered)
        QualifiedTypeName | ExternalModuleReference => ()
        ErrorNode if recovered => ()
        _ => raise InvalidPayload
      }
    }
    ExternalModuleReference(source) => {
      let kind = self.kind(source)
      if node.p1 != 0U ||
        (kind != StringLiteral && !(kind == ErrorNode && recovered)) {
        raise InvalidPayload
      }
    }
    ExportEqualsDeclaration(value) =>
      if node.p1 != 0U || (self.kind(value) == ErrorNode && !recovered) {
        raise InvalidPayload
      }
    _ => raise InvalidPayload
  }
}
