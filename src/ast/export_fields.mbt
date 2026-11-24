///|
/// An optional AST edge represented as a concrete inline value.
///
/// Absent is stored as NULL_NODE; Present(NodeId0) is a legal distinct edge.
/// New export fields use this value instead of allocating generic Some nodes
/// in hot projections. It owns no separate child array or source string.
#valtype
#derive(Debug, Eq)
pub(all) enum NodeSlot {
  Absent
  Present(NodeId)
}

///|
fn NodeSlot::raw(self : NodeSlot) -> UInt32 {
  match self {
    Absent => NULL_NODE
    Present(id) => id.raw()
  }
}

///|
fn node_slot(raw : UInt32) -> NodeSlot raise AstError {
  if raw == NULL_NODE {
    Absent
  } else {
    if raw > 0x7fffffffU {
      raise InvalidPayload
    }
    Present(NodeId(raw))
  }
}

///|
fn export_attributes(
  extras : Array[UInt32],
  presence : UInt32,
  start : UInt32,
  length : UInt32,
) -> ImportAttributes raise AstError {
  if presence == 0U {
    if start != 0U || length != 0U {
      raise InvalidPayload
    }
    Absent
  } else if presence == 1U {
    Present(payload_range(extras, start, length))
  } else if presence == 2U {
    LegacyAssert(payload_range(extras, start, length))
  } else {
    raise InvalidPayload
  }
}

///|
/// Decode direct export edges and fixed shared records without optional boxes.
fn project_export(
  extras : Array[UInt32],
  kind : NodeKind,
  node : HotNode,
) -> NodeData raise AstError {
  if node.p2 != 0U {
    raise InvalidPayload
  }
  match kind {
    ExportNamedDeclaration | ExportAllDeclaration => {
      let first = node.p0.reinterpret_as_int()
      let words = if kind == ExportNamedDeclaration { 6 } else { 4 }
      if first < 0 || first > extras.length() || words > extras.length() - first {
        raise InvalidPayload
      }
      if kind == ExportNamedDeclaration {
        NodeData::ExportNamedDeclaration(
          node_slot(extras[first]),
          payload_range(extras, extras[first + 1], extras[first + 2]),
          node_slot(extras[first + 3]),
          export_attributes(
            extras,
            node.p1,
            extras[first + 4],
            extras[first + 5],
          ),
        )
      } else {
        if extras[first + 1] > 0x7fffffffU {
          raise InvalidPayload
        }
        NodeData::ExportAllDeclaration(
          node_slot(extras[first]),
          NodeId(extras[first + 1]),
          export_attributes(
            extras,
            node.p1,
            extras[first + 2],
            extras[first + 3],
          ),
        )
      }
    }
    ExportDefaultDeclaration => {
      if node.p1 != 0U || node.p0 > 0x7fffffffU {
        raise InvalidPayload
      }
      NodeData::ExportDefaultDeclaration(NodeId(node.p0))
    }
    ExportSpecifier =>
      NodeData::ExportSpecifier(NodeId(node.p0), NodeId(node.p1))
    _ => raise InvalidPayload
  }
}

///|
/// Classify structural default-export bodies; contextual grammar stays in parser.
fn export_default_kind(kind : NodeKind) -> Bool {
  kind
  is (Identifier
  | NumericLiteral
  | StringLiteral
  | BooleanLiteral
  | NullLiteral
  | BigIntLiteral
  | RegExpLiteral
  | ThisExpression
  | SuperExpression
  | ParenthesizedExpression
  | BinaryExpression
  | LogicalExpression
  | AssignmentExpression
  | UnaryExpression
  | UpdateExpression
  | ConditionalExpression
  | SequenceExpression
  | MemberExpression
  | CallExpression
  | NewExpression
  | ChainExpression
  | ArrayExpression
  | ObjectExpression
  | TemplateLiteral
  | TaggedTemplateExpression
  | ImportExpression
  | MetaProperty
  | FunctionExpression
  | ArrowFunctionExpression
  | ClassExpression
  | AwaitExpression
  | YieldExpression
  | FunctionDeclaration
  | ClassDeclaration)
}

///|
fn export_declaration_kind(kind : NodeKind) -> Bool {
  kind is (VariableStatement | FunctionDeclaration | ClassDeclaration)
}

///|
/// Check coupled declaration/source/attribute fields and role-specific clauses.
fn Tree::validate_export(self : Tree, id : NodeId) -> Unit raise AstError {
  let recovered = (self.flags(id) & RECOVERED) != 0U
  match self.data(id) {
    ExportDefaultDeclaration(child) => {
      let kind = self.kind(child)
      if !export_default_kind(kind) && !(recovered && kind == ErrorNode) {
        raise InvalidPayload
      }
    }
    ExportSpecifier(origin, exported) => {
      self.import_name(exported, recovered)
      let kind = self.kind(origin)
      if kind == Identifier {
        if !(self.identifier_role(origin) is (Reference | Name)) {
          raise InvalidPayload
        }
      } else if kind != StringLiteral && !(recovered && kind == ErrorNode) {
        raise InvalidPayload
      }
    }
    ExportNamedDeclaration(declaration, specifiers, source, attributes) => {
      if declaration is Present(child) {
        if specifiers.length() != 0 ||
          source is Present(_) ||
          attributes is (Present(_) | LegacyAssert(_)) {
          raise InvalidPayload
        }
        let kind = self.kind(child)
        if !export_declaration_kind(kind) && !(recovered && kind == ErrorNode) {
          raise InvalidPayload
        }
        if self.data(child) is VariableStatement(form, _) &&
          form is (Using | AwaitUsing) {
          raise InvalidPayload
        }
      } else {
        if source is Present(child) {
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
          guard self.data(child) is ExportSpecifier(origin, _) else {
            raise InvalidPayload
          }
          let recovery = (self.flags(child) & RECOVERED) != 0U
          if source is Present(_) {
            self.import_name(origin, recovery)
          } else if !recovery {
            self.import_identifier(origin, Reference, false)
          }
        }
      }
      self.validate_export_attributes(attributes, recovered)
    }
    ExportAllDeclaration(exported, source, attributes) => {
      if exported is Present(child) {
        self.import_name(child, recovered)
      }
      let kind = self.kind(source)
      if kind != StringLiteral && !(recovered && kind == ErrorNode) {
        raise InvalidPayload
      }
      self.validate_export_attributes(attributes, recovered)
    }
    _ => raise InvalidPayload
  }
}

///|
fn Tree::validate_export_attributes(
  self : Tree,
  attributes : ImportAttributes,
  recovered : Bool,
) -> Unit raise AstError {
  if attributes is (Present(entries) | LegacyAssert(entries)) {
    for index in 0..<entries.length() {
      let kind = self.kind(self.list_at(entries, index))
      if kind != ImportAttribute && !(recovered && kind == ErrorNode) {
        raise InvalidPayload
      }
    }
  }
}

///|
/// Read coupled export children in semantic source order from shared ranges.
fn Tree::export_child(
  self : Tree,
  id : NodeId,
  index : Int32,
) -> NodeId raise AstError {
  let mut index = index
  match self.data(id) {
    ExportNamedDeclaration(declaration, specifiers, source, attributes) => {
      if declaration is Present(child) {
        if index == 0 {
          return child
        }
        raise InvalidRange
      }
      if index < specifiers.length() {
        return self.list_at(specifiers, index)
      }
      index -= specifiers.length()
      if source is Present(child) {
        if index == 0 {
          return child
        }
        index -= 1
      }
      if attributes is (Present(entries) | LegacyAssert(entries)) {
        self.list_at(entries, index)
      } else {
        raise InvalidRange
      }
    }
    ExportAllDeclaration(exported, source, attributes) => {
      if exported is Present(child) {
        if index == 0 {
          return child
        }
        index -= 1
      }
      if index == 0 {
        return source
      }
      if attributes is (Present(entries) | LegacyAssert(entries)) {
        self.list_at(entries, index - 1)
      } else {
        raise InvalidRange
      }
    }
    _ => raise InvalidPayload
  }
}
