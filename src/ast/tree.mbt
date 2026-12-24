///|
/// Immutable native snapshot with three owned, index-linked buffers.
///
/// Offsets are relative to source.bytes(). Node 0 is valid. The constructor
/// is owned by Builder; raw arrays never escape to callers.
#warnings("-pub_struct_all_private")
pub struct Tree {
  priv source : @source.SourceText
  priv hot : Array[HotNode]
  priv spans : Array[@source.Span]
  priv extras : Array[UInt32]
  priv root : NodeId
}

///|
/// Read the source snapshot retained for raw text and diagnostics.
pub fn Tree::source(self : Tree) -> @source.SourceText {
  self.source
}

///|
/// Read the root Program node of this snapshot.
pub fn Tree::root(self : Tree) -> NodeId {
  self.root
}

///|
/// Read the checked Program language without decoding any source text.
pub fn Tree::lang(self : Tree) -> Lang raise AstError {
  guard self.data(self.root) is Program(_, lang, _) else { raise InvalidRoot }
  lang
}

///|
/// Read the checked Program goal retained by the owning AST.
pub fn Tree::source_type(self : Tree) -> SourceType raise AstError {
  guard self.data(self.root) is Program(_, _, source_type) else {
    raise InvalidRoot
  }
  source_type
}

///|
/// Read the declaration-file mode from the Program's flags.
pub fn Tree::is_declaration_file(self : Tree) -> Bool raise AstError {
  (self.flags(self.root) & DECLARATION_FILE) != 0U
}

///|
/// Read the number of actual nodes, excluding unused reserved capacity.
pub fn Tree::node_count(self : Tree) -> Int32 {
  self.hot.length()
}

///|
/// Read the actual words used for child lists and complex payloads.
pub fn Tree::extras_count(self : Tree) -> Int32 {
  self.extras.length()
}

///|
/// Resolve a session-local reference only in its original file generation.
pub fn Tree::resolve(self : Tree, reference : NodeRef) -> NodeId? {
  let id = reference.node_id()
  if reference.belongs_to(self.source) &&
    id.raw() < self.hot.length().reinterpret_as_uint() {
    Some(id)
  } else {
    None
  }
}

///|
/// Bounds-check one physical record without exposing its mutable storage.
fn Tree::record(self : Tree, id : NodeId) -> HotNode raise AstError {
  if id.raw() >= self.hot.length().reinterpret_as_uint() {
    raise AstError::InvalidNode(id)
  }
  self.hot[id.raw().reinterpret_as_int()]
}

///|
/// Read the stable semantic kind.
pub fn Tree::kind(self : Tree, id : NodeId) -> NodeKind raise AstError {
  let record = self.record(id)
  match NodeKind::from_id(record.kind_flags & 0xffffU) {
    Some(kind) => kind
    None => raise AstError::InvalidPayload
  }
}

///|
/// Read node flags without copying or decoding its payload.
pub fn Tree::flags(self : Tree, id : NodeId) -> UInt32 raise AstError {
  self.record(id).kind_flags >> 16
}

///|
/// Read the node's half-open byte interval.
pub fn Tree::span(self : Tree, id : NodeId) -> @source.Span raise AstError {
  ignore(self.record(id))
  self.spans[id.raw().reinterpret_as_int()]
}

///|
/// Decode a previously validated optional child.
fn optional_node(raw : UInt32) -> NodeId? {
  if raw == NULL_NODE {
    None
  } else {
    Some(NodeId(raw))
  }
}

///|
/// Decode a previously validated child-list range.
#inline
fn payload_range(
  extras : Array[UInt32],
  start : UInt32,
  len : UInt32,
) -> IndexRange raise AstError {
  let s = start.reinterpret_as_int()
  let l = len.reinterpret_as_int()
  if s < 0 || l < 0 || s > extras.length() || l > extras.length() - s {
    raise AstError::InvalidRange
  }
  { start: s, len: l, }
}

///|
/// Project one node through the centralized typed schema.
///
/// Projections do not copy source text or sublists. Function fields are name,
/// type parameters, parameters, return type and body, in source child order.
pub fn Tree::data(self : Tree, id : NodeId) -> NodeData raise AstError {
  project_data(self.record(id), self.extras)
}

///|
/// Project a checked physical value for both immutable trees and open builders.
fn project_data(
  node : HotNode,
  extras : Array[UInt32],
) -> NodeData raise AstError {
  let text : @source.Span = {
    start: node.p0.reinterpret_as_int(),
    end: node.p1.reinterpret_as_int(),
  }
  let kind = match NodeKind::from_id(node.kind_flags & 0xffffU) {
    Some(kind) => kind
    None => raise InvalidPayload
  }
  match kind {
    Program => {
      let word = checked_program_metadata(node.p2)
      NodeData::Program(
        payload_range(extras, node.p0, node.p1),
        program_lang(word),
        program_goal(word),
      )
    }
    Identifier => NodeData::Identifier(text)
    NumericLiteral => NodeData::NumericLiteral(text)
    StringLiteral => NodeData::StringLiteral(text)
    BinaryExpression => {
      let operator = checked_operator(node.p2, Binary)
      NodeData::BinaryExpression(NodeId(node.p0), NodeId(node.p1), operator)
    }
    AssignmentExpression =>
      NodeData::AssignmentExpression(
        NodeId(node.p0),
        NodeId(node.p1),
        checked_operator(node.p2, Assignment),
      )
    ParenthesizedExpression =>
      NodeData::ParenthesizedExpression(NodeId(node.p0))
    VariableDeclarator =>
      NodeData::VariableDeclarator(NodeId(node.p0), optional_node(node.p1))
    VariableStatement => {
      let kind : VariableKind = match node.p2 {
        1U => Var
        2U => Let
        3U => Const
        4U => Using
        5U => AwaitUsing
        _ => raise AstError::InvalidPayload
      }
      NodeData::VariableStatement(kind, payload_range(extras, node.p0, node.p1))
    }
    ExpressionStatement => NodeData::ExpressionStatement(NodeId(node.p0))
    Block => NodeData::Block(payload_range(extras, node.p0, node.p1))
    ClassBody => NodeData::ClassBody(payload_range(extras, node.p0, node.p1))
    StaticBlock =>
      NodeData::StaticBlock(payload_range(extras, node.p0, node.p1))
    ClassDeclaration =>
      NodeData::ClassDeclaration(
        optional_node(node.p0),
        optional_node(node.p1),
        NodeId(node.p2),
      )
    ClassExpression =>
      NodeData::ClassExpression(
        optional_node(node.p0),
        optional_node(node.p1),
        NodeId(node.p2),
      )
    TypedClassDeclaration | TypedClassExpression =>
      project_typed_class(kind, node, extras)
    TypedPropertyDefinition => {
      let flags = node.kind_flags >> 16
      TypedPropertyDefinition(
        NodeId(node.p0),
        optional_node(node.p1),
        optional_node(node.p2),
        (flags & CLASS_COMPUTED) != 0U,
        (flags & CLASS_STATIC) != 0U,
      )
    }
    FunctionDeclaration
    | FunctionExpression
    | ArrowFunctionExpression
    | FunctionSignature => {
      let first = node.p0.reinterpret_as_int()
      if first < 0 || first > extras.length() || 8 > extras.length() - first {
        raise AstError::InvalidPayload
      }
      let name = optional_node(extras[first])
      let types = payload_range(extras, extras[first + 5], extras[first + 6])
      let parameters = payload_range(
        extras,
        extras[first + 1],
        extras[first + 2],
      )
      let return_type = optional_node(extras[first + 4])
      let body = NodeId(extras[first + 3])
      if kind == FunctionSignature {
        if body.raw() != NULL_NODE {
          raise InvalidPayload
        }
        return NodeData::FunctionSignature(name, types, parameters, return_type)
      }
      if kind == FunctionDeclaration {
        NodeData::FunctionDeclaration(
          name, types, parameters, return_type, body,
        )
      } else if kind == FunctionExpression {
        NodeData::FunctionExpression(name, types, parameters, return_type, body)
      } else {
        if name is Some(_) {
          raise InvalidPayload
        }
        NodeData::ArrowFunctionExpression(
          types,
          parameters,
          return_type,
          body,
          ((node.kind_flags >> 16) & ARROW_EXPRESSION_BODY) != 0U,
        )
      }
    }
    ReturnStatement => NodeData::ReturnStatement(optional_node(node.p0))
    EmptyStatement => NodeData::EmptyStatement
    AmbientDeclaration => NodeData::AmbientDeclaration(NodeId(node.p0))
    ParameterProperty => NodeData::ParameterProperty(NodeId(node.p0))
    EnumDeclaration =>
      NodeData::EnumDeclaration(
        NodeId(node.p0),
        payload_range(extras, node.p1, node.p2),
      )
    EnumMember => NodeData::EnumMember(NodeId(node.p0), optional_node(node.p1))
    NamespaceDeclaration =>
      NodeData::NamespaceDeclaration(
        namespace_form(node.p2),
        NodeId(node.p0),
        optional_node(node.p1),
      )
    NamespaceBody =>
      NodeData::NamespaceBody(payload_range(extras, node.p0, node.p1))
    ImportEqualsDeclaration =>
      NodeData::ImportEqualsDeclaration(NodeId(node.p0), NodeId(node.p1))
    ExternalModuleReference =>
      NodeData::ExternalModuleReference(NodeId(node.p0))
    ExportEqualsDeclaration =>
      NodeData::ExportEqualsDeclaration(NodeId(node.p0))
    JsxElement => {
      let range = payload_range(extras, node.p2, 2U)
      let items = payload_range(
        extras,
        extras[range.start()],
        extras[range.start() + 1],
      )
      NodeData::JsxElement(NodeId(node.p0), items, optional_node(node.p1))
    }
    JsxOpening =>
      NodeData::JsxOpening(
        optional_node(node.p0),
        invocation_values(extras, node),
      )
    JsxClosing => NodeData::JsxClosing(optional_node(node.p0))
    JsxQualifiedName =>
      NodeData::JsxQualifiedName(NodeId(node.p0), NodeId(node.p1))
    JsxAttribute =>
      NodeData::JsxAttribute(NodeId(node.p0), optional_node(node.p1))
    JsxSpreadAttribute => NodeData::JsxSpreadAttribute(NodeId(node.p0))
    JsxExpression => NodeData::JsxExpression(optional_node(node.p0))
    JsxText => NodeData::JsxText
    JsxString => NodeData::JsxString
    ErrorNode => NodeData::ErrorNode
    CallExpression =>
      NodeData::CallExpression(
        NodeId(node.p0),
        invocation_values(extras, node),
        ((node.kind_flags >> 16) & OPTIONAL_CALL) != 0U,
      )
    kind if kind
      is (IfStatement
      | WhileStatement
      | DoWhileStatement
      | ForStatement
      | ForInStatement
      | ForOfStatement) => project_control(extras, kind, node)
    kind if kind
      is (SwitchStatement
      | SwitchCase
      | TryStatement
      | CatchClause
      | WithStatement
      | ThrowStatement
      | BreakStatement
      | ContinueStatement
      | LabeledStatement
      | DebuggerStatement) => project_clause(extras, kind, node)
    kind if kind
      is (ImportDeclaration
      | ImportDefaultSpecifier
      | ImportNamespaceSpecifier
      | ImportSpecifier
      | ImportAttribute) => project_import(extras, kind, node)
    kind if kind
      is (ExportNamedDeclaration
      | ExportDefaultDeclaration
      | ExportAllDeclaration
      | ExportSpecifier) => project_export(extras, kind, node)
    TypedVariableDeclarator
    | KeywordType
    | TypeReference
    | QualifiedTypeName
    | LiteralType
    | ParenthesizedType
    | ArrayType
    | UnionType
    | IntersectionType
    | TypeOperator
    | TypeParameter
    | TypedParameter
    | TupleType
    | TupleElement
    | TypeLiteral
    | PropertySignature
    | TypeQuery
    | TypePredicate
    | IndexedAccessType
    | ConditionalType
    | InferType
    | MappedType => project_type_data(kind, node, extras)
    ImportType => project_import_type(node, extras)
    TypeAliasDeclaration | InterfaceDeclaration =>
      project_type_declaration(kind, node, extras)
    ImportTypeAttribute => {
      if node.p2 != 0U {
        raise InvalidPayload
      }
      NodeData::ImportTypeAttribute(NodeId(node.p0), NodeId(node.p1))
    }
    FunctionType
    | ConstructorType
    | MethodSignature
    | CallSignature
    | ConstructSignature
    | IndexSignature
    | GetSignature
    | SetSignature => project_type_signature(kind, node, extras)
    kind => project_expression(extras, kind, node, text)
  }
}

///|
/// Read a child from a schema range, validating it against the owning table.
pub fn Tree::list_at(
  self : Tree,
  range : IndexRange,
  index : Int32,
) -> NodeId raise AstError {
  if !range.fits(self.extras.length()) || index < 0 || index >= range.length() {
    raise AstError::InvalidRange
  }
  let raw = self.extras[range.start() + index]
  if raw > 0x7fffffffU {
    raise AstError::InvalidPayload
  }
  let id = NodeId(raw)
  ignore(self.record(id))
  id
}

///|
/// Return the number of semantic children, including complex payload lists.
pub fn Tree::child_count(self : Tree, id : NodeId) -> Int32 raise AstError {
  self.child_count_data(id, self.data(id))
}

///|
/// Count semantic children using the data returned by `self.data(id)`.
pub fn Tree::child_count_data(
  self : Tree,
  id : NodeId,
  data : NodeData,
) -> Int32 raise AstError {
  match data {
    Program(range, _, _)
    | Block(range)
    | ClassBody(range)
    | StaticBlock(range)
    | NamespaceBody(range)
    | UnionType(range)
    | IntersectionType(range)
    | TupleType(range)
    | TypeLiteral(range) => range.length()
    Identifier(_)
    | NumericLiteral(_)
    | StringLiteral(_)
    | BigIntLiteral(_)
    | RegExpLiteral(_, _)
    | PrivateIdentifier(_)
    | BooleanLiteral(_)
    | NullLiteral
    | ThisExpression
    | SuperExpression
    | ArrayHole
    | KeywordType(_)
    | TemplateElement(_, _, _)
    | EmptyStatement
    | ErrorNode
    | DebuggerStatement
    | JsxText
    | JsxString => 0
    BinaryExpression(_, _, _)
    | LogicalExpression(_, _, _)
    | AssignmentExpression(_, _, _)
    | MemberExpression(_, _, _, _)
    | ObjectProperty(_, _, _, _, _, _)
    | MethodDefinition(_, _, _, _, _)
    | TypedMethodDefinition(_, _, _, _, _)
    | PatternProperty(_, _, _, _)
    | AssignmentPattern(_, _)
    | AsExpression(_, _)
    | SatisfiesExpression(_, _)
    | TypeAssertionExpression(_, _)
    | MetaProperty(_, _)
    | WhileStatement(_, _)
    | DoWhileStatement(_, _)
    | WithStatement(_, _)
    | LabeledStatement(_, _)
    | ImportSpecifier(_, _)
    | ImportEqualsDeclaration(_, _)
    | JsxQualifiedName(_, _)
    | ImportAttribute(_, _)
    | ImportTypeAttribute(_, _)
    | ExportSpecifier(_, _)
    | QualifiedTypeName(_, _)
    | IndexedAccessType(_, _) => 2
    ParenthesizedExpression(_)
    | ExpressionStatement(_)
    | UnaryExpression(_, _)
    | AwaitExpression(_)
    | UpdateExpression(_, _, _)
    | ChainExpression(_)
    | NonNullExpression(_)
    | SpreadElement(_)
    | RestElement(_)
    | ThrowStatement(_)
    | ImportDefaultSpecifier(_)
    | ImportNamespaceSpecifier(_)
    | LiteralType(_)
    | ParenthesizedType(_)
    | ArrayType(_)
    | TypeOperator(_, _)
    | ExportDefaultDeclaration(_)
    | ExternalModuleReference(_)
    | JsxSpreadAttribute(_)
    | ExportEqualsDeclaration(_)
    | InferType(_)
    | AmbientDeclaration(_)
    | ParameterProperty(_) => 1
    VariableDeclarator(_, value)
    | JsxAttribute(_, value)
    | EnumMember(_, value)
    | NamespaceDeclaration(_, _, value)
    | PropertyDefinition(_, value, _, _)
    | TupleElement(value, _)
    | TypePredicate(_, value) => 1 + (if value is Some(_) { 1 } else { 0 })
    TypedVariableDeclarator(_, _, value) =>
      2 + (if value is Some(_) { 1 } else { 0 })
    TypeParameter(_, first, second)
    | TypedParameter(_, first, second)
    | TypedPropertyDefinition(_, first, second, _, _)
    | PropertySignature(_, first, second) =>
      1 +
      (if first is Some(_) { 1 } else { 0 }) +
      (if second is Some(_) { 1 } else { 0 })
    TypeReference(_, arguments)
    | TypeQuery(_, arguments)
    | InstantiationExpression(_, arguments) => 1 + arguments.length()
    TypeAliasDeclaration(_, types, _) => 2 + types.length()
    EnumDeclaration(_, members) => 1 + members.length()
    JsxElement(_, children, closing) =>
      1 + children.length() + (if closing is Some(_) { 1 } else { 0 })
    JsxOpening(name, attrs) =>
      attrs.length() +
      (if name is Some(_) { 1 } else { 0 }) +
      self.jsx_type_arguments(id).map_or(0, types => types.length())
    JsxClosing(name) | JsxExpression(name) =>
      if name is Some(_) {
        1
      } else {
        0
      }
    InterfaceDeclaration(_, types, bases, _) =>
      2 + types.length() + bases.length()
    TypeSignature(_, name, types, parameters, result) =>
      types.length() +
      parameters.length() +
      (if name is Some(_) { 1 } else { 0 }) +
      (if result is Some(_) { 1 } else { 0 })
    FunctionSignature(name, types, parameters, result) =>
      types.length() +
      parameters.length() +
      (if name is Some(_) { 1 } else { 0 }) +
      (if result is Some(_) { 1 } else { 0 })
    VariableStatement(_, range) => range.length()
    ReturnStatement(value)
    | BreakStatement(value)
    | ContinueStatement(value)
    | YieldExpression(value, _) => if value is Some(_) { 1 } else { 0 }
    SwitchStatement(_, cases) => 1 + cases.length()
    SwitchCase(condition, consequent) =>
      (if condition is Some(_) { 1 } else { 0 }) + consequent.length()
    TryStatement(_, handler, finalizer) =>
      1 +
      (if handler is Some(_) { 1 } else { 0 }) +
      (if finalizer is Some(_) { 1 } else { 0 })
    CatchClause(parameter, _) => 1 + (if parameter is Some(_) { 1 } else { 0 })
    CallExpression(_, arguments, _) | NewExpression(_, arguments, _) =>
      1 +
      arguments.length() +
      self.expression_type_arguments(id).map_or(0, types => types.length())
    TaggedTemplateExpression(_, _) =>
      2 + self.expression_type_arguments(id).map_or(0, types => types.length())
    ConditionalExpression(_, _, _) => 3
    ConditionalType(_, _, _, _) => 4
    MappedType(_, name, value, members, _, _) =>
      1 +
      (if name is Some(_) { 1 } else { 0 }) +
      (if value is Some(_) { 1 } else { 0 }) +
      members.length()
    IfStatement(_, _, alternate) =>
      2 + (if alternate is Some(_) { 1 } else { 0 })
    ForInStatement(_, _, _) | ForOfStatement(_, _, _, _) => 3
    ForStatement(initializer, condition, update, _) =>
      (if initializer is Some(_) { 1 } else { 0 }) +
      (if condition is Some(_) { 1 } else { 0 }) +
      (if update is Some(_) { 1 } else { 0 }) +
      1
    SequenceExpression(range)
    | ArrayExpression(range)
    | ObjectExpression(range) => range.length()
    ArrayPattern(range) | ObjectPattern(range) => range.length()
    TemplateLiteral(quasis, expressions)
    | TemplateLiteralType(quasis, expressions) =>
      quasis.length() + expressions.length()
    ImportExpression(_, options) => 1 + (if options is Some(_) { 1 } else { 0 })
    ImportType(_, attributes, qualifier, arguments) =>
      1 +
      arguments.length() +
      (if qualifier is Some(_) { 1 } else { 0 }) +
      (match attributes {
        Absent => 0
        Present(entries) | LegacyAssert(entries) => entries.length()
      })
    ImportDeclaration(specifiers, _, attributes) =>
      specifiers.length() +
      1 +
      (match attributes {
        Absent => 0
        Present(entries) | LegacyAssert(entries) => entries.length()
      })
    ExportNamedDeclaration(declaration, specifiers, source, attributes) =>
      if declaration is Present(_) {
        1
      } else {
        specifiers.length() +
        (if source is Present(_) { 1 } else { 0 }) +
        (match attributes {
          Absent => 0
          Present(entries) | LegacyAssert(entries) => entries.length()
        })
      }
    ExportAllDeclaration(exported, _, attributes) =>
      (if exported is Present(_) { 1 } else { 0 }) +
      1 +
      (match attributes {
        Absent => 0
        Present(entries) | LegacyAssert(entries) => entries.length()
      })
    FunctionDeclaration(name, types, parameters, return_type, _)
    | FunctionExpression(name, types, parameters, return_type, _) =>
      (if name is Some(_) { 1 } else { 0 }) +
      types.length() +
      parameters.length() +
      (if return_type is Some(_) { 1 } else { 0 }) +
      1
    ClassDeclaration(name, super_class, _)
    | ClassExpression(name, super_class, _) =>
      (if name is Some(_) { 1 } else { 0 }) +
      (if super_class is Some(_) { 1 } else { 0 }) +
      1
    TypedClassDeclaration(name, types, super_class, interfaces, _)
    | TypedClassExpression(name, types, super_class, interfaces, _) =>
      (if name is Some(_) { 1 } else { 0 }) +
      types.length() +
      (if super_class is Some(_) { 1 } else { 0 }) +
      interfaces.length() +
      1
    ArrowFunctionExpression(types, parameters, return_type, _, _) =>
      types.length() +
      parameters.length() +
      (if return_type is Some(_) { 1 } else { 0 }) +
      1
  }
}

///|
/// Read children in the centralized schema's source order without a child array.
pub fn Tree::child_at(
  self : Tree,
  id : NodeId,
  index : Int32,
) -> NodeId raise AstError {
  if index < 0 {
    raise AstError::InvalidRange
  }
  self.child_at_data(id, self.data(id), index)
}

///|
/// Read a semantic child using the data returned by `self.data(id)`.
/// The tree provides storage for side metadata and list ranges.
pub fn Tree::child_at_data(
  self : Tree,
  id : NodeId,
  data : NodeData,
  index : Int32,
) -> NodeId raise AstError {
  if index < 0 {
    raise AstError::InvalidRange
  }
  match data {
    Program(range, _, _)
    | Block(range)
    | ClassBody(range)
    | StaticBlock(range)
    | NamespaceBody(range)
    | VariableStatement(_, range)
    | SequenceExpression(range)
    | ArrayExpression(range)
    | ObjectExpression(range)
    | ArrayPattern(range)
    | UnionType(range)
    | IntersectionType(range)
    | TupleType(range)
    | TypeLiteral(range)
    | ObjectPattern(range) => self.list_at(range, index)
    BinaryExpression(left, right, _)
    | AssignmentExpression(left, right, _)
    | LogicalExpression(left, right, _)
    | MemberExpression(left, right, _, _)
    | ObjectProperty(left, right, _, _, _, _)
    | MethodDefinition(left, right, _, _, _)
    | TypedMethodDefinition(left, right, _, _, _)
    | PatternProperty(left, right, _, _)
    | AssignmentPattern(left, right)
    | AsExpression(left, right)
    | SatisfiesExpression(left, right)
    | TypeAssertionExpression(right, left)
    | MetaProperty(left, right)
    | WhileStatement(left, right)
    | DoWhileStatement(left, right)
    | WithStatement(left, right)
    | LabeledStatement(left, right)
    | ImportSpecifier(left, right)
    | ImportEqualsDeclaration(left, right)
    | JsxQualifiedName(left, right)
    | ImportAttribute(left, right)
    | ImportTypeAttribute(left, right)
    | ExportSpecifier(left, right)
    | QualifiedTypeName(left, right)
    | IndexedAccessType(left, right) =>
      match index {
        0 => left
        1 => right
        _ => raise AstError::InvalidRange
      }
    ParenthesizedExpression(child)
    | ExpressionStatement(child)
    | UnaryExpression(child, _)
    | AwaitExpression(child)
    | UpdateExpression(child, _, _)
    | ChainExpression(child)
    | NonNullExpression(child)
    | SpreadElement(child)
    | RestElement(child)
    | ThrowStatement(child)
    | LiteralType(child)
    | ParenthesizedType(child)
    | ArrayType(child)
    | TypeOperator(child, _)
    | ExportDefaultDeclaration(child)
    | ExternalModuleReference(child)
    | JsxSpreadAttribute(child)
    | ExportEqualsDeclaration(child)
    | InferType(child)
    | AmbientDeclaration(child)
    | ParameterProperty(child) =>
      if index == 0 {
        child
      } else {
        raise AstError::InvalidRange
      }
    VariableDeclarator(binding, value)
    | JsxAttribute(binding, value)
    | EnumMember(binding, value)
    | NamespaceDeclaration(_, binding, value)
    | PropertyDefinition(binding, value, _, _) =>
      if index == 0 {
        binding
      } else if index == 1 && value is Some(value) {
        value
      } else {
        raise AstError::InvalidRange
      }
    TypedVariableDeclarator(binding, annotation, value) =>
      if index == 0 {
        binding
      } else if index == 1 {
        annotation
      } else if index == 2 && value is Some(initializer) {
        initializer
      } else {
        raise InvalidRange
      }
    TypeReference(name, arguments)
    | TypeQuery(name, arguments)
    | InstantiationExpression(name, arguments)
    | EnumDeclaration(name, arguments) =>
      if index == 0 {
        name
      } else {
        self.list_at(arguments, index - 1)
      }
    JsxElement(opening, children, closing) =>
      if index == 0 {
        opening
      } else if index == children.length() + 1 && closing is Some(tag) {
        tag
      } else {
        self.list_at(children, index - 1)
      }
    JsxOpening(name, attrs) => {
      if name is Some(name) && index == 0 {
        return name
      }
      let offset = index - (if name is Some(_) { 1 } else { 0 })
      if self.jsx_type_arguments(id) is Some(types) {
        if offset < types.length() {
          self.list_at(types, offset)
        } else {
          self.list_at(attrs, offset - types.length())
        }
      } else {
        self.list_at(attrs, offset)
      }
    }
    JsxClosing(name) | JsxExpression(name) =>
      if index == 0 && name is Some(name) {
        name
      } else {
        raise InvalidRange
      }
    TypeAliasDeclaration(name, types, value) =>
      if index == 0 {
        name
      } else if index <= types.length() {
        self.list_at(types, index - 1)
      } else if index == types.length() + 1 {
        value
      } else {
        raise InvalidRange
      }
    InterfaceDeclaration(name, types, bases, body) => {
      if index == 0 {
        return name
      }
      if index <= types.length() {
        return self.list_at(types, index - 1)
      }
      let index = index - types.length() - 1
      if index == bases.length() {
        body
      } else {
        self.list_at(bases, index)
      }
    }
    TupleElement(label, annotation) =>
      match (label, index) {
        (Some(label), 0) => label
        (Some(_), 1) | (None, 0) => annotation
        _ => raise InvalidRange
      }
    TypePredicate(target, annotation) =>
      if index == 0 {
        target
      } else if index == 1 && annotation is Some(annotation) {
        annotation
      } else {
        raise InvalidRange
      }
    TypeParameter(binding, first, second)
    | TypedParameter(binding, first, second)
    | TypedPropertyDefinition(binding, first, second, _, _)
    | PropertySignature(binding, first, second) => {
      if index == 0 {
        return binding
      }
      let mut index = index - 1
      if first is Some(child) {
        if index == 0 {
          return child
        }
        index -= 1
      }
      if index == 0 && second is Some(child) {
        child
      } else {
        raise InvalidRange
      }
    }
    ReturnStatement(value)
    | BreakStatement(value)
    | ContinueStatement(value)
    | YieldExpression(value, _) =>
      if index == 0 && value is Some(value) {
        value
      } else {
        raise AstError::InvalidRange
      }
    TypeSignature(_, name, types, parameters, result)
    | FunctionSignature(name, types, parameters, result) => {
      let mut index = index
      if name is Some(name) {
        if index == 0 {
          return name
        }
        index -= 1
      }
      if index < types.length() {
        return self.list_at(types, index)
      }
      index -= types.length()
      if index < parameters.length() {
        return self.list_at(parameters, index)
      }
      if index == parameters.length() && result is Some(result) {
        result
      } else {
        raise InvalidRange
      }
    }
    SwitchStatement(discriminant, cases) =>
      if index == 0 {
        discriminant
      } else {
        self.list_at(cases, index - 1)
      }
    SwitchCase(condition, consequent) => {
      let mut index = index
      if condition is Some(condition) {
        if index == 0 {
          return condition
        }
        index -= 1
      }
      self.list_at(consequent, index)
    }
    TryStatement(block, handler, finalizer) => {
      if index == 0 {
        return block
      }
      let mut index = index - 1
      if handler is Some(handler) {
        if index == 0 {
          return handler
        }
        index -= 1
      }
      if index == 0 && finalizer is Some(finalizer) {
        finalizer
      } else {
        raise InvalidRange
      }
    }
    CatchClause(parameter, body) => {
      let mut index = index
      if parameter is Some(parameter) {
        if index == 0 {
          return parameter
        }
        index -= 1
      }
      if index == 0 {
        body
      } else {
        raise InvalidRange
      }
    }
    CallExpression(callee, arguments, _)
    | NewExpression(callee, arguments, _) =>
      if index == 0 {
        callee
      } else {
        let types = self.expression_type_arguments(id)
        if types is Some(types) && index <= types.length() {
          return self.list_at(types, index - 1)
        }
        self.list_at(
          arguments,
          index - 1 - types.map_or(0, types => types.length()),
        )
      }
    TaggedTemplateExpression(tag, quasi) => {
      if index == 0 {
        return tag
      }
      let types = self.expression_type_arguments(id)
      if types is Some(types) && index <= types.length() {
        return self.list_at(types, index - 1)
      }
      if index == 1 + types.map_or(0, types => types.length()) {
        quasi
      } else {
        raise InvalidRange
      }
    }
    FunctionDeclaration(name, types, parameters, return_type, body)
    | FunctionExpression(name, types, parameters, return_type, body) => {
      let mut index = index
      if name is Some(name) {
        if index == 0 {
          return name
        }
        index -= 1
      }
      if index < types.length() {
        return self.list_at(types, index)
      }
      index -= types.length()
      if index < parameters.length() {
        return self.list_at(parameters, index)
      }
      index -= parameters.length()
      if return_type is Some(return_type) {
        if index == 0 {
          return return_type
        }
        index -= 1
      }
      if index == 0 {
        body
      } else {
        raise AstError::InvalidRange
      }
    }
    ClassDeclaration(name, super_class, body)
    | ClassExpression(name, super_class, body) => {
      let mut index = index
      if name is Some(name) {
        if index == 0 {
          return name
        }
        index -= 1
      }
      if super_class is Some(super_class) {
        if index == 0 {
          return super_class
        }
        index -= 1
      }
      if index == 0 {
        body
      } else {
        raise InvalidRange
      }
    }
    TypedClassDeclaration(name, types, super_class, interfaces, body)
    | TypedClassExpression(name, types, super_class, interfaces, body) => {
      let mut index = index
      if name is Some(name) {
        if index == 0 {
          return name
        }
        index -= 1
      }
      if index < types.length() {
        return self.list_at(types, index)
      }
      index -= types.length()
      if super_class is Some(super_class) {
        if index == 0 {
          return super_class
        }
        index -= 1
      }
      if index < interfaces.length() {
        return self.list_at(interfaces, index)
      }
      if index != interfaces.length() {
        raise InvalidRange
      }
      body
    }
    ArrowFunctionExpression(types, parameters, return_type, body, _) => {
      let mut index = index
      if index < types.length() {
        return self.list_at(types, index)
      }
      index -= types.length()
      if index < parameters.length() {
        return self.list_at(parameters, index)
      }
      index -= parameters.length()
      if return_type is Some(return_type) {
        if index == 0 {
          return return_type
        }
        index -= 1
      }
      if index == 0 {
        body
      } else {
        raise InvalidRange
      }
    }
    ConditionalExpression(condition, consequent, alternate)
    | ForInStatement(condition, consequent, alternate)
    | ForOfStatement(condition, consequent, alternate, _) =>
      match index {
        0 => condition
        1 => consequent
        2 => alternate
        _ => raise InvalidRange
      }
    ConditionalType(check, constraint, consequent, alternate) =>
      match index {
        0 => check
        1 => constraint
        2 => consequent
        3 => alternate
        _ => raise InvalidRange
      }
    MappedType(parameter, name, value, members, _, _) => {
      if index == 0 {
        return parameter
      }
      let mut index = index - 1
      if name is Some(name) {
        if index == 0 {
          return name
        }
        index -= 1
      }
      if value is Some(value) {
        if index == 0 {
          return value
        }
        index -= 1
      }
      self.list_at(members, index)
    }
    IfStatement(condition, consequent, alternate) =>
      if index == 0 {
        condition
      } else if index == 1 {
        consequent
      } else if index == 2 && alternate is Some(alternate) {
        alternate
      } else {
        raise InvalidRange
      }
    ForStatement(initializer, condition, update, body) => {
      let mut index = index
      if initializer is Some(initializer) {
        if index == 0 {
          return initializer
        }
        index -= 1
      }
      if condition is Some(condition) {
        if index == 0 {
          return condition
        }
        index -= 1
      }
      if update is Some(update) {
        if index == 0 {
          return update
        }
        index -= 1
      }
      if index == 0 {
        body
      } else {
        raise InvalidRange
      }
    }
    TemplateLiteral(quasis, expressions)
    | TemplateLiteralType(quasis, expressions) =>
      if index >= quasis.length() + expressions.length() {
        raise InvalidRange
      } else if index % 2 == 0 {
        self.list_at(quasis, index / 2)
      } else {
        self.list_at(expressions, index / 2)
      }
    ImportExpression(source, options) =>
      if index == 0 {
        source
      } else if index == 1 && options is Some(options) {
        options
      } else {
        raise InvalidRange
      }
    ImportType(argument, attributes, qualifier, arguments) => {
      if index == 0 {
        return argument
      }
      let mut index = index - 1
      if attributes is (Present(entries) | LegacyAssert(entries)) {
        if index < entries.length() {
          return self.list_at(entries, index)
        }
        index -= entries.length()
      }
      if qualifier is Some(qualifier) {
        if index == 0 {
          return qualifier
        }
        index -= 1
      }
      self.list_at(arguments, index)
    }
    ImportDeclaration(specifiers, source, attributes) =>
      if index < specifiers.length() {
        self.list_at(specifiers, index)
      } else if index == specifiers.length() {
        source
      } else if attributes is (Present(entries) | LegacyAssert(entries)) {
        self.list_at(entries, index - specifiers.length() - 1)
      } else {
        raise InvalidRange
      }
    ExportNamedDeclaration(_, _, _, _) | ExportAllDeclaration(_, _, _) =>
      self.export_child(data, index)
    ImportDefaultSpecifier(binding) | ImportNamespaceSpecifier(binding) =>
      if index == 0 {
        binding
      } else {
        raise InvalidRange
      }
    Identifier(_)
    | NumericLiteral(_)
    | StringLiteral(_)
    | BigIntLiteral(_)
    | RegExpLiteral(_, _)
    | PrivateIdentifier(_)
    | BooleanLiteral(_)
    | NullLiteral
    | ThisExpression
    | SuperExpression
    | ArrayHole
    | KeywordType(_)
    | TemplateElement(_, _, _)
    | EmptyStatement
    | ErrorNode
    | DebuggerStatement
    | JsxText
    | JsxString => raise AstError::InvalidRange
  }
}

///|
/// Read raw token/literal text through the retained source without copying it.
pub fn Tree::raw_text(self : Tree, id : NodeId) -> BytesView raise AstError {
  let node = self.record(id)
  let span : @source.Span = match NodeKind::from_id(node.kind_flags & 0xffffU) {
    Some(
      Identifier
      | NumericLiteral
      | StringLiteral
      | BigIntLiteral
      | PrivateIdentifier,
    ) =>
      {
        start: node.p0.reinterpret_as_int(),
        end: node.p1.reinterpret_as_int(),
      }
    Some(JsxText | JsxString) => self.spans[id.raw().reinterpret_as_int()]
    _ =>
      match project_data(node, self.extras) {
        TemplateElement(span, _, _) => span
        RegExpLiteral(_, _)
        | BooleanLiteral(_)
        | NullLiteral
        | KeywordType(_) => self.spans[id.raw().reinterpret_as_int()]
        _ => raise AstError::InvalidPayload
      }
  }
  match self.source.slice(span) {
    Some(bytes) => bytes
    None => raise AstError::InvalidSpan(span)
  }
}

///|
/// Report reserved payload only; this deliberately does not claim OS RSS.
pub fn Tree::reserved_payload_bytes(self : Tree) -> UInt64 {
  self.hot.capacity().to_uint64() * 16UL +
  self.spans.capacity().to_uint64() * 8UL +
  self.extras.capacity().to_uint64() * 4UL
}

///|
/// Check all nodes, fields, postorder edges, flags and byte ranges.
pub fn Tree::validate(self : Tree) -> Unit raise AstError {
  if self.hot.length() != self.spans.length() || self.kind(self.root) != Program {
    raise AstError::InvalidRoot
  }
  for index in 0..<self.hot.length() {
    let id = NodeId(index.reinterpret_as_uint())
    let kind = self.kind(id)
    let flags = self.flags(id)
    if flags > 0xffffU || (flags & kind.allowed_flags()) != flags {
      raise AstError::InvalidFlags(flags)
    }
    let span = self.span(id)
    if self.source.slice(span) is None {
      raise AstError::InvalidSpan(span)
    }
    self.validate_payload(id, kind, span)
    match self.data(id) {
      Identifier(raw)
      | NumericLiteral(raw)
      | StringLiteral(raw)
      | BigIntLiteral(raw)
      | PrivateIdentifier(raw) =>
        if self.source.slice(raw) is None || raw.start == raw.end {
          raise AstError::InvalidSpan(raw)
        }
      FunctionDeclaration(_, _, _, _, _) | FunctionExpression(_, _, _, _, _) => {
        let first = self.hot[index].p0.reinterpret_as_int()
        if self.extras[first + 7] != 0U {
          raise AstError::InvalidPayload
        }
      }
      FunctionSignature(_, _, _, _) => {
        let first = self.hot[index].p0.reinterpret_as_int()
        if self.extras[first + 7] != 0U {
          raise AstError::InvalidPayload
        }
      }
      ArrowFunctionExpression(_, _, _, body, expression) => {
        let first = self.hot[index].p0.reinterpret_as_int()
        if self.extras[first + 7] != 0U ||
          (self.kind(body) == Block) == expression {
          raise InvalidPayload
        }
      }
      _ => ()
    }
    for child_index in 0..<self.child_count(id) {
      let child = self.child_at(id, child_index)
      if child.raw() >= id.raw() {
        raise AstError::InvalidNode(child)
      }
      ignore(self.record(child))
    }
  }
}
