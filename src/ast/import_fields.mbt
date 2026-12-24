///|
/// Presence and syntax of a static import/reexport attribute clause, inline.
///
/// Absent differs from Present(empty) and LegacyAssert(empty). The latter two
/// retain explicit with {} and assert {}; printing never changes their syntax.
/// A range indexes the owning tree's shared extras; it owns no separate array.
/// This valtype avoids constructing a generic optional range in hot projections.
#valtype
#derive(Debug, Eq)
pub(all) enum ImportAttributes {
  Absent
  Present(IndexRange)
  LegacyAssert(IndexRange)
}

///|
/// Stable clause encoding: 0 absent, 1 standard with, 2 legacy assert.
pub fn ImportAttributes::id(self : ImportAttributes) -> UInt32 {
  match self {
    Absent => 0U
    Present(_) => 1U
    LegacyAssert(_) => 2U
  }
}

///|
/// Decode the five-word declaration record and direct specifier/attribute slots.
fn project_import(
  extras : Array[UInt32],
  kind : NodeKind,
  node : HotNode,
) -> NodeData raise AstError {
  if kind != ImportDeclaration && node.p2 != 0U {
    raise InvalidPayload
  }
  match kind {
    ImportDeclaration => {
      ignore(checked_import_phase(node.p2))
      let first = node.p0.reinterpret_as_int()
      if node.p1 > 2U ||
        first < 0 ||
        first > extras.length() ||
        5 > extras.length() - first {
        raise InvalidPayload
      }
      let specifiers = payload_range(extras, extras[first], extras[first + 1])
      let source = NodeId(extras[first + 2])
      let attributes = export_attributes(
        extras,
        node.p1,
        extras[first + 3],
        extras[first + 4],
      )
      NodeData::ImportDeclaration(specifiers, source, attributes)
    }
    ImportDefaultSpecifier | ImportNamespaceSpecifier => {
      if node.p1 != 0U {
        raise InvalidPayload
      }
      if kind == ImportDefaultSpecifier {
        NodeData::ImportDefaultSpecifier(NodeId(node.p0))
      } else {
        NodeData::ImportNamespaceSpecifier(NodeId(node.p0))
      }
    }
    ImportSpecifier =>
      NodeData::ImportSpecifier(NodeId(node.p0), NodeId(node.p1))
    ImportAttribute =>
      NodeData::ImportAttribute(NodeId(node.p0), NodeId(node.p1))
    _ => raise InvalidPayload
  }
}

///|
/// Check a name role or an explicit recovery child before accepting an import edge.
fn Tree::import_identifier(
  self : Tree,
  child : NodeId,
  role : IdentifierRole,
  recovered : Bool,
) -> Unit raise AstError {
  let kind = self.kind(child)
  if kind == ErrorNode && recovered {
    return
  }
  if kind != Identifier || self.identifier_role(child) != role {
    raise InvalidPayload
  }
}

///|
/// Check a string/name edge without interpreting its grammar or cooked source value.
fn Tree::import_name(
  self : Tree,
  child : NodeId,
  recovered : Bool,
) -> Unit raise AstError {
  if self.kind(child) != StringLiteral {
    self.import_identifier(child, Name, recovered)
  }
}

///|
/// Validate role, direct-child, list-kind, clause-order and reserved-slot invariants.
fn Tree::validate_import(self : Tree, id : NodeId) -> Unit raise AstError {
  let recovered = (self.flags(id) & RECOVERED) != 0U
  match self.data(id) {
    ImportDefaultSpecifier(binding) | ImportNamespaceSpecifier(binding) =>
      self.import_identifier(binding, Binding, recovered)
    ImportSpecifier(imported, binding) => {
      self.import_name(imported, recovered)
      self.import_identifier(binding, Binding, recovered)
    }
    ImportAttribute(key, value) => {
      self.import_name(key, recovered)
      let kind = self.kind(value)
      if kind != StringLiteral && !(recovered && kind == ErrorNode) {
        raise InvalidPayload
      }
    }
    ImportDeclaration(specifiers, source, attributes) => {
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
      if !recovered {
        let phase = self.import_phase(id)
        if phase != Evaluate &&
          (
            (self.flags(id) & TYPE_ONLY_MODULE) != 0U ||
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
      }
      if attributes is (Present(entries) | LegacyAssert(entries)) {
        for index in 0..<entries.length() {
          let kind = self.kind(self.list_at(entries, index))
          if kind != ImportAttribute && !(recovered && kind == ErrorNode) {
            raise InvalidPayload
          }
        }
      }
    }
    _ => raise InvalidPayload
  }
}
