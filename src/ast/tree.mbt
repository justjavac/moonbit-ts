///|
/// Immutable native snapshot with three owned, index-linked buffers.
///
/// Offsets are relative to source.bytes(). Node 0 is valid. The constructor
/// is owned by Builder; raw arrays never escape to callers.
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
fn payload_range(
  extras : Array[UInt32],
  start : UInt32,
  len : UInt32,
) -> IndexRange raise AstError {
  match
    IndexRange::checked(
      start.reinterpret_as_int(),
      len.reinterpret_as_int(),
      extras.length(),
    ) {
    Some(range) => range
    None => raise AstError::InvalidRange
  }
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
    FunctionDeclaration | FunctionExpression | ArrowFunctionExpression => {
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
    ErrorNode => NodeData::ErrorNode
    CallExpression =>
      NodeData::CallExpression(
        NodeId(node.p0),
        payload_range(extras, node.p1, node.p2),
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
  match self.data(id) {
    Program(range, _, _)
    | Block(range)
    | ClassBody(range)
    | StaticBlock(range) => range.length()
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
    | TemplateElement(_, _, _)
    | EmptyStatement
    | ErrorNode
    | DebuggerStatement => 0
    BinaryExpression(_, _, _)
    | LogicalExpression(_, _, _)
    | AssignmentExpression(_, _, _)
    | MemberExpression(_, _, _, _)
    | ObjectProperty(_, _, _, _, _, _)
    | MethodDefinition(_, _, _, _, _)
    | PatternProperty(_, _, _, _)
    | AssignmentPattern(_, _)
    | TaggedTemplateExpression(_, _)
    | MetaProperty(_, _)
    | WhileStatement(_, _)
    | DoWhileStatement(_, _)
    | WithStatement(_, _)
    | LabeledStatement(_, _)
    | ImportSpecifier(_, _)
    | ImportAttribute(_, _)
    | ExportSpecifier(_, _) => 2
    ParenthesizedExpression(_)
    | ExpressionStatement(_)
    | UnaryExpression(_, _)
    | AwaitExpression(_)
    | UpdateExpression(_, _, _)
    | ChainExpression(_)
    | SpreadElement(_)
    | RestElement(_)
    | ThrowStatement(_)
    | ImportDefaultSpecifier(_)
    | ImportNamespaceSpecifier(_)
    | ExportDefaultDeclaration(_) => 1
    VariableDeclarator(_, value) | PropertyDefinition(_, value, _, _) =>
      1 + (if value is Some(_) { 1 } else { 0 })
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
      1 + arguments.length()
    ConditionalExpression(_, _, _) => 3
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
    TemplateLiteral(quasis, expressions) =>
      quasis.length() + expressions.length()
    ImportExpression(_, options) => 1 + (if options is Some(_) { 1 } else { 0 })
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
  match self.data(id) {
    Program(range, _, _)
    | Block(range)
    | ClassBody(range)
    | StaticBlock(range)
    | VariableStatement(_, range)
    | SequenceExpression(range)
    | ArrayExpression(range)
    | ObjectExpression(range)
    | ArrayPattern(range)
    | ObjectPattern(range) => self.list_at(range, index)
    BinaryExpression(left, right, _)
    | AssignmentExpression(left, right, _)
    | LogicalExpression(left, right, _)
    | MemberExpression(left, right, _, _)
    | ObjectProperty(left, right, _, _, _, _)
    | MethodDefinition(left, right, _, _, _)
    | PatternProperty(left, right, _, _)
    | AssignmentPattern(left, right)
    | TaggedTemplateExpression(left, right)
    | MetaProperty(left, right)
    | WhileStatement(left, right)
    | DoWhileStatement(left, right)
    | WithStatement(left, right)
    | LabeledStatement(left, right)
    | ImportSpecifier(left, right)
    | ImportAttribute(left, right)
    | ExportSpecifier(left, right) =>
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
    | SpreadElement(child)
    | RestElement(child)
    | ThrowStatement(child)
    | ExportDefaultDeclaration(child) =>
      if index == 0 {
        child
      } else {
        raise AstError::InvalidRange
      }
    VariableDeclarator(binding, value)
    | PropertyDefinition(binding, value, _, _) =>
      if index == 0 {
        binding
      } else if index == 1 && value is Some(value) {
        value
      } else {
        raise AstError::InvalidRange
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
        self.list_at(arguments, index - 1)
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
    TemplateLiteral(quasis, expressions) =>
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
      self.export_child(id, index)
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
    | TemplateElement(_, _, _)
    | EmptyStatement
    | ErrorNode
    | DebuggerStatement => raise AstError::InvalidRange
  }
}

///|
/// Read raw token/literal text through the retained source without copying it.
pub fn Tree::raw_text(self : Tree, id : NodeId) -> BytesView raise AstError {
  let span = match self.data(id) {
    Identifier(span)
    | NumericLiteral(span)
    | StringLiteral(span)
    | BigIntLiteral(span)
    | PrivateIdentifier(span)
    | TemplateElement(span, _, _) => span
    RegExpLiteral(_, _) | BooleanLiteral(_) | NullLiteral => self.span(id)
    _ => raise AstError::InvalidPayload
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
