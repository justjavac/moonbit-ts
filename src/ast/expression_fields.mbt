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
        payload_range(extras, node.p1, node.p2),
        ((node.kind_flags >> 16) & NEW_WITH_ARGUMENTS) != 0U,
      )
    ChainExpression => NodeData::ChainExpression(NodeId(node.p0))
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
    TemplateLiteral => {
      let first = node.p0.reinterpret_as_int()
      if first < 0 || first > extras.length() || 4 > extras.length() - first {
        raise InvalidPayload
      }
      NodeData::TemplateLiteral(
        payload_range(extras, extras[first], extras[first + 1]),
        payload_range(extras, extras[first + 2], extras[first + 3]),
      )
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
    MethodDefinition => {
      guard node.p2 <= 15U && MethodKind::from_id(node.p2 & 3U) is Some(form) else {
        raise InvalidPayload
      }
      NodeData::MethodDefinition(
        NodeId(node.p0),
        NodeId(node.p1),
        form,
        (node.p2 & 4U) != 0U,
        (node.p2 & 8U) != 0U,
      )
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
    Program => ignore(checked_program_metadata(node.p2))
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
    | ArrowFunctionExpression
    | TemplateLiteral
    | ForStatement => if node.p1 != 0U || node.p2 != 0U { raise InvalidPayload }
    ParenthesizedExpression
    | ExpressionStatement
    | ReturnStatement
    | AwaitExpression
    | ChainExpression
    | SpreadElement
    | RestElement
    | ThrowStatement
    | BreakStatement
    | ContinueStatement =>
      if node.p1 != 0U || node.p2 != 0U {
        raise InvalidPayload
      }
    TaggedTemplateExpression
    | MetaProperty
    | WhileStatement
    | DoWhileStatement
    | CatchClause
    | WithStatement
    | LabeledStatement => if node.p2 != 0U { raise InvalidPayload }
    ImportExpression => ignore(checked_import_phase(node.p2))
    _ => ()
  }
  match self.data(id) {
    ClassDeclaration(name, _, body) | ClassExpression(name, _, body) => {
      if name is Some(name) && !(self.kind(name) is (Identifier | ErrorNode)) {
        raise InvalidPayload
      }
      if self.kind(body) != ClassBody {
        raise InvalidPayload
      }
    }
    ClassBody(members) =>
      for index in 0..<members.length() {
        let kind = self.kind(self.list_at(members, index))
        if !(kind is (PropertyDefinition | MethodDefinition | StaticBlock)) &&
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
    TemplateLiteral(quasis, expressions) => {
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
    }
    SequenceExpression(values) =>
      if values.length() < 2 {
        raise InvalidPayload
      }
    VariableStatement(kind, declarations) if kind is (Using | AwaitUsing) =>
      for index in 0..<declarations.length() {
        guard self.data(self.list_at(declarations, index))
          is VariableDeclarator(binding, _) else {
          raise InvalidPayload
        }
        if !(self.kind(binding) is (Identifier | ErrorNode)) {
          raise InvalidPayload
        }
      }
    TaggedTemplateExpression(_, quasi) =>
      if self.kind(quasi) != TemplateLiteral {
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
