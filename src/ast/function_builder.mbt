///|
/// Append a function declaration using a fixed eight-word extras record.
///
/// Record order is name, parameter start/len, body, return type, type-parameter
/// start/len, reserved zero. Child access uses source order rather than record
/// order. Missing children use NULL_NODE, preserving legal child zero. A
/// declaration can omit its name for schema fragments and default exports;
/// the parser enforces the name requirement in ordinary declarations.
pub fn Builder::function_declaration(
  self : Builder,
  name : NodeId?,
  parameters : IndexRange,
  body : NodeId,
  span : @source.Span,
  type_parameters? : IndexRange,
  return_type? : NodeId,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.function_record(
    FunctionDeclaration,
    name,
    parameters,
    Some(body),
    span,
    type_parameters?,
    return_type?,
    flags~,
  )
}

///|
/// Append an anonymous or named function expression in the shared cold layout.
///
/// Parameters are a source-ordered range of binding targets/defaults/rest;
/// grammar restrictions and strict obligations belong to the parser. The
/// optional name is skipped by child access when absent, while body is always
/// present. Reserved TS fields and ASYNC/GENERATOR flags are retained without
/// increasing the sixteen-byte hot node.
pub fn Builder::function_expression(
  self : Builder,
  name : NodeId?,
  parameters : IndexRange,
  body : NodeId,
  span : @source.Span,
  type_parameters? : IndexRange,
  return_type? : NodeId,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.function_record(
    FunctionExpression,
    name,
    parameters,
    Some(body),
    span,
    type_parameters?,
    return_type?,
    flags~,
  )
}

///|
/// Append an ordinary or async arrow using the shared eight-word function record.
///
/// Arrows have no name and cannot be generators. expression_body=true requires
/// a non-Block body and sets ARROW_EXPRESSION_BODY; false requires a Block.
/// Type parameters and return types are reserved source-ordered AST fields.
pub fn Builder::arrow_function(
  self : Builder,
  parameters : IndexRange,
  body : NodeId,
  span : @source.Span,
  expression_body~ : Bool,
  type_parameters? : IndexRange,
  return_type? : NodeId,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if self.closed {
    raise FrozenBuilder
  }
  if (flags & ARROW_EXPRESSION_BODY) != 0U {
    raise InvalidFlags(flags)
  }
  if (self.kind(body) == Block) == expression_body {
    raise InvalidPayload
  }
  self.function_record(
    ArrowFunctionExpression,
    None,
    parameters,
    Some(body),
    span,
    type_parameters?,
    return_type?,
    flags=flags | (if expression_body { ARROW_EXPRESSION_BODY } else { 0U }),
  )
}

///|
/// Append a source-ordered declaration or overload signature without a body.
/// Name, generic parameters and return type use the ordinary function slots.
pub fn Builder::function_signature(
  self : Builder,
  name : NodeId?,
  parameters : IndexRange,
  span : @source.Span,
  type_parameters? : IndexRange,
  return_type? : NodeId,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.function_record(
    FunctionSignature,
    name,
    parameters,
    None,
    span,
    type_parameters?,
    return_type?,
    flags~,
  )
}
