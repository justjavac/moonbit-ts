///|
/// A source-level TypeScript type keyword retained as a scalar payload.
#derive(Debug, Eq)
pub(all) enum TypeKeyword {
  Any
  Unknown
  Never
  Void
  Undefined
  Null
  Boolean
  Number
  BigInt
  String
  Symbol
  Object
  This
}

///|
/// Read the stable schema ID of this keyword.
pub fn TypeKeyword::id(self : TypeKeyword) -> UInt32 {
  match self {
    Any => 1U
    Unknown => 2U
    Never => 3U
    Void => 4U
    Undefined => 5U
    Null => 6U
    Boolean => 7U
    Number => 8U
    BigInt => 9U
    String => 10U
    Symbol => 11U
    Object => 12U
    This => 13U
  }
}

///|
/// Decode a stored keyword ID, rejecting unknown payloads.
pub fn TypeKeyword::from_id(id : UInt32) -> TypeKeyword? {
  match id {
    1U => Some(Any)
    2U => Some(Unknown)
    3U => Some(Never)
    4U => Some(Void)
    5U => Some(Undefined)
    6U => Some(Null)
    7U => Some(Boolean)
    8U => Some(Number)
    9U => Some(BigInt)
    10U => Some(String)
    11U => Some(Symbol)
    12U => Some(Object)
    13U => Some(This)
    _ => None
  }
}

///|
/// Read the canonical unescaped keyword spelling.
pub fn TypeKeyword::spelling(self : TypeKeyword) -> Bytes {
  match self {
    Any => b"any"
    Unknown => b"unknown"
    Never => b"never"
    Void => b"void"
    Undefined => b"undefined"
    Null => b"null"
    Boolean => b"boolean"
    Number => b"number"
    BigInt => b"bigint"
    String => b"string"
    Symbol => b"symbol"
    Object => b"object"
    This => b"this"
  }
}

///|
fn NodeKind::is_type_child(self : NodeKind, recovered : Bool) -> Bool {
  self
  is (KeywordType
  | TypeReference
  | LiteralType
  | ParenthesizedType
  | ArrayType
  | UnionType
  | IntersectionType
  | TypeOperator
  | TupleType
  | TypeLiteral
  | FunctionType
  | ConstructorType
  | TypeQuery
  | TypePredicate
  | IndexedAccessType
  | ConditionalType
  | InferType
  | MappedType
  | TemplateLiteralType
  | ImportType) ||
  (recovered && self == ErrorNode)
}

///|
fn NodeKind::is_type_name(self : NodeKind) -> Bool {
  self is (Identifier | QualifiedTypeName)
}

///|
/// Append a keyword type with no extras allocation.
pub fn Builder::keyword_type(
  self : Builder,
  keyword : TypeKeyword,
  span : @source.Span,
) -> NodeId raise AstError {
  self.append(KeywordType, keyword.id(), 0U, 0U, span, 0U)
}

///|
/// Append one qualified-name link. The right child is an IdentifierName.
/// A missing right child is represented by a recovered ErrorNode.
pub fn Builder::qualified_type_name(
  self : Builder,
  left : NodeId,
  right : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  let right_kind = self.kind(right)
  if !self.kind(left).is_type_name() ||
    !(right_kind == Identifier ||
    (right_kind == ErrorNode && (flags & RECOVERED) != 0U)) {
    raise InvalidPayload
  }
  self.append(QualifiedTypeName, left.raw(), right.raw(), 0U, span, flags)
}

///|
/// Append a named type with source-order type arguments in the shared table.
pub fn Builder::type_reference(
  self : Builder,
  name : NodeId,
  span : @source.Span,
  arguments~ : IndexRange = { start: 0, len: 0, },
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.named_type(TypeReference, name, span, arguments, flags)
}

///|
/// Append a type query with its value name and optional instantiation.
pub fn Builder::type_query(
  self : Builder,
  name : NodeId,
  span : @source.Span,
  arguments~ : IndexRange = { start: 0, len: 0, },
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.named_type(TypeQuery, name, span, arguments, flags)
}

///|
fn Builder::named_type(
  self : Builder,
  kind : NodeKind,
  name : NodeId,
  span : @source.Span,
  arguments : IndexRange,
  flags : UInt32,
) -> NodeId raise AstError {
  let name_kind = self.kind(name)
  if !name_kind.is_type_name() &&
    !(name_kind == ErrorNode && (flags & RECOVERED) != 0U) {
    raise InvalidPayload
  }
  self.check_list(arguments)
  let recovered = (flags & RECOVERED) != 0U
  for i in 0..<arguments.length() {
    if !self.kind(self.list_at(arguments, i)).is_type_child(recovered) {
      raise InvalidPayload
    }
  }
  self.append(
    kind,
    name.raw(),
    arguments.start().reinterpret_as_uint(),
    arguments.length().reinterpret_as_uint(),
    span,
    flags | (if arguments.length() > 0 { TYPE_ARGUMENTS_PRESENT } else { 0U }),
  )
}

///|
/// Append a return type predicate with optional `asserts` and `is` syntax.
pub fn Builder::type_predicate(
  self : Builder,
  target : NodeId,
  annotation : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if !valid_predicate_target(self.data(target), (flags & RECOVERED) != 0U) ||
    (annotation is None && (flags & ASSERTS_PREDICATE) == 0U) {
    raise InvalidPayload
  }
  let annotation = self.type_slot(annotation, flags)
  self.append(TypePredicate, target.raw(), annotation, 0U, span, flags)
}

///|
fn valid_predicate_target(data : NodeData, recovered : Bool) -> Bool {
  data is (Identifier(_) | KeywordType(This)) ||
  (recovered && data is ErrorNode)
}

///|
/// Append a variable binding, its required annotation and optional initializer.
/// The three fields fit directly in the hot record in source order.
pub fn Builder::typed_declarator(
  self : Builder,
  binding : NodeId,
  annotation : NodeId,
  initializer : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if !(self.kind(binding)
    is (Identifier | ArrayPattern | ObjectPattern | ErrorNode)) ||
    !self.kind(annotation).is_type_child((flags & RECOVERED) != 0U) {
    raise InvalidPayload
  }
  let value = match initializer {
    Some(value) => {
      self.check_child(value)
      value.raw()
    }
    None => NULL_NODE
  }
  self.append(
    TypedVariableDeclarator,
    binding.raw(),
    annotation.raw(),
    value,
    span,
    flags,
  )
}

///|
fn project_type_data(
  kind : NodeKind,
  node : HotNode,
  extras : Array[UInt32],
) -> NodeData raise AstError {
  match kind {
    TypedVariableDeclarator =>
      NodeData::TypedVariableDeclarator(
        NodeId(node.p0),
        NodeId(node.p1),
        optional_node(node.p2),
      )
    KeywordType => {
      guard TypeKeyword::from_id(node.p0) is Some(keyword) &&
        node.p1 == 0U &&
        node.p2 == 0U else {
        raise InvalidPayload
      }
      NodeData::KeywordType(keyword)
    }
    TypeReference =>
      NodeData::TypeReference(
        NodeId(node.p0),
        payload_range(extras, node.p1, node.p2),
      )
    TypeQuery =>
      NodeData::TypeQuery(
        NodeId(node.p0),
        payload_range(extras, node.p1, node.p2),
      )
    QualifiedTypeName => {
      if node.p2 != 0U {
        raise InvalidPayload
      }
      NodeData::QualifiedTypeName(NodeId(node.p0), NodeId(node.p1))
    }
    LiteralType | ParenthesizedType | ArrayType => {
      if node.p1 != 0U || node.p2 != 0U {
        raise InvalidPayload
      }
      let child = NodeId(node.p0)
      match kind {
        LiteralType => NodeData::LiteralType(child)
        ParenthesizedType => NodeData::ParenthesizedType(child)
        _ => NodeData::ArrayType(child)
      }
    }
    UnionType | IntersectionType => {
      if node.p2 != 0U || node.p1 == 0U {
        raise InvalidPayload
      }
      let types = payload_range(extras, node.p0, node.p1)
      if kind == UnionType {
        NodeData::UnionType(types)
      } else {
        NodeData::IntersectionType(types)
      }
    }
    TypeOperator => {
      guard TypeOperator::from_id(node.p1) is Some(operator) && node.p2 == 0U else {
        raise InvalidPayload
      }
      NodeData::TypeOperator(NodeId(node.p0), operator)
    }
    TypeParameter =>
      NodeData::TypeParameter(
        NodeId(node.p0),
        optional_node(node.p1),
        optional_node(node.p2),
      )
    TypedParameter =>
      NodeData::TypedParameter(
        NodeId(node.p0),
        optional_node(node.p1),
        optional_node(node.p2),
      )
    TupleType | TypeLiteral => {
      if node.p2 != 0U {
        raise InvalidPayload
      }
      let items = payload_range(extras, node.p0, node.p1)
      if kind == TupleType {
        NodeData::TupleType(items)
      } else {
        NodeData::TypeLiteral(items)
      }
    }
    TupleElement | TypePredicate => {
      if node.p2 != 0U {
        raise InvalidPayload
      }
      if kind == TupleElement {
        NodeData::TupleElement(optional_node(node.p0), NodeId(node.p1))
      } else {
        NodeData::TypePredicate(NodeId(node.p0), optional_node(node.p1))
      }
    }
    PropertySignature =>
      NodeData::PropertySignature(
        NodeId(node.p0),
        optional_node(node.p1),
        optional_node(node.p2),
      )
    IndexedAccessType => {
      if node.p2 != 0U {
        raise InvalidPayload
      }
      NodeData::IndexedAccessType(NodeId(node.p0), NodeId(node.p1))
    }
    ConditionalType => project_conditional_type(node, extras)
    InferType => {
      if node.p1 != 0U || node.p2 != 0U {
        raise InvalidPayload
      }
      NodeData::InferType(NodeId(node.p0))
    }
    MappedType => project_mapped_type(node, extras)
    _ => raise InvalidPayload
  }
}

///|
fn Tree::validate_type_payload(self : Tree, id : NodeId) -> Unit raise AstError {
  let flags = self.flags(id)
  let recovered = (flags & RECOVERED) != 0U
  match self.data(id) {
    TypedVariableDeclarator(binding, annotation, _) =>
      if !(self.kind(binding)
        is (Identifier | ArrayPattern | ObjectPattern | ErrorNode)) ||
        !self.kind(annotation).is_type_child(recovered) {
        raise InvalidPayload
      }
    KeywordType(_) => ()
    TypeReference(name, arguments) | TypeQuery(name, arguments) => {
      let name_kind = self.kind(name)
      if !name_kind.is_type_name() && !(recovered && name_kind == ErrorNode) {
        raise InvalidPayload
      }
      if arguments.length() > 0 && (flags & TYPE_ARGUMENTS_PRESENT) == 0U {
        raise InvalidPayload
      }
      for i in 0..<arguments.length() {
        if !self.kind(self.list_at(arguments, i)).is_type_child(recovered) {
          raise InvalidPayload
        }
      }
    }
    QualifiedTypeName(left, right) => {
      let right_kind = self.kind(right)
      if !self.kind(left).is_type_name() ||
        !(right_kind == Identifier || (right_kind == ErrorNode && recovered)) {
        raise InvalidPayload
      }
    }
    ArrayType(child) | ParenthesizedType(child) | TypeOperator(child, _) =>
      if !self.kind(child).is_type_child(recovered) {
        raise InvalidPayload
      }
    LiteralType(child) =>
      if !literal_type_value(self.data(child), id => self.kind(id)) {
        raise InvalidPayload
      }
    UnionType(types) | IntersectionType(types) =>
      for i in 0..<types.length() {
        if !self.kind(self.list_at(types, i)).is_type_child(recovered) {
          raise InvalidPayload
        }
      }
    TypeParameter(name, constraint, default_type) => {
      let kind = self.kind(name)
      if kind != Identifier && !(recovered && kind == ErrorNode) {
        raise InvalidPayload
      }
      self.validate_type_slot(constraint, recovered)
      self.validate_type_slot(default_type, recovered)
    }
    TypedParameter(binding, annotation, initializer) => {
      if !self.kind(binding).is_typed_parameter_binding(flags) ||
        !valid_typed_parameter(annotation, initializer, flags) {
        raise InvalidPayload
      }
      self.validate_type_slot(annotation, recovered)
    }
    TupleType(items) | TypeLiteral(items) => {
      let kind = self.kind(id)
      for i in 0..<items.length() {
        if !self
          .kind(self.list_at(items, i))
          .is_structural_child(kind, recovered) {
          raise InvalidPayload
        }
      }
    }
    TupleElement(label, annotation) =>
      if (label is Some(label) && self.kind(label) != Identifier) ||
        (label is None && (flags & (TUPLE_OPTIONAL | TUPLE_REST)) == 0U) ||
        !self.kind(annotation).is_type_child(recovered) {
        raise InvalidPayload
      }
    PropertySignature(key, annotation, _) => {
      if !self.kind(key).is_signature_key(flags) {
        raise InvalidPayload
      }
      self.validate_type_slot(annotation, recovered)
    }
    TypeSignature(kind, key, types, parameters, result) =>
      self.validate_type_signature(kind, key, types, parameters, result, flags)
    TypePredicate(target, annotation) => {
      if !valid_predicate_target(self.data(target), recovered) ||
        (annotation is None && (flags & ASSERTS_PREDICATE) == 0U) {
        raise InvalidPayload
      }
      self.validate_type_slot(annotation, recovered)
    }
    IndexedAccessType(base, index) =>
      if !self.kind(base).is_type_child(recovered) ||
        !self.kind(index).is_type_child(recovered) {
        raise InvalidPayload
      }
    ConditionalType(check, constraint, consequent, alternate) =>
      if !self.kind(check).is_type_child(recovered) ||
        !self.kind(constraint).is_type_child(recovered) ||
        !self.kind(consequent).is_type_child(recovered) ||
        !self.kind(alternate).is_type_child(recovered) {
        raise InvalidPayload
      }
    InferType(parameter) =>
      if !(self.data(parameter) is TypeParameter(_, _, None)) {
        raise InvalidPayload
      }
    MappedType(parameter, name_type, value_type, members, _, _) => {
      if !valid_mapped_parameter(self.data(parameter)) {
        raise InvalidPayload
      }
      self.validate_type_slot(name_type, recovered)
      self.validate_type_slot(value_type, recovered)
      for i in 0..<members.length() {
        if !self
          .kind(self.list_at(members, i))
          .is_structural_child(MappedType, recovered) {
          raise InvalidPayload
        }
      }
    }
    _ => raise InvalidPayload
  }
}
