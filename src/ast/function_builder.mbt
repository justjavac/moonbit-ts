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
    body,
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
    body,
    span,
    type_parameters?,
    return_type?,
    flags~,
  )
}
