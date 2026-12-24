///|
/// A single-use builder that publishes its native buffers without copying.
///
/// All child edges point to already appended nodes. finish freezes this
/// builder, so a retained alias cannot mutate a published Tree.
#warnings("-pub_struct_all_private")
pub struct Builder {
  priv source : @source.SourceText
  priv hot : Array[HotNode]
  priv spans : Array[@source.Span]
  priv extras : Array[UInt32]
  priv max_nodes : Int32
  priv max_extras : Int32
  priv max_checkpoints : Int32
  priv mut checkpoint_nonce : UInt64
  priv mut active_checkpoints : Array[CheckpointMark]?
  priv mut edits : Array[NodeEdit]?
  priv mut closed : Bool
}

///|
/// Create bounded storage with a capped initial capacity estimate.
///
/// Defaults reserve at most 4096 nodes and never impose a 256-node minimum.
/// Invalid capacities are rejected before allocation. Real OOM follows the
/// native runtime; CapacityLimit is the explicit caller work budget.
pub fn Builder::Builder(
  source : @source.SourceText,
  node_capacity? : Int32,
  extras_capacity? : Int32,
  max_nodes~ : Int32 = 1_000_000,
  max_extras~ : Int32 = 4_000_000,
  max_checkpoints~ : Int32 = 128,
) -> Builder raise AstError {
  if max_nodes < 1 ||
    max_nodes > 0x0fffffff ||
    max_extras < 0 ||
    max_extras > 0x1fffffff ||
    max_checkpoints < 0 ||
    max_checkpoints > 0x0fffffff {
    raise AstError::CapacityLimit
  }
  let estimated = (source.length() / 12).min(4096).min(max_nodes)
  let nodes = node_capacity.unwrap_or(estimated)
  let extras = extras_capacity.unwrap_or(estimated.min(max_extras))
  if nodes < 0 || nodes > max_nodes || extras < 0 || extras > max_extras {
    raise AstError::CapacityLimit
  }
  {
    source,
    hot: Array(capacity=nodes),
    spans: Array(capacity=nodes),
    extras: Array(capacity=extras),
    max_nodes,
    max_extras,
    max_checkpoints,
    checkpoint_nonce: 0UL,
    active_checkpoints: None,
    edits: None,
    closed: false,
  }
}

///|
/// Check all common node preconditions before changing either buffer.
#inline
fn Builder::check_room(
  self : Builder,
  kind : NodeKind,
  flags : UInt32,
  span : @source.Span,
) -> Unit raise AstError {
  if self.closed {
    raise AstError::FrozenBuilder
  }
  if self.hot.length() >= self.max_nodes {
    raise AstError::CapacityLimit
  }
  if !span.is_valid() || span.end > self.source.length() {
    raise AstError::InvalidSpan(span)
  }
  if flags != 0U && (flags > 0xffffU || (flags & kind.allowed_flags()) != flags) {
    raise AstError::InvalidFlags(flags)
  }
}

///|
/// Check a local child before storing its scalar ID.
#inline
fn Builder::check_child(self : Builder, child : NodeId) -> Unit raise AstError {
  if child.raw() >= self.hot.length().reinterpret_as_uint() {
    raise AstError::InvalidNode(child)
  }
}

///|
/// Check a range's table bounds and each required child ID.
fn Builder::check_list(
  self : Builder,
  range : IndexRange,
) -> Unit raise AstError {
  if !range.fits(self.extras.length()) {
    raise AstError::InvalidRange
  }
  for i in range.start()..<range.end() {
    let raw = self.extras[i]
    if raw > 0x7fffffffU {
      raise AstError::InvalidPayload
    }
    self.check_child(NodeId(raw))
  }
}

///|
/// Append the common scalar record and its cold byte range.
fn Builder::append(
  self : Builder,
  kind : NodeKind,
  p0 : UInt32,
  p1 : UInt32,
  p2 : UInt32,
  span : @source.Span,
  flags : UInt32,
) -> NodeId raise AstError {
  self.check_room(kind, flags, span)
  let id = NodeId(self.hot.length().reinterpret_as_uint())
  self.hot.push({ kind_flags: kind.id() | (flags << 16), p0, p1, p2, })
  self.spans.push(span)
  id
}

///|
/// Store a required-child list in the one shared extras table.
///
/// Empty lists are valid. A null sentinel is never a required child, and an
/// invalid input leaves the builder unchanged.
pub fn Builder::list(
  self : Builder,
  children : ArrayView[NodeId],
) -> IndexRange raise AstError {
  if self.closed {
    raise AstError::FrozenBuilder
  }
  if children.length() > self.max_extras - self.extras.length() {
    raise AstError::CapacityLimit
  }
  for child in children {
    self.check_child(child)
  }
  let start = self.extras.length()
  for child in children {
    self.extras.push(child.raw())
  }
  { start, len: children.length(), }
}

///|
/// Append an identifier whose raw spelling is a nonempty source range.
pub fn Builder::identifier(
  self : Builder,
  span : @source.Span,
  role~ : IdentifierRole = Reference,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if span.start == span.end {
    raise AstError::InvalidSpan(span)
  }
  self.append(
    Identifier,
    span.start.reinterpret_as_uint(),
    span.end.reinterpret_as_uint(),
    role.id(),
    span,
    flags,
  )
}

///|
/// Append a numeric literal without converting its raw bytes to String.
pub fn Builder::number(
  self : Builder,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if span.start == span.end {
    raise AstError::InvalidSpan(span)
  }
  self.append(
    NumericLiteral,
    span.start.reinterpret_as_uint(),
    span.end.reinterpret_as_uint(),
    0U,
    span,
    flags,
  )
}

///|
/// Append a raw string literal, including delimiters in its source range.
pub fn Builder::string_literal(
  self : Builder,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if span.start == span.end {
    raise AstError::InvalidSpan(span)
  }
  self.append(
    StringLiteral,
    span.start.reinterpret_as_uint(),
    span.end.reinterpret_as_uint(),
    0U,
    span,
    flags,
  )
}

///|
/// Append an arithmetic expression; assignment uses its own schema kind.
pub fn Builder::binary(
  self : Builder,
  left : NodeId,
  right : NodeId,
  operator : Operator,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(BinaryExpression, flags, span)
  self.check_child(left)
  self.check_child(right)
  if operator.position() != Binary {
    raise AstError::InvalidPayload
  }
  self.append(
    BinaryExpression,
    left.raw(),
    right.raw(),
    operator.id(),
    span,
    flags,
  )
}

///|
/// Append an assignment expression with a separately preserved left target.
pub fn Builder::assignment(
  self : Builder,
  left : NodeId,
  right : NodeId,
  span : @source.Span,
  operator~ : Operator = Assign,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if operator.position() != Assignment {
    raise AstError::InvalidPayload
  }
  self.check_room(AssignmentExpression, flags, span)
  self.check_child(left)
  self.check_child(right)
  self.append(
    AssignmentExpression,
    left.raw(),
    right.raw(),
    operator.id(),
    span,
    flags,
  )
}

///|
/// Append a parenthesized expression and preserve its outer byte span.
pub fn Builder::parenthesized(
  self : Builder,
  expression : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ParenthesizedExpression, flags, span)
  self.check_child(expression)
  self.append(ParenthesizedExpression, expression.raw(), 0U, 0U, span, flags)
}

///|
/// Append one binding and its optional initializer.
pub fn Builder::declarator(
  self : Builder,
  binding : NodeId,
  initializer : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(VariableDeclarator, flags, span)
  self.check_child(binding)
  if initializer is Some(value) {
    self.check_child(value)
  }
  let value = match initializer {
    Some(value) => value.raw()
    None => NULL_NODE
  }
  self.append(VariableDeclarator, binding.raw(), value, 0U, span, flags)
}

///|
/// Append ordinary or resource declarations with a shared declarator list.
pub fn Builder::variables(
  self : Builder,
  kind : VariableKind,
  declarations : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(VariableStatement, flags, span)
  self.check_list(declarations)
  if kind is (Using | AwaitUsing) {
    for index in 0..<declarations.length() {
      guard self.data(self.list_at(declarations, index))
        is (VariableDeclarator(binding, _)
        | TypedVariableDeclarator(binding, _, _)) else {
        raise InvalidPayload
      }
      if !(self.data(binding) is (Identifier(_) | ErrorNode)) {
        raise InvalidPayload
      }
    }
  }
  self.append(
    VariableStatement,
    declarations.start().reinterpret_as_uint(),
    declarations.length().reinterpret_as_uint(),
    kind.id(),
    span,
    flags,
  )
}

///|
/// Append a statement containing one expression.
pub fn Builder::expression_statement(
  self : Builder,
  expression : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ExpressionStatement, flags, span)
  self.check_child(expression)
  if (flags & USE_STRICT_DIRECTIVE) != 0U && (flags & DIRECTIVE) == 0U {
    raise InvalidPayload
  }
  if (flags & DIRECTIVE) != 0U {
    self.require_kind(expression, StringLiteral)
  }
  if (flags & USE_STRICT_DIRECTIVE) != 0U {
    let node = self.hot[expression.raw().reinterpret_as_int()]
    let raw = self.source
      .slice({
        start: node.p0.reinterpret_as_int(),
        end: node.p1.reinterpret_as_int(),
      })
      .unwrap()
    if raw != b"'use strict'" && raw != b"\"use strict\"" {
      raise InvalidPayload
    }
  }
  self.append(ExpressionStatement, expression.raw(), 0U, 0U, span, flags)
}

///|
/// Append a block using a shared statement list.
pub fn Builder::block(
  self : Builder,
  body : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(Block, flags, span)
  self.check_list(body)
  self.append(
    Block,
    body.start().reinterpret_as_uint(),
    body.length().reinterpret_as_uint(),
    0U,
    span,
    flags,
  )
}

///|
/// Store both function kinds in the same checked eight-word cold record.
fn Builder::function_record(
  self : Builder,
  kind : NodeKind,
  name : NodeId?,
  parameters : IndexRange,
  body : NodeId?,
  span : @source.Span,
  type_parameters? : IndexRange,
  return_type? : NodeId,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(kind, flags, span)
  if 8 > self.max_extras - self.extras.length() {
    raise AstError::CapacityLimit
  }
  if name is Some(name) {
    self.check_child(name)
  }
  if return_type is Some(value) {
    self.check_child(value)
  }
  if body is Some(body) {
    self.check_child(body)
  }
  self.check_list(parameters)
  let types = type_parameters.unwrap_or({ start: 0, len: 0, })
  self.check_list(types)
  let first = self.extras.length().reinterpret_as_uint()
  self.extras.push(
    match name {
      Some(value) => value.raw()
      None => NULL_NODE
    },
  )
  self.extras.push(parameters.start().reinterpret_as_uint())
  self.extras.push(parameters.length().reinterpret_as_uint())
  self.extras.push(body.map_or(NULL_NODE, id => id.raw()))
  self.extras.push(
    match return_type {
      Some(value) => value.raw()
      None => NULL_NODE
    },
  )
  self.extras.push(types.start().reinterpret_as_uint())
  self.extras.push(types.length().reinterpret_as_uint())
  self.extras.push(0U)
  self.append(kind, first, 0U, 0U, span, flags)
}

///|
/// Append a return statement with a nullable argument.
pub fn Builder::return_statement(
  self : Builder,
  argument : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ReturnStatement, flags, span)
  if argument is Some(value) {
    self.check_child(value)
  }
  self.append(
    ReturnStatement,
    match argument {
      Some(value) => value.raw()
      None => NULL_NODE
    },
    0U,
    0U,
    span,
    flags,
  )
}

///|
/// Append a call with a shared argument list and an explicit optional-link bit.
pub fn Builder::call(
  self : Builder,
  callee : NodeId,
  arguments : IndexRange,
  span : @source.Span,
  optional~ : Bool = false,
  types? : IndexRange,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  let flags = flags | (if optional { OPTIONAL_CALL } else { 0U })
  self.invocation(CallExpression, callee, arguments, types, span, flags)
}

///|
/// Append a semicolon-only statement.
pub fn Builder::empty_statement(
  self : Builder,
  span : @source.Span,
) -> NodeId raise AstError {
  self.append(EmptyStatement, 0U, 0U, 0U, span, 0U)
}

///|
/// Append a structured recovery node, allowing an empty source span.
pub fn Builder::error_node(
  self : Builder,
  span : @source.Span,
) -> NodeId raise AstError {
  self.append(ErrorNode, 0U, 0U, 0U, span, RECOVERED)
}

///|
/// Append the shared top-level statement list and explicit root language/goal.
pub fn Builder::program(
  self : Builder,
  body : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
  lang~ : Lang = JavaScript,
  source_type~ : SourceType = Module,
) -> NodeId raise AstError {
  self.check_room(Program, flags, span)
  if (flags & DECLARATION_FILE) != 0U && lang != TypeScript {
    raise InvalidPayload
  }
  self.check_list(body)
  self.append(
    Program,
    body.start().reinterpret_as_uint(),
    body.length().reinterpret_as_uint(),
    program_metadata(lang, source_type),
    span,
    flags,
  )
}

///|
/// Freeze this builder and publish the owning immutable snapshot.
pub fn Builder::finish(self : Builder, root : NodeId) -> Tree raise AstError {
  if self.closed {
    raise AstError::FrozenBuilder
  }
  if self.active_checkpoints is Some(active) && !active.is_empty() {
    raise AstError::OpenTransactions
  }
  self.check_child(root)
  if (self.hot[root.raw().reinterpret_as_int()].kind_flags & 0xffffU) !=
    NodeKind::Program.id() {
    raise AstError::InvalidRoot
  }
  self.closed = true
  {
    source: self.source,
    hot: self.hot,
    spans: self.spans,
    extras: self.extras,
    root,
  }
}
