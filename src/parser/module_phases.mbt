///|
/// Inspect two tokens with charged work and a scanner transaction, no AST edits.
fn Context::second_lookahead(self : Context) -> @lexer.Token raise {
  self.charge(4)
  let checkpoint = self.scanner.checkpoint() catch {
    @lexer.CheckpointError::LimitExceeded => raise ParseStop::WorkLimit
    error => raise error
  }
  let second = {
    errdefer self.scanner.rewind(checkpoint)
    ignore(self.next_probe())
    self.lookahead()
  }
  self.scanner.rewind(checkpoint)
  self.charge(1)
  second
}

///|
/// Preserve an unambiguous later statement after an incomplete import argument.
fn Context::module_argument_anchor(self : Context) -> Bool raise {
  if !self.current.newline_before() ||
    self.current.kind is (KwFunction | KwClass) {
    return false
  }
  if self.current.kind == KwLet {
    return !self.let_is_identifier()
  }
  if self.current.kind == KwImport {
    self.charge(1)
    return !(self.lookahead().kind is (LeftParen | Dot))
  }
  module_recovery_anchor(self.current.kind) ||
  self.starts_resource(for_head=false)
}

///|
/// Distinguish phase markers from ordinary default bindings named source/defer.
fn Context::static_import_phase(self : Context) -> @ast.ImportPhase raise {
  let marker = self.current
  if !(marker.kind is (KwSource | KwDefer)) ||
    (marker.flags & @lexer.HAS_ESCAPE) != 0U {
    return Evaluate
  }
  self.charge(1)
  let next = self.lookahead()
  let is_binding = if next.kind == KwFrom {
    self.second_lookahead().kind == KwFrom
  } else {
    resource_binding_start(next.kind)
  }
  let phase : @ast.ImportPhase = if marker.kind == KwSource && is_binding {
    Source
  } else if marker.kind == KwDefer &&
    (is_binding || next.kind is (Star | LeftBrace)) {
    Defer
  } else {
    return Evaluate
  }
  if (phase == Source && self.source_phase == Disabled) ||
    (phase == Defer && self.deferred_imports == Disabled) {
    self.error(UnsupportedModuleExtension, marker.span)
  }
  self.advance()
  phase
}

///|
/// Validate phase-specific clauses after normal source-order parsing and recovery.
fn Context::check_import_phase(
  self : Context,
  phase : @ast.ImportPhase,
  specifiers : @ast.IndexRange,
  attributes : @ast.ImportAttributes,
  marker : @lexer.Token,
  additional_source_clause : Bool,
) -> Unit raise {
  if phase == Evaluate {
    return
  }
  let expected : @ast.NodeKind = if phase == Source {
    ImportDefaultSpecifier
  } else {
    ImportNamespaceSpecifier
  }
  if additional_source_clause ||
    specifiers.length() != 1 ||
    self.builder.kind(self.builder.list_at(specifiers, 0)) != expected ||
    (phase == Source && self.source_phase != YukuV1 && !(attributes is Absent)) {
    self.error(
      if phase == Source {
        InvalidSourceImportSpecifier
      } else {
        InvalidDeferredImportSpecifier
      },
      marker.span,
    )
  }
}
