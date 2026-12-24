///|
/// Test a contextual type marker without reserving `type` as a binding or name.
fn Context::module_type_marker(self : Context) -> Bool {
  self.lang.is_typescript() &&
  self.current.kind == KwType &&
  (self.current.flags & @lexer.HAS_ESCAPE) == 0U
}

///|
fn module_specifier_name(kind : @lexer.TokenKind) -> Bool {
  kind.is_identifier_name() || kind == StringLiteral
}

///|
/// Consume the whole-import modifier while preserving the default binding `type`.
fn Context::take_type_only_import(self : Context) -> Bool raise {
  if !self.module_type_marker() {
    return false
  }
  self.charge(1)
  let next = self.lookahead()
  let marked = match next.kind {
    LeftBrace | Star => true
    KwFrom => self.second_lookahead().kind is (KwFrom | Equals)
    _ => self.identifier_allowed(next)
  }
  if marked {
    self.advance()
  }
  marked
}

///|
/// Distinguish `export type {…}` and `export type *` from an exported alias.
fn Context::take_type_only_export(self : Context) -> Bool raise {
  if !self.module_type_marker() {
    return false
  }
  self.charge(1)
  if self.lookahead().kind is (LeftBrace | Star) {
    self.advance()
    true
  } else {
    false
  }
}

///|
/// Resolve the contextual `type as` and `type as as` forms within a named list.
fn Context::take_type_only_specifier(self : Context) -> Bool raise {
  if !self.module_type_marker() {
    return false
  }
  self.charge(1)
  let next = self.lookahead()
  if !module_specifier_name(next.kind) {
    return false
  }
  if next.kind == KwAs {
    self.charge(5)
    let checkpoint = self.scanner.checkpoint() catch {
      @lexer.CheckpointError::LimitExceeded => raise ParseStop::WorkLimit
      error => raise error
    }
    let marked = {
      errdefer self.scanner.rewind(checkpoint)
      ignore(self.next_probe())
      let after_as = self.next_probe()
      !module_specifier_name(after_as.kind) ||
      (after_as.kind == KwAs && module_specifier_name(self.lookahead().kind))
    }
    self.scanner.rewind(checkpoint)
    if !marked {
      return false
    }
  }
  self.advance()
  true
}
