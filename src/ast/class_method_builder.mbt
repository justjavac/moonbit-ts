///|
/// Append a class method with a key and anonymous FunctionExpression value.
///
/// The hot record holds key/value IDs and kind/computed/static bits. The value
/// retains the existing function parameter/body/type record; this method adds
/// no extras words. Noncomputed keys are IdentifierName, PrivateIdentifier or
/// string/number/BigInt literals. Missing keys require RECOVERED.
///
/// Constructors cannot be computed or static. Accessors and constructors
/// cannot use an async/generator value unless marked RECOVERED. The parser
/// checks source names, getter/setter parameters and context early errors.
/// Invalid references, forms, flags and spans mutate no buffers.
pub fn Builder::method_definition(
  self : Builder,
  key : NodeId,
  value : NodeId,
  span : @source.Span,
  kind~ : MethodKind = Method,
  computed~ : Bool = false,
  is_static~ : Bool = false,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(MethodDefinition, flags, span)
  self.check_child(key)
  let key_kind = self.kind(key)
  if !computed &&
    !(key_kind
    is (Identifier
    | PrivateIdentifier
    | StringLiteral
    | NumericLiteral
    | BigIntLiteral)) &&
    !(key_kind == ErrorNode && (flags & RECOVERED) != 0U) {
    raise InvalidPayload
  }
  self.check_child(value)
  guard self.data(value) is FunctionExpression(None, _, _, _, body) &&
    self.kind(body) == Block else {
    raise InvalidPayload
  }
  if !method_form_valid(kind, computed, is_static, self.flags(value), flags) {
    raise InvalidPayload
  }
  self.append(
    MethodDefinition,
    key.raw(),
    value.raw(),
    kind.id() |
    (if computed { 4U } else { 0U }) |
    (if is_static { 8U } else { 0U }),
    span,
    flags,
  )
}

///|
/// Share structural form checks between open builders and immutable trees.
fn method_form_valid(
  kind : MethodKind,
  computed : Bool,
  is_static : Bool,
  function_flags : UInt32,
  flags : UInt32,
) -> Bool {
  (kind != Constructor || (!computed && !is_static)) &&
  (
    kind == Method ||
    (function_flags & (ASYNC | GENERATOR)) == 0U ||
    (flags & RECOVERED) != 0U
  )
}
