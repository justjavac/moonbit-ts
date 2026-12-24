///|
fn NodeKind::is_ambient_child(self : NodeKind, recovered : Bool) -> Bool {
  self
  is (VariableStatement
  | FunctionSignature
  | ClassDeclaration
  | TypedClassDeclaration
  | TypeAliasDeclaration
  | InterfaceDeclaration
  | EnumDeclaration
  | NamespaceDeclaration) ||
  (recovered && self is (FunctionDeclaration | ErrorNode))
}

///|
/// Store the explicit `declare` prefix together with its declaration child.
pub fn Builder::ambient_declaration(
  self : Builder,
  child : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if !self.kind(child).is_ambient_child((flags & RECOVERED) != 0U) {
    raise InvalidPayload
  }
  self.one_child(AmbientDeclaration, child, span, 0U, 0U, flags)
}
