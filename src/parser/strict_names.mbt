///|
/// Validate a header binding after its function body can activate strict code.
fn Context::strict_binding_name(
  self : Context,
  token : @lexer.Token,
) -> Unit raise {
  let restricted = try
    (self.reference_facts(token) & FACT_RESTRICTED_TARGET) != 0U
  catch {
    ParseStop::WorkLimit => raise ParseStop::WorkLimit
    _ => false
  }
  if restricted || (token.kind.properties() & @lexer.CATEGORY_STRICT) != 0U {
    self.error(InvalidBindingIdentifier, token.span)
  }
}
