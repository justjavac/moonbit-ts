///|
/// Distinguish TypeScript aliases from ordinary ESM imports before consuming a binding.
fn Context::starts_import_equals(self : Context) -> Bool raise ParseStop {
  if !self.lang.is_typescript() || !self.current.kind.is_identifier_name() {
    return false
  }
  self.charge(1)
  self.lookahead().kind == Equals
}

///|
/// Parse one TypeScript import assignment in the surrounding module scope.
fn Context::import_equals(
  self : Context,
  start : Int32,
  before : Int32,
  type_only : Bool,
  external_allowed : Bool,
) -> Parsed raise {
  let names = self.parameter_scratch.length()
  let binding = self.import_binding(self.current, true)
  self.parameter_scratch.truncate(names)
  let marker = self.current
  ignore(self.expect(Equals, "'='"))
  let prefix = self.current
  let external = if prefix.kind == KwRequire &&
    (prefix.flags & @lexer.HAS_ESCAPE) == 0U {
    self.charge(1)
    self.lookahead().kind == LeftParen
  } else {
    false
  }
  let (target, target_end) = if external {
    self.external_module_reference(external_allowed)
  } else if self.identifier_allowed(prefix) {
    let (target, end, _) = self.type_entity_name()
    (target, end)
  } else {
    let end = marker.span.end
    (self.missing_type(end, "an import alias target"), end)
  }
  let end = self.semicolon(target_end)
  let recovery = if self.diagnostics.length() != before {
    @ast.RECOVERED
  } else {
    0U
  }
  let flags = recovery | (if type_only { @ast.TYPE_ONLY_MODULE } else { 0U })
  let id = self.builder.import_equals(
    binding.id,
    target,
    { start, end, },
    flags~,
  )
  { id, start, end, facts: 0U, }
}

///|
/// Preserve the required string and leave later statements to their statement list.
fn Context::external_module_reference(
  self : Context,
  allowed : Bool,
) -> (@ast.NodeId, Int32) raise {
  let before = self.diagnostics.length()
  let require = self.current
  if !allowed {
    self.error(InvalidModuleContext, require.span)
  }
  self.advance()
  ignore(self.expect(LeftParen, "'('"))
  let source = self.module_source()
  let close = self.current.span
  let end = if self.expect(RightParen, "')'") { close.end } else { source.end }
  let flags = if self.diagnostics.length() != before {
    @ast.RECOVERED
  } else {
    0U
  }
  (
    self.builder.external_module_reference(
      source.id,
      { start: require.span.start, end, },
      flags~,
    ),
    end,
  )
}

///|
/// Parse a single assignment expression after `export =`.
fn Context::export_equals(
  self : Context,
  start : Int32,
  before : Int32,
) -> Parsed raise {
  let marker = self.current
  self.advance()
  let value = if self.module_argument_anchor() {
    self.error(ExpectedExpression, self.current.span)
    let end = marker.span.end
    Parsed::{
      id: self.builder.error_node({ start: end, end, }),
      start: end,
      end,
      facts: 0U,
    }
  } else {
    self.expression(2)
  }
  let end = self.semicolon(value.end)
  let flags = if self.diagnostics.length() != before {
    @ast.RECOVERED
  } else {
    0U
  }
  let id = self.builder.export_equals(value.id, { start, end, }, flags~)
  { id, start, end, facts: 0U, }
}
