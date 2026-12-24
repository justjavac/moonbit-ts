///|
/// Read one named import, using the original token for an unaliased local binding.
fn Context::import_named_specifier(self : Context) -> Parsed raise {
  let before = self.diagnostics.length()
  let start = self.current.span.start
  let type_only = self.take_type_only_specifier()
  let imported_token = self.current
  let imported = self.module_name()
  let binding = if self.current.kind == KwAs {
    if !self.expect(KwAs, "'as'") {
      self.advance()
    }
    self.import_binding(self.current, true)
  } else if imported_token.kind.is_identifier_name() {
    self.import_binding(imported_token, false)
  } else {
    self.diagnostics.push(
      @diagnostics.Diagnostic(ExpectedToken, self.current.span, parameters=[
        Text("'as'"),
      ]),
    )
    let span : @source.Span = {
      start: self.current.span.start,
      end: self.current.span.start,
    }
    Parsed::{
      id: self.builder.error_node(span),
      start: span.start,
      end: span.end,
      facts: 0U,
    }
  }
  let end = binding.end.max(imported.end)
  let recovered = if self.diagnostics.length() != before {
    @ast.RECOVERED
  } else {
    0U
  }
  let flags = recovered | (if type_only { @ast.TYPE_ONLY_MODULE } else { 0U })
  {
    id: self.builder.import_specifier(
      imported.id,
      binding.id,
      { start, end, },
      flags~,
    ),
    start,
    end,
    facts: 0U,
  }
}

///|
/// Append a named clause into the caller's one shared scratch slice.
fn Context::import_named_clause(self : Context) -> Int32 raise {
  let opening = self.current
  self.advance()
  let mut end = opening.span.end
  for ;; {
    if self.current.kind
      is (RightBrace | Eof | Semicolon | RightParen | RightBracket) {
      break
    }
    if self.current.newline_before() &&
      module_recovery_anchor(self.current.kind) {
      self.charge(1)
      if self.lookahead().kind != KwAs {
        break
      }
    }
    let before = self.current.span.start
    let specifier = self.import_named_specifier()
    self.scratch_push(self.scratch, specifier.id)
    end = specifier.end
    if self.current.kind == Comma {
      self.advance()
      continue
    }
    if self.current.kind
      is (RightBrace | Eof | Semicolon | RightParen | RightBracket) {
      break
    }
    ignore(self.expect(Comma, "','"))
    if self.current.kind == KwFrom {
      self.charge(1)
      if self.lookahead().kind == StringLiteral {
        break
      }
    }
    if self.current.newline_before() &&
      module_recovery_anchor(self.current.kind) {
      break
    }
    if self.current.span.start == before {
      self.advance()
    }
  }
  if self.current.kind == RightBrace {
    end = self.current.span.end
    self.advance()
  } else {
    ignore(self.expect(RightBrace, "'}'"))
  }
  end
}

///|
/// Read a namespace star/as clause with no extra clause or token array.
fn Context::import_namespace(self : Context) -> Parsed raise {
  let before = self.diagnostics.length()
  let star = self.current
  self.advance()
  if !self.expect(KwAs, "'as'") && self.current.kind == KwAs {
    self.advance()
  }
  let binding = self.import_binding(self.current, true)
  let end = binding.end.max(star.span.end)
  let flags = if self.diagnostics.length() != before {
    @ast.RECOVERED
  } else {
    0U
  }
  {
    id: self.builder.import_namespace_specifier(
      binding.id,
      { start: star.span.start, end, },
      flags~,
    ),
    start: star.span.start,
    end,
    facts: 0U,
  }
}

///|
/// Parse static imports only when explicitly dispatched by a statement-list owner.
fn Context::import_declaration(
  self : Context,
  allowed : Bool,
  alias_allowed~ : Bool = false,
  external_alias_allowed~ : Bool = true,
  exported~ : Bool = false,
) -> Parsed raise {
  self.enter()
  let before = self.diagnostics.length()
  let keyword = self.current
  self.advance()
  let type_only = self.take_type_only_import()
  if self.starts_import_equals() {
    if !alias_allowed {
      self.error(InvalidModuleContext, keyword.span)
    }
    let result = self.import_equals(
      keyword.span.start,
      before,
      type_only,
      external_alias_allowed,
    )
    self.leave()
    return result
  }
  if exported {
    self.error(InvalidExportDeclaration, keyword.span)
    let start = keyword.span.start
    let end = self.semicolon(self.module_tail(keyword.span.end))
    let id = self.builder.error_node({ start, end, })
    self.leave()
    return { id, start, end, facts: 0U, }
  }
  if !allowed {
    self.error(InvalidModuleContext, keyword.span)
  }
  let phase_marker = self.current
  let phase = if type_only {
    @ast.ImportPhase::Evaluate
  } else {
    self.static_import_phase()
  }
  let mut additional_source_clause = false
  let base = self.scratch.length()
  let names = self.parameter_scratch.length()
  let side_effect = self.current.kind == StringLiteral
  if !side_effect {
    if self.current.kind == LeftBrace {
      ignore(self.import_named_clause())
    } else {
      if self.current.kind != Star {
        let start = self.current.span.start
        let diagnostics = self.diagnostics.length()
        let binding = self.import_binding(self.current, true)
        self.scratch_push(
          self.scratch,
          self.builder.import_default_specifier(
            binding.id,
            { start, end: binding.end, },
            flags=if self.diagnostics.length() == diagnostics {
              0U
            } else {
              @ast.RECOVERED
            },
          ),
        )
        if self.current.kind == Comma {
          additional_source_clause = phase == Source
          self.advance()
          if !(self.current.kind is (Star | LeftBrace)) {
            self.error(InvalidImportSpecifier, self.current.span)
          }
        } else if self.current.kind is (Star | LeftBrace) {
          additional_source_clause = phase == Source
          ignore(self.expect(Comma, "','"))
        }
      }
      if self.current.kind == Star {
        self.scratch_push(self.scratch, self.import_namespace().id)
      } else if self.current.kind == LeftBrace {
        ignore(self.import_named_clause())
      }
    }
    ignore(self.expect(KwFrom, "'from'"))
  }
  let specifiers = self.list(base)
  self.validate_parameter_names(
    names,
    duplicates=true,
    strict_names=false,
    duplicate_code=DuplicateBinding,
  )
  self.parameter_scratch.truncate(names)
  let source = self.module_source()
  let attributes = self.module_attributes(source.end)
  self.check_import_phase(
    phase,
    specifiers,
    attributes.attributes,
    phase_marker,
    additional_source_clause,
  )
  let end = self.semicolon(attributes.end)
  let recovered = if self.diagnostics.length() == before {
    0U
  } else {
    @ast.RECOVERED
  }
  let flags = recovered | (if type_only { @ast.TYPE_ONLY_MODULE } else { 0U })
  let id = self.builder.import_declaration(
    specifiers,
    source.id,
    { start: keyword.span.start, end, },
    attributes=attributes.attributes,
    phase~,
    flags~,
  )
  self.leave()
  { id, start: keyword.span.start, end, facts: 0U, }
}
