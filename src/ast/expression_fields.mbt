///|
/// Decode only operators registered for the requested grammar position.
fn checked_operator(
  raw : UInt32,
  position : OperatorPosition,
) -> Operator raise AstError {
  guard Operator::from_id(raw) is Some(operator) &&
    operator.position() == position else {
    raise InvalidPayload
  }
  operator
}

///|
/// Project new expression records without allocating text or child arrays.
fn project_expression(
  extras : Array[UInt32],
  kind : NodeKind,
  node : HotNode,
  text : @source.Span,
) -> NodeData raise AstError {
  match kind {
    BooleanLiteral => {
      if node.p0 > 1U {
        raise InvalidPayload
      }
      NodeData::BooleanLiteral(node.p0 == 1U)
    }
    NullLiteral => NodeData::NullLiteral
    BigIntLiteral => NodeData::BigIntLiteral(text)
    RegExpLiteral => {
      if node.p2 > 255U {
        raise InvalidPayload
      }
      NodeData::RegExpLiteral(text, node.p2)
    }
    ThisExpression => NodeData::ThisExpression
    SuperExpression => NodeData::SuperExpression
    AwaitExpression => NodeData::AwaitExpression(NodeId(node.p0))
    YieldExpression => {
      if node.p1 > 1U || (node.p1 == 1U && node.p0 == NULL_NODE) {
        raise InvalidPayload
      }
      NodeData::YieldExpression(optional_node(node.p0), node.p1 == 1U)
    }
    UnaryExpression =>
      NodeData::UnaryExpression(
        NodeId(node.p0),
        checked_operator(node.p1, Unary),
      )
    UpdateExpression => {
      if node.p2 > 1U {
        raise InvalidPayload
      }
      NodeData::UpdateExpression(
        NodeId(node.p0),
        checked_operator(node.p1, Update),
        node.p2 == 1U,
      )
    }
    LogicalExpression =>
      NodeData::LogicalExpression(
        NodeId(node.p0),
        NodeId(node.p1),
        checked_operator(node.p2, Logical),
      )
    ConditionalExpression =>
      NodeData::ConditionalExpression(
        NodeId(node.p0),
        NodeId(node.p1),
        NodeId(node.p2),
      )
    SequenceExpression =>
      NodeData::SequenceExpression(payload_range(extras, node.p0, node.p1))
    MemberExpression => {
      if node.p2 > 3U {
        raise InvalidPayload
      }
      NodeData::MemberExpression(
        NodeId(node.p0),
        NodeId(node.p1),
        (node.p2 & 1U) != 0U,
        (node.p2 & 2U) != 0U,
      )
    }
    NewExpression =>
      NodeData::NewExpression(
        NodeId(node.p0),
        invocation_values(extras, node),
        ((node.kind_flags >> 16) & NEW_WITH_ARGUMENTS) != 0U,
      )
    ChainExpression => NodeData::ChainExpression(NodeId(node.p0))
    AsExpression => NodeData::AsExpression(NodeId(node.p0), NodeId(node.p1))
    SatisfiesExpression =>
      NodeData::SatisfiesExpression(NodeId(node.p0), NodeId(node.p1))
    TypeAssertionExpression =>
      NodeData::TypeAssertionExpression(NodeId(node.p0), NodeId(node.p1))
    NonNullExpression => NodeData::NonNullExpression(NodeId(node.p0))
    InstantiationExpression =>
      NodeData::InstantiationExpression(
        NodeId(node.p0),
        payload_range(extras, node.p1, node.p2),
      )
    ArrayExpression =>
      NodeData::ArrayExpression(payload_range(extras, node.p0, node.p1))
    ArrayHole => NodeData::ArrayHole
    ObjectExpression =>
      NodeData::ObjectExpression(payload_range(extras, node.p0, node.p1))
    ArrayPattern =>
      NodeData::ArrayPattern(payload_range(extras, node.p0, node.p1))
    ObjectPattern =>
      NodeData::ObjectPattern(payload_range(extras, node.p0, node.p1))
    RestElement => NodeData::RestElement(NodeId(node.p0))
    AssignmentPattern =>
      NodeData::AssignmentPattern(NodeId(node.p0), NodeId(node.p1))
    PatternProperty => {
      if node.p2 > 3U {
        raise InvalidPayload
      }
      NodeData::PatternProperty(
        NodeId(node.p0),
        NodeId(node.p1),
        (node.p2 & 1U) != 0U,
        (node.p2 & 2U) != 0U,
      )
    }
    ObjectProperty => {
      guard node.p2 <= 31U && PropertyKind::from_id(node.p2 & 3U) is Some(form) else {
        raise InvalidPayload
      }
      NodeData::ObjectProperty(
        NodeId(node.p0),
        NodeId(node.p1),
        form,
        (node.p2 & 4U) != 0U,
        (node.p2 & 8U) != 0U,
        (node.p2 & 16U) != 0U,
      )
    }
    SpreadElement => NodeData::SpreadElement(NodeId(node.p0))
    TemplateLiteral | TemplateLiteralType => {
      let first = node.p0.reinterpret_as_int()
      if first < 0 || first > extras.length() || 4 > extras.length() - first {
        raise InvalidPayload
      }
      let quasis = payload_range(extras, extras[first], extras[first + 1])
      let substitutions = payload_range(
        extras,
        extras[first + 2],
        extras[first + 3],
      )
      if kind == TemplateLiteral {
        NodeData::TemplateLiteral(quasis, substitutions)
      } else {
        NodeData::TemplateLiteralType(quasis, substitutions)
      }
    }
    TemplateElement => {
      guard node.p2 <= 7U && TemplateRole::from_id(node.p2 & 3U) is Some(role) else {
        raise InvalidPayload
      }
      NodeData::TemplateElement(text, role, (node.p2 & 4U) != 0U)
    }
    TaggedTemplateExpression =>
      NodeData::TaggedTemplateExpression(NodeId(node.p0), NodeId(node.p1))
    ImportExpression => {
      ignore(checked_import_phase(node.p2))
      NodeData::ImportExpression(NodeId(node.p0), optional_node(node.p1))
    }
    MetaProperty => NodeData::MetaProperty(NodeId(node.p0), NodeId(node.p1))
    PrivateIdentifier => NodeData::PrivateIdentifier(text)
    PropertyDefinition => {
      if node.p2 > 3U {
        raise InvalidPayload
      }
      NodeData::PropertyDefinition(
        NodeId(node.p0),
        optional_node(node.p1),
        (node.p2 & 1U) != 0U,
        (node.p2 & 2U) != 0U,
      )
    }
    MethodDefinition | TypedMethodDefinition => {
      guard node.p2 <= 15U && MethodKind::from_id(node.p2 & 3U) is Some(form) else {
        raise InvalidPayload
      }
      let key = NodeId(node.p0)
      let function = NodeId(node.p1)
      let computed = (node.p2 & 4U) != 0U
      let is_static = (node.p2 & 8U) != 0U
      if kind == MethodDefinition {
        MethodDefinition(key, function, form, computed, is_static)
      } else {
        TypedMethodDefinition(key, function, form, computed, is_static)
      }
    }
    _ => raise InvalidPayload
  }
}

///|
/// Read the source-name role without constructing a second identifier node.
pub fn Tree::identifier_role(
  self : Tree,
  id : NodeId,
) -> IdentifierRole raise AstError {
  if self.kind(id) != Identifier {
    raise InvalidPayload
  }
  match IdentifierRole::from_id(self.record(id).p2) {
    Some(role) => role
    None => raise InvalidPayload
  }
}

///|
/// Check reserved words and expression-specific range/role invariants.
fn Tree::validate_payload(
  self : Tree,
  id : NodeId,
  kind : NodeKind,
  span : @source.Span,
) -> Unit raise AstError {
  let node = self.record(id)
  if kind
    is (ExportNamedDeclaration
    | ExportDefaultDeclaration
    | ExportAllDeclaration
    | ExportSpecifier) {
    self.validate_export(id)
    return
  }
  if kind
    is (ImportDeclaration
    | ImportDefaultSpecifier
    | ImportNamespaceSpecifier
    | ImportSpecifier
    | ImportAttribute) {
    self.validate_import(id)
    return
  }
  if kind is (ImportType | ImportTypeAttribute) {
    self.validate_import_type(id)
    return
  }
  if kind is (TypeAliasDeclaration | InterfaceDeclaration) {
    self.validate_type_declaration(id)
    return
  }
  if kind
    is (EnumDeclaration | EnumMember | NamespaceDeclaration | NamespaceBody) {
    self.validate_enum_namespace(id, node)
    return
  }
  if kind
    is (ImportEqualsDeclaration
    | ExternalModuleReference
    | ExportEqualsDeclaration) {
    self.validate_module_assignment(id, node)
    return
  }
  if kind
    is (JsxElement
    | JsxOpening
    | JsxClosing
    | JsxQualifiedName
    | JsxAttribute
    | JsxSpreadAttribute
    | JsxExpression
    | JsxText
    | JsxString) {
    self.validate_jsx(id, node)
    return
  }
  if kind
    is (TypedVariableDeclarator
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
    | FunctionType
    | ConstructorType
    | MethodSignature
    | CallSignature
    | ConstructSignature
    | IndexSignature
    | GetSignature
    | SetSignature
    | IndexedAccessType
    | ConditionalType
    | InferType
    | MappedType) {
    self.validate_type_payload(id)
    return
  }
  match kind {
    NullLiteral
    | ThisExpression
    | SuperExpression
    | ArrayHole
    | EmptyStatement
    | ErrorNode
    | DebuggerStatement =>
      if node.p0 != 0U || node.p1 != 0U || node.p2 != 0U {
        raise InvalidPayload
      }
    BooleanLiteral =>
      if node.p0 > 1U || node.p1 != 0U || node.p2 != 0U {
        raise InvalidPayload
      }
    Identifier => ignore(self.identifier_role(id))
    Program => {
      let metadata = checked_program_metadata(node.p2)
      if (self.flags(id) & DECLARATION_FILE) != 0U &&
        program_lang(metadata) != TypeScript {
        raise InvalidPayload
      }
    }
    NumericLiteral
    | StringLiteral
    | BigIntLiteral
    | PrivateIdentifier
    | Block
    | ClassBody
    | StaticBlock
    | SequenceExpression
    | ArrayExpression
    | ObjectExpression
    | ArrayPattern
    | ObjectPattern
    | AssignmentPattern
    | YieldExpression
    | UnaryExpression => if node.p2 != 0U { raise InvalidPayload }
    FunctionDeclaration
    | FunctionExpression
    | FunctionSignature
    | ArrowFunctionExpression
    | TemplateLiteral
    | ForStatement => if node.p1 != 0U || node.p2 != 0U { raise InvalidPayload }
    ParenthesizedExpression
    | AmbientDeclaration
    | ParameterProperty
    | ExpressionStatement
    | ReturnStatement
    | AwaitExpression
    | ChainExpression
    | NonNullExpression
    | SpreadElement
    | RestElement
    | ThrowStatement
    | BreakStatement
    | ContinueStatement =>
      if node.p1 != 0U || node.p2 != 0U {
        raise InvalidPayload
      }
    AsExpression
    | SatisfiesExpression
    | TypeAssertionExpression
    | MetaProperty
    | WhileStatement
    | DoWhileStatement
    | CatchClause
    | WithStatement
    | LabeledStatement => if node.p2 != 0U { raise InvalidPayload }
    ImportExpression => ignore(checked_import_phase(node.p2))
    _ => ()
  }
  if kind
    is (CallExpression
    | NewExpression
    | TaggedTemplateExpression
    | InstantiationExpression) &&
    self.expression_type_arguments(id) is Some(types) {
    let recovered = (self.flags(id) & RECOVERED) != 0U
    for i in 0..<types.length() {
      if !self.kind(self.list_at(types, i)).is_type_child(recovered) {
        raise InvalidPayload
      }
    }
  }
  match self.data(id) {
    AmbientDeclaration(child) =>
      if !self.kind(child).is_ambient_child((self.flags(id) & RECOVERED) != 0U) {
        raise InvalidPayload
      }
    ClassDeclaration(name, _, body) | ClassExpression(name, _, body) => {
      if name is Some(name) && !(self.kind(name) is (Identifier | ErrorNode)) {
        raise InvalidPayload
      }
      if self.kind(body) != ClassBody {
        raise InvalidPayload
      }
    }
    TypedClassDeclaration(name, types, _, interfaces, body)
    | TypedClassExpression(name, types, _, interfaces, body) => {
      let recovered = (self.flags(id) & RECOVERED) != 0U
      if name is Some(name) {
        self.import_identifier(name, Binding, recovered)
      }
      if self.kind(body) != ClassBody {
        raise InvalidPayload
      }
      for i in 0..<types.length() {
        if self.kind(self.list_at(types, i)) != TypeParameter {
          raise InvalidPayload
        }
      }
      for i in 0..<interfaces.length() {
        let kind = self.kind(self.list_at(interfaces, i))
        if kind != TypeReference && !(recovered && kind == ErrorNode) {
          raise InvalidPayload
        }
      }
    }
    ClassBody(members) =>
      for index in 0..<members.length() {
        let kind = self.kind(self.list_at(members, index))
        if !(kind
          is (PropertyDefinition
          | TypedPropertyDefinition
          | MethodDefinition
          | TypedMethodDefinition
          | StaticBlock
          | IndexSignature)) &&
          !(kind == ErrorNode && (self.flags(id) & RECOVERED) != 0U) {
          raise InvalidPayload
        }
      }
    StaticBlock(body) =>
      for index in 0..<body.length() {
        if !self.kind(self.list_at(body, index)).is_statement_list_item() {
          raise InvalidPayload
        }
      }
    PropertyDefinition(key, _, false, _) => {
      let kind = self.kind(key)
      if !(kind
        is (Identifier
        | PrivateIdentifier
        | StringLiteral
        | NumericLiteral
        | BigIntLiteral)) &&
        !(kind == ErrorNode && (self.flags(id) & RECOVERED) != 0U) {
        raise InvalidPayload
      }
    }
    TypedPropertyDefinition(key, annotation, _, _, _) => {
      let flags = self.flags(id)
      if !self.kind(key).is_class_key(flags) {
        raise InvalidPayload
      }
      self.validate_type_slot(annotation, (flags & RECOVERED) != 0U)
    }
    ParameterProperty(value) =>
      if !self
        .kind(value)
        .is_parameter_property_child((self.flags(id) & RECOVERED) != 0U) {
        raise InvalidPayload
      }
    TypedMethodDefinition(key, value, form, computed, is_static) => {
      let flags = self.flags(id)
      if !self
        .kind(key)
        .is_class_key(flags | (if computed { CLASS_COMPUTED } else { 0U })) {
        raise InvalidPayload
      }
      match self.data(value) {
        FunctionExpression(None, _, _, _, body) if self.kind(body) == Block =>
          ()
        FunctionSignature(None, _, _, _) => ()
        _ => raise InvalidPayload
      }
      if !method_form_valid(form, computed, is_static, self.flags(value), flags) {
        raise InvalidPayload
      }
    }
    MethodDefinition(key, value, form, computed, is_static) => {
      let key_kind = self.kind(key)
      if !computed &&
        !(key_kind
        is (Identifier
        | PrivateIdentifier
        | StringLiteral
        | NumericLiteral
        | BigIntLiteral)) &&
        !(key_kind == ErrorNode && (self.flags(id) & RECOVERED) != 0U) {
        raise InvalidPayload
      }
      guard self.data(value) is FunctionExpression(None, _, _, _, body) &&
        self.kind(body) == Block else {
        raise InvalidPayload
      }
      if !method_form_valid(
          form,
          computed,
          is_static,
          self.flags(value),
          self.flags(id),
        ) {
        raise InvalidPayload
      }
    }
    RegExpLiteral(raw, _) | TemplateElement(raw, _, _) =>
      if self.source.slice(raw) is None ||
        raw.start < span.start ||
        raw.end > span.end {
        raise InvalidSpan(raw)
      }
    TemplateLiteral(quasis, expressions)
    | TemplateLiteralType(quasis, expressions) => {
      if quasis.length() != expressions.length() + 1 {
        raise InvalidPayload
      }
      for index in 0..<quasis.length() {
        let quasi = self.list_at(quasis, index)
        let expected : TemplateRole = if expressions.length() == 0 {
          NoSubstitution
        } else if index == 0 {
          Head
        } else if index + 1 == quasis.length() {
          Tail
        } else {
          Middle
        }
        guard self.data(quasi) is TemplateElement(_, role, _) &&
          role == expected else {
          raise InvalidPayload
        }
      }
      if kind == TemplateLiteralType {
        let recovered = (self.flags(id) & RECOVERED) != 0U
        for i in 0..<expressions.length() {
          if !self.kind(self.list_at(expressions, i)).is_type_child(recovered) {
            raise InvalidPayload
          }
        }
      }
    }
    SequenceExpression(values) =>
      if values.length() < 2 {
        raise InvalidPayload
      }
    VariableStatement(kind, declarations) if kind is (Using | AwaitUsing) =>
      for index in 0..<declarations.length() {
        guard self.data(self.list_at(declarations, index))
          is (VariableDeclarator(binding, _)
          | TypedVariableDeclarator(binding, _, _)) else {
          raise InvalidPayload
        }
        if !(self.kind(binding) is (Identifier | ErrorNode)) {
          raise InvalidPayload
        }
      }
    TaggedTemplateExpression(_, quasi) =>
      if self.kind(quasi) != TemplateLiteral ||
        (if (self.flags(id) & TYPE_ARGUMENTS_PRESENT) != 0U {
          self.extras[invocation_offset(self.extras, node) + 2] != 0U
        } else {
          node.p2 != 0U
        }) {
        raise InvalidPayload
      }
    AsExpression(_, annotation)
    | SatisfiesExpression(_, annotation)
    | TypeAssertionExpression(_, annotation) =>
      if !self
        .kind(annotation)
        .is_type_child((self.flags(id) & RECOVERED) != 0U) {
        raise InvalidPayload
      }
    MemberExpression(_, property, false, _) =>
      if self.kind(property) != Identifier &&
        self.kind(property) != PrivateIdentifier &&
        !(self.kind(property) == ErrorNode && (self.flags(id) & RECOVERED) != 0U) {
        raise InvalidPayload
      }
    NewExpression(_, arguments, false) =>
      if arguments.length() != 0 {
        raise InvalidPayload
      }
    MetaProperty(meta, property) =>
      if self.kind(meta) != Identifier || self.kind(property) != Identifier {
        raise InvalidPayload
      }
    ExpressionStatement(expression) => {
      let flags = self.flags(id)
      if (flags & USE_STRICT_DIRECTIVE) != 0U && (flags & DIRECTIVE) == 0U {
        raise InvalidPayload
      }
      if (flags & DIRECTIVE) != 0U && self.kind(expression) != StringLiteral {
        raise InvalidPayload
      }
      if (flags & USE_STRICT_DIRECTIVE) != 0U {
        let raw = self.raw_text(expression)
        if raw != b"'use strict'" && raw != b"\"use strict\"" {
          raise InvalidPayload
        }
      }
    }
    ArrayPattern(elements) =>
      for index in 0..<elements.length() {
        let child = self.list_at(elements, index)
        if self.kind(child) == RestElement && index + 1 != elements.length() {
          raise InvalidPayload
        }
        if self.kind(child) != ArrayHole &&
          self.kind(child) != RestElement &&
          !pattern_target_kind(self.kind(child)) {
          raise InvalidPayload
        }
      }
    ObjectPattern(properties) =>
      for index in 0..<properties.length() {
        let child = self.list_at(properties, index)
        if self.kind(child) == RestElement && index + 1 != properties.length() {
          raise InvalidPayload
        }
        if !(self.kind(child) is (PatternProperty | RestElement | ErrorNode)) {
          raise InvalidPayload
        }
      }
    AssignmentPattern(left, _) =>
      if !pattern_target_kind(self.kind(left)) ||
        self.kind(left) == AssignmentPattern {
        raise InvalidPayload
      }
    RestElement(argument) =>
      if !pattern_target_kind(self.kind(argument)) ||
        self.kind(argument) == AssignmentPattern {
        raise InvalidPayload
      }
    PatternProperty(key, value, shorthand, computed) => {
      if (shorthand && computed) || !pattern_target_kind(self.kind(value)) {
        raise InvalidPayload
      }
      if shorthand && self.kind(key) != Identifier {
        raise InvalidPayload
      }
    }
    SwitchStatement(_, cases) =>
      for index in 0..<cases.length() {
        if self.kind(self.list_at(cases, index)) != SwitchCase {
          raise InvalidPayload
        }
      }
    SwitchCase(_, consequent) =>
      for index in 0..<consequent.length() {
        if !self.kind(self.list_at(consequent, index)).is_statement_list_item() {
          raise InvalidPayload
        }
      }
    TryStatement(block, handler, finalizer) => {
      if self.kind(block) != Block ||
        (
          handler is None &&
          finalizer is None &&
          (self.flags(id) & RECOVERED) == 0U
        ) {
        raise InvalidPayload
      }
      if handler is Some(handler) && self.kind(handler) != CatchClause {
        raise InvalidPayload
      }
      if finalizer is Some(finalizer) && self.kind(finalizer) != Block {
        raise InvalidPayload
      }
    }
    CatchClause(_, body) => if self.kind(body) != Block { raise InvalidPayload }
    BreakStatement(Some(label))
    | ContinueStatement(Some(label))
    | LabeledStatement(label, _) =>
      if self.kind(label) != Identifier {
        raise InvalidPayload
      }
    _ => ()
  }
}

///|
/// Structural target classes; source-context grammar belongs to the parser.
fn pattern_target_kind(kind : NodeKind) -> Bool {
  kind
  is (Identifier
  | MemberExpression
  | ParenthesizedExpression
  | ArrayPattern
  | ObjectPattern
  | AssignmentPattern
  | ErrorNode)
}
