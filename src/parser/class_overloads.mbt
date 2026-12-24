///|
/// Require an adjacent implementation for concrete bodyless members.
fn Context::class_overload_item(
  self : Context,
  pending : @ast.NodeId?,
  current : @ast.NodeId,
) -> @ast.NodeId? raise {
  let data = self.builder.data(current)
  if pending is Some(previous) {
    guard self.builder.data(previous)
      is TypedMethodDefinition(key, _, kind, computed, is_static) else {
      raise @ast.AstError::InvalidPayload
    }
    let matches = match data {
      MethodDefinition(next, _, next_kind, next_computed, next_static)
      | TypedMethodDefinition(next, _, next_kind, next_computed, next_static) =>
        kind == next_kind &&
        computed == next_computed &&
        is_static == next_static &&
        self.same_class_overload_key(key, next, computed)
      _ => false
    }
    if !matches {
      self.missing_method_body(previous)
    }
  }
  if data is TypedMethodDefinition(_, fn_id, _, _, _) &&
    self.builder.kind(fn_id) == FunctionSignature &&
    (
      self.builder.flags(current) &
      (@ast.CLASS_ABSTRACT | @ast.CLASS_OPTIONAL | @ast.RECOVERED)
    ) ==
    0U {
    Some(current)
  } else {
    None
  }
}

///|
fn Context::same_class_overload_key(
  self : Context,
  key : @ast.NodeId,
  current : @ast.NodeId,
  computed : Bool,
) -> Bool raise {
  if !computed &&
    self.builder.kind(key) == Identifier &&
    self.builder.kind(current) == Identifier {
    return self.same_overload_name(Some(key), Some(current))
  }
  let source = self.scanner.source()
  let left = source.slice(self.builder.span(key)).unwrap()
  let right = source.slice(self.builder.span(current)).unwrap()
  self.charge(left.length())
  self.charge(right.length())
  left == right
}

///|
fn Context::missing_method_body(
  self : Context,
  previous : @ast.NodeId,
) -> Unit raise @ast.AstError {
  self.diagnostics.push(
    @diagnostics.Diagnostic(ExpectedToken, self.builder.span(previous), parameters=[
      Text("a matching class method implementation"),
    ]),
  )
}
