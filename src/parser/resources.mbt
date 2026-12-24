///|
/// Inspect a second lookahead token in a bounded lexer-only transaction.
fn Context::resource_second(self : Context) -> @lexer.Token raise {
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
/// Keep reserved operators out of BindingIdentifier lookahead before local errors.
fn resource_binding_start(kind : @lexer.TokenKind) -> Bool {
  let properties = kind.properties()
  (properties & @lexer.CATEGORY_IDENTIFIER_NAME) != 0U &&
  (properties & @lexer.CATEGORY_RESERVED) == 0U
}

///|
/// Refine resource heads without creating provisional syntax or copying tables.
fn Context::starts_resource(self : Context, for_head~ : Bool) -> Bool raise {
  if self.resource_management != Tc39V1 ||
    (self.current.flags & @lexer.HAS_ESCAPE) != 0U {
    return false
  }
  match self.current.kind {
    KwUsing => {
      self.charge(1)
      let binding = self.lookahead()
      if binding.newline_before() || !resource_binding_start(binding.kind) {
        return false
      }
      // The for-of production excludes literal `using of`. Classic for's
      // LexicalDeclaration still permits a binding named of with initializer.
      if for_head &&
        binding.kind == KwOf &&
        (binding.flags & @lexer.HAS_ESCAPE) == 0U {
        return self.resource_second().kind == Equals
      }
      true
    }
    KwAwait if self.await_context => {
      self.charge(1)
      let using_token = self.lookahead()
      if using_token.kind != KwUsing ||
        using_token.newline_before() ||
        (using_token.flags & @lexer.HAS_ESCAPE) != 0U {
        return false
      }
      let binding = self.resource_second()
      !binding.newline_before() && resource_binding_start(binding.kind)
    }
    _ => false
  }
}
